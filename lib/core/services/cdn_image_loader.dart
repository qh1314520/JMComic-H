import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../constants/jm_constants.dart';
import '../network/route_book.dart';
import '../errors/jm_exception.dart';

/// 同屏封面共享测速结果。按完整有效图片的传输时间评分，避免迟到的
/// 慢请求覆盖快线路。冷启动时分散已有请求，无需额外探测。
class _CoverRoutes {
  final _samples = <String, ({int ms, DateTime at})>{};
  final _pending = <String, int>{};

  void begin(String host) => _pending[host] = (_pending[host] ?? 0) + 1;

  void end(String host) {
    final remaining = _pending[host]! - 1;
    if (remaining == 0) {
      _pending.remove(host);
    } else {
      _pending[host] = remaining;
    }
  }

  void success(String host, int elapsed) {
    final previous = _samples[host]?.ms;
    _samples[host] = (
      ms: previous == null ? elapsed : (previous * 2 + elapsed) ~/ 3,
      at: DateTime.now(),
    );
  }

  bool hasFreshPeer(String host, DateTime since) {
    final sample = _samples[host];
    return sample != null && sample.at.isAfter(since) && sample.ms < 1200;
  }

  String? best(Iterable<String> hosts, Map<String, DateTime> retryAfter) {
    final now = DateTime.now();
    _samples.removeWhere(
      (_, s) => now.difference(s.at) > const Duration(minutes: 2),
    );
    String? winner;
    int? lowest;
    for (final host in hosts) {
      final sample = _samples[host];
      final pending = _pending[host] ?? 0;
      // 已经快速返回的 CDN 可复用连接，未知线路优先让空闲的先试。
      final score =
          (sample?.ms ?? 1600) +
          pending * (sample == null ? 500 : 100) +
          ((retryAfter[host]?.isAfter(now) ?? false) ? 60000 : 0);
      if (lowest == null || score < lowest) {
        lowest = score;
        winner = host;
      }
    }
    return winner;
  }

  String? preferred(Map<String, DateTime> retryAfter) =>
      best(_samples.keys, retryAfter);
}

/// 封面和正文各自记录可用的图源，下载仍按单路请求。
class CdnImageLoader {
  CdnImageLoader(
    this._dio, {
    this.fallbackDelay = const Duration(milliseconds: 1100),
    this.firstByteLimit,
    this.recentHost,
    this.receiveLimit = const Duration(seconds: 6),
    this.validate,
    bool rankCovers = false,
  }) : _routes = rankCovers ? _CoverRoutes() : null;
  _CoverRoutes? _routes;
  int _generation = RouteBook.shared.epoch;
  final Dio _dio;
  final Duration fallbackDelay;
  final Duration? firstByteLimit;
  final String? Function()? recentHost;
  final Duration receiveLimit;
  final Future<bool> Function(Uint8List)? validate;
  final Map<String, DateTime> _retryAfter = {};
  String? _fastHost;
  String? get lastSuccessfulHost =>
      _routes?.preferred(_retryAfter) ?? _fastHost;
  int _nextBackup = 0;

