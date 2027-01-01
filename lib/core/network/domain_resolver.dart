import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../constants/jm_constants.dart';
import '../crypto/aes_ecb.dart';
import '../crypto/jm_token.dart';
import '../errors/jm_exception.dart';
import '../models/remote_setting.dart';
import 'api_state_store.dart';
import 'route_book.dart';

/// 负责拿到一台可用的移动 API 主机，并把 `/setting` 下发的版本与图源写入状态。
///
/// 同时查询配置镜像和检测已知线路，动态线路到达时补测新增主机。
/// 冷启动时并发探测，谁先解出合法 `/setting` 就用谁，避免单台超时拖住首页。
class DomainResolver {
  DomainResolver({required Dio dio, required ApiStateStore store})
    : _dio = dio,
      _store = store;

  final Dio _dio;
  final ApiStateStore _store;

  int _epoch = RouteBook.shared.epoch;
  String? _baseUrl;
  String? _failedBase;
  Future<String>? _resolving;

  String? get currentBase => _baseUrl ?? _store.baseUrl;

  Future<String> ensureBase({bool force = false}) {
    final book = RouteBook.shared;
    if (_epoch != book.epoch ||
        (_baseUrl != null && book.sample(_baseUrl!, true)?.cooling == true)) {
      _baseUrl = null;
      _failedBase = null;
      _epoch = book.epoch;
    }
    final cached = _baseUrl;
    if (!force && cached != null) return Future.value(cached);
    final resolving = _resolving;
    if (resolving != null) return resolving;
    final future = _resolve(force: force);
    _resolving = future;
    return future.whenComplete(() {
      if (identical(_resolving, future)) _resolving = null;
    });
  }

  void markFailed(String baseUrl) {
    if (_baseUrl == baseUrl) {
      _failedBase = baseUrl;
      _baseUrl = null;
      _store.baseUrl = null;
    }
  }

  Future<String> _resolve({required bool force}) async {
    final book = RouteBook.shared;
    final generation = book.epoch;
    final winner = Completer<(String, RemoteSetting)>();
    final probes = CancelToken();
    final failed = _failedBase;
    Timer? fallback;
    final seen = <String>{};
    // 配置请求也占一个名额，避免已知线路全部失败时过早返回错误。
    var pending = 1;
    Object? lastError;
    void finished() {
      if (--pending == 0 && !winner.isCompleted) {
        final reason = lastError == null ? '' : '：${_shortError(lastError!)}';
        winner.completeError(JmNetworkException('接口线路暂不可用$reason'));
      }
    }

    int bestRank = 60;
    Future<void> check(String host) async {
      try {
        final rank = book.rank(host, true);
        final delay = rank < 0 ? 1100 : ((bestRank - rank) * 6).clamp(0, 220);
        if (delay > 0) {
          await Future<void>.delayed(Duration(milliseconds: delay));
        }
        if (probes.isCancelled || winner.isCompleted) return;
        final watch = Stopwatch()..start();
        final setting = await _probe(host, probes);
        if (!probes.isCancelled && host != failed) {
          book.report(
            host,
            true,
            generation,
            watch.elapsedMilliseconds,
            setting != null,
          );
        }
        if (setting != null && !winner.isCompleted && !probes.isCancelled) {
          if (host == failed) {
            // 刚失败的 API 可能仍能快速返回 /setting，先给其他可用线路机会。
            pending++;
            fallback = Timer(const Duration(milliseconds: 450), () {
              if (!winner.isCompleted) winner.complete((host, setting));
              finished();
            });
          } else {
            winner.complete((host, setting));
          }
        }
      } catch (error) {
        if (!probes.isCancelled) {
          book.report(host, true, generation, 0, false);
        }
        lastError = error;
      } finally {
        finished();
      }
    }

    void enqueue(Iterable<String> hosts) {
      if (winner.isCompleted || probes.isCancelled) return;
      for (final value in hosts) {
        final origin = _normalize(value);
        if (origin == null) continue;
        final rank = book.rank(origin, true);
        if (rank > bestRank) bestRank = rank;
      }
      for (final value in hosts) {
        final host = _normalize(value);
        if (host == null || !seen.add(host)) continue;
        pending++;
        unawaited(check(host));
      }
    }

    enqueue([
      if (!force) ?_store.baseUrl,
      ..._store.cachedDomains,
      ...JmConstants.apiHosts,
    ]);
    unawaited(_discover().then(enqueue).whenComplete(finished));
    try {
      final (base, setting) = await winner.future.timeout(
        const Duration(seconds: 18),
        onTimeout: () => throw const JmNetworkException('连接接口超时，请稍后重试'),
      );
      _failedBase = null;
      _baseUrl = base;
      unawaited(_store.applySetting(setting, baseUrl: base));
      return base;
    } finally {
      fallback?.cancel();
      probes.cancel();
    }
  }