  Future<Uint8List> fetchBytes(
    List<String> sources, {
    required bool interactive,
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) throw cancelToken!.cancelError!;
    final book = RouteBook.shared;
    final generation = book.epoch;
    if (_generation != generation) {
      _generation = generation;
      _fastHost = null;
      _retryAfter.clear();
      if (_routes != null) _routes = _CoverRoutes();
    }
    final routes = interactive ? _routes : null;
    // 短暂后置连接失败的 CDN，保留它们作为兜底。单张图片 404 不影响其他页。
    final now = DateTime.now();
    _retryAfter.removeWhere((_, until) => !until.isAfter(now));
    final candidates = <String>[];
    final delayed = <String>[];
    for (final url in sources) {
      (_retryAfter.containsKey(Uri.parse(url).host) || book.rank(url, false) < 0
              ? delayed
              : candidates)
          .add(url);
    }
    final fastIndex = interactive
        ? candidates.indexWhere((url) => Uri.parse(url).host == _fastHost)
        : -1;
    if (fastIndex > 0) candidates.insert(0, candidates.removeAt(fastIndex));
    final warmHost = interactive && _fastHost == null
        ? recentHost?.call()
        : null;
    final warmIndex = warmHost == null
        ? -1
        : candidates.indexWhere((url) => Uri.parse(url).host == warmHost);
    if (warmIndex > 0) {
      candidates.insert(1, candidates.removeAt(warmIndex));
    } else if (interactive && routes == null && candidates.length > 2) {
      // 首屏同时触发多个超时时，将备用请求分散到不同线路。
      final index = 1 + _nextBackup++ % (candidates.length - 1);
      candidates.insert(1, candidates.removeAt(index));
    }
    if (candidates.length > 1) {
      final best = candidates.reduce(
        (a, b) => book.rank(a, false) >= book.rank(b, false) ? a : b,
      );
      candidates.insert(0, candidates.removeAt(candidates.indexOf(best)));
    }
    candidates.addAll(delayed);
    var transportFailure = false;
    Future<Uint8List?> fetch(
      String url,
      CancelToken cancel,
      void Function() onData,
    ) async {
      final host = Uri.parse(url).host;
      final elapsed = Stopwatch()..start();
      routes?.begin(host);
      try {
        final response = await _dio.get<List<int>>(
          url,
          cancelToken: cancel,
          onReceiveProgress: (count, _) {
            if (count > 0) onData();
          },
          options: Options(
            responseType: ResponseType.bytes,
            connectTimeout: interactive ? receiveLimit : null,
            validateStatus: (status) =>
                status != null && status >= 200 && status < 300,
            // 仅限制相邻数据包之间的等待，持续传输的大图不受总时长限制。
            receiveTimeout: interactive
                ? receiveLimit
                : const Duration(seconds: 40),
            headers: const {
              'user-agent': JmConstants.mobileUserAgent,
              'referer': JmConstants.referer,
              'accept': 'image/avif,image/webp,image/apng,image/*;q=0.8',
              'x-requested-with': 'com.JMComic3.app',
            },
          ),
        );
        final data = response.data;
        final bytes = data is Uint8List
            ? data
            : Uint8List.fromList(data ?? const []);
        if (bytes.length < 64 ||
            (validate != null && !await validate!(bytes)) ||
            (response.headers['content-type']?.firstOrNull ?? '')
                .toLowerCase()
                .startsWith('text/')) {
          throw const JmNetworkException('图片内容为空');
        }
        if (cancel.isCancelled) return null;
        book.report(
          url,
          false,
          generation,
          elapsed.elapsedMilliseconds,
          true,
          bytes.length,
        );
        if (generation != book.epoch) return bytes;
        _retryAfter.remove(host);
        if (routes != null) {
          routes.success(host, elapsed.elapsedMilliseconds);
        } else if (interactive) {
          _fastHost = host;
        }
        return bytes;
      } on DioException catch (error) {
        final failed =
            error.response == null &&
            (error.type == DioExceptionType.connectionError ||
                error.type == DioExceptionType.connectionTimeout ||
                error.type == DioExceptionType.receiveTimeout ||
                error.error is SocketException ||
                error.error is HttpException);
        if (!cancel.isCancelled &&
            (failed || (error.response?.statusCode ?? 0) >= 500)) {
          book.report(
            url,
            false,
            generation,
            elapsed.elapsedMilliseconds,
            false,
          );
        }
        if (failed && generation == book.epoch) {
          transportFailure = true;
          if (routes?.hasFreshPeer(host, now) != true) {
            _retryAfter[host] = DateTime.now().add(const Duration(seconds: 45));
          }
        }
      } on JmNetworkException {
        if (!cancel.isCancelled) {
          book.report(
            url,
            false,
            generation,
            elapsed.elapsedMilliseconds,
            false,
          );
        }
      } finally {
        routes?.end(host);
      }
      return null;
    }

    // 首包和后续传输停顿都可触发备用线路，每组最多两个请求。
    if (!interactive) {
      for (final source in candidates) {
        final data = await fetch(source, CancelToken(), () {});
        if (data != null) return data;
      }
    }
    Uint8List? result;
    if (interactive && candidates.isNotEmpty) {
      final active = <CancelToken>{};
      CancelToken? primary;
      final first = Completer<Uint8List?>();
      var next = 0;
      Timer? fallback;
      late void Function() startNext;

      void watchProgress() {
        if (active.length != 1 ||
            first.isCompleted ||
            next >= candidates.length) {
          return;
        }
        fallback?.cancel();
        fallback = Timer(
          book.weak ? const Duration(seconds: 3) : fallbackDelay,
          startNext,
        );
      }

      Future<void> attempt(
        String url,
        CancelToken token,
        bool canRotate,
      ) async {
        // 保留主线路的完整连接和接收时间，只轮换一条尚未返回数据的备用线路。
        final limit = firstByteLimit;
        final deadline = canRotate && limit != null
            ? Timer(limit, () {
                if (!first.isCompleted &&
                    next < candidates.length &&
                    active.length == 2) {
                  transportFailure = true;
                  if (routes != null) {
                    final host = Uri.parse(url).host;
                    if (!routes.hasFreshPeer(host, now)) {
                      _retryAfter.putIfAbsent(
                        host,
                        () => DateTime.now().add(const Duration(seconds: 8)),
                      );
                    }
                    // 主请求未完成，但同一图源已快速传完其他封面。
                    // 只在第一次备用轮换时，允许复用该图源再试一次。
                    if (active.contains(primary) &&
                        routes.hasFreshPeer(
                          Uri.parse(candidates.first).host,
                          now,
                        )) {
                      candidates.insert(next, candidates.first);
                    }
                  }
                  token.cancel();
                }
              })
            : null;
        try {
          final data = await fetch(url, token, () {
            deadline?.cancel();
            // 小封面即使一直收到零碎数据也可能耗时很长，正文仍按停顿判断。
            if (routes == null) watchProgress();
          });
          active.remove(token);
          if (first.isCompleted) return;
          if (data != null) {
            first.complete(data);
          } else {
            startNext();
          }
        } catch (error, trace) {
          if (!first.isCompleted) first.completeError(error, trace);
        } finally {
          deadline?.cancel();
        }
      }

      // 一路失败立即补位，不必等另一路也超时才继续。
      startNext = () {
        if (first.isCompleted || active.length >= 2) return;
        if (next >= candidates.length) {
          if (active.isEmpty) first.complete(null);
          return;
        }
        final token = CancelToken();
        active.add(token);
        primary ??= token;
        if (routes != null) {
          // 每次补位都重选，同屏另一张图刚测到的快线路可以立即接手。
          final host = routes.best(
            candidates.skip(next).map((url) => Uri.parse(url).host),
            _retryAfter,
          );
          final index = candidates.indexWhere(
            (url) => Uri.parse(url).host == host,
            next,
          );
          if (index > next) candidates.insert(next, candidates.removeAt(index));
        }
        final url = candidates[next++];
        watchProgress();
        unawaited(attempt(url, token, next == 2 && next < candidates.length));
      };
      try {
        // 卡片离开列表后同时停止主、备用线路，不将主动取消计为线路故障。
        if (cancelToken != null) {
          unawaited(
            cancelToken.whenCancel.then((error) {
              if (!first.isCompleted) first.completeError(error);
            }),
          );
        }
        startNext();
        result = await first.future;
      } finally {
        fallback?.cancel();
        for (final token in active) {
          token.cancel();
        }
      }
    }
    if (result != null) return result;
    if (transportFailure) throw const JmTransportException('图片加载失败，请检查网络');
    throw const JmNetworkException('图片加载失败，请检查网络');
  }
}