  static String? _normalize(String value) {
    final raw = value.trim();
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.host.contains('%')) {
      return null;
    }
    return uri.origin;
  }

  Future<List<String>>? _discovery;

  // 已选出 API 时仍允许本轮配置刷新缓存，下一轮复用正在进行的查询。
  Future<List<String>> _discover() =>
      _discovery ??= _fetchDomainList().whenComplete(() => _discovery = null);

  Future<List<String>> _fetchDomainList() async {
    final cancel = CancelToken();
    final first = Completer<List<String>>();
    var remaining = JmConstants.domainServerUrls.length;
    if (remaining == 0) return const [];
    Future<void> fetch(String url) async {
      try {
        final response = await _dio.get<String>(
          url,
          cancelToken: cancel,
          options: Options(
            responseType: ResponseType.plain,
            validateStatus: (_) => true,
            connectTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 6),
          ),
        );
        if (response.statusCode != 200 ||
            first.isCompleted ||
            cancel.isCancelled) {
          return;
        }
        final body = (response.data ?? '')
            .replaceFirst(RegExp(r'^[^\x00-\x7F]+'), '')
            .trim();
        if (body.isEmpty) return;
        final key = md5Hex(JmConstants.domainSecret);
        final decoded = jsonDecode(aesEcbDecryptBase64(body, key));
        if (decoded is! Map || decoded['Server'] is! List) return;
        final domains = (decoded['Server'] as List)
            .whereType<String>()
            .map(_normalize)
            .whereType<String>()
            .toSet()
            .toList();
        if (domains.isNotEmpty) first.complete(domains);
      } catch (_) {
        // 单台配置信息损坏或超时，继续等待其余镜像。
      } finally {
        if (--remaining == 0 && !first.isCompleted) first.complete(const []);
      }
    }

    for (final url in JmConstants.domainServerUrls) {
      unawaited(fetch(url));
    }
    final domains = await first.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () => const [],
    );
    cancel.cancel();
    if (domains.isNotEmpty) unawaited(_store.saveDomains(domains));
    return domains;
  }

  Future<RemoteSetting?> _probe(String baseUrl, CancelToken cancel) async {
    final token = JmToken.create(
      secret: JmConstants.appTokenSecret,
      version: _store.apiVersion,
    );
    final response = await _dio.get<String>(
      '$baseUrl/setting',
      cancelToken: cancel,
      queryParameters: {
        't': token.timestamp,
        'app_img_shunt': '1',
        'express': 'off',
      },
      options: Options(
        responseType: ResponseType.plain,
        validateStatus: (_) => true,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 8),
        headers: {
          'user-agent': JmConstants.mobileUserAgent,
          'token': token.token,
          'tokenparam': token.tokenParam,
          'accept': 'application/json, text/plain, */*',
        },
      ),
    );
    if (response.statusCode != 200) return null;
    final body = (response.data ?? '').trimLeft();
    if (!body.startsWith('{')) return null;
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;
    final code = decoded['code'] ?? decoded['status'];
    if (code?.toString() != '200') return null;
    final data = decoded['data'];
    Map<String, dynamic>? plain;
    if (data is Map) {
      plain = Map<String, dynamic>.from(data);
    } else if (data is String && data.isNotEmpty) {
      final text = aesEcbDecryptBase64(data, token.dataKey);
      final parsed = jsonDecode(text);
      if (parsed is Map<String, dynamic>) plain = parsed;
    }
    if (plain == null ||
        (plain['img_host'] ?? plain['imgHost'] ?? '')
            .toString()
            .trim()
            .isEmpty) {
      return null;
    }
    return RemoteSetting.fromJson(plain);
  }

  String _shortError(Object error) {
    if (error is JmException) return error.message;
    if (error is DioException) {
      return switch (error.type) {
        DioExceptionType.connectionTimeout => '连接超时',
        DioExceptionType.receiveTimeout => '读取超时',
        DioExceptionType.connectionError => '连接失败',
        _ => '网络错误',
      };
    }
    return '网络错误';
  }
}
