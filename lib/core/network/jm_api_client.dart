import 'dart:convert';

import 'package:dio/dio.dart';

import '../constants/jm_constants.dart';
import '../crypto/aes_ecb.dart';
import '../crypto/jm_token.dart';
import '../errors/jm_exception.dart';
import 'api_state_store.dart';
import 'domain_resolver.dart';
import 'route_book.dart';

/// 移动 API 客户端：负责 token 头、响应解密、错误归一化与线路一次重试。
///
/// 协议要点（已在真实环境验证）：
/// - `token = md5(ts + secret)`，`tokenparam = "ts,version"`
/// - `data` 为字符串时用 `md5(ts + DataSecret)` 做 AES-256-ECB/PKCS7 解密
/// - `/chapter_view_template` 使用章节 token，且返回 HTML 而非加密 JSON
class JmApiClient {
  JmApiClient({
    required Dio dio,
    required DomainResolver resolver,
    required ApiStateStore store,
  }) : _dio = dio,
       _resolver = resolver,
       _store = store;

  final Dio _dio;
  final DomainResolver _resolver;
  final ApiStateStore _store;

  DomainResolver get resolver => _resolver;
  ApiStateStore get state => _store;

  Future<dynamic> getJson(
    String path, {
    Map<String, Object?> query = const {},
    bool chapterToken = false,
  }) async {
    JmException? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      final base = await _resolver.ensureBase(force: attempt > 0);
      final book = RouteBook.shared;
      final generation = book.epoch;
      final watch = Stopwatch()..start();
      try {
        final response = await _requestJson(
          base,
          path,
          query,
          chapterToken,
          fastRetry: attempt == 0 && _interactiveReads.contains(path),
        );
        book.report(base, true, generation, watch.elapsedMilliseconds, true);
        return response.data;
      } on JmException catch (error) {
        lastError = error;
        final shouldRetry =
            error is JmNetworkException || error is JmFormatException;
        if (!shouldRetry || attempt == 1) rethrow;
        book.report(base, true, generation, watch.elapsedMilliseconds, false);
        _resolver.markFailed(base);
      } on DioException catch (error) {
        lastError = JmNetworkException('网络连接失败：${error.type.name}');
        if (attempt == 1) throw lastError;
        book.report(base, true, generation, watch.elapsedMilliseconds, false);
        _resolver.markFailed(base);
      }
    }
    throw lastError ?? const JmNetworkException('请求失败');
  }

  Future<Map<String, dynamic>> getJsonMap(
    String path, {
    Map<String, Object?> query = const {},
    bool chapterToken = false,
  }) async {
    final data = await getJson(path, query: query, chapterToken: chapterToken);
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) return {'data': data};
    throw const JmFormatException('接口数据结构异常');
  }

  Future<JmJsonResponse> accountRequest(
    String path, {
    Uri? origin,
    String? avs,
    String? bearer,
    Map<String, Object?> query = const {},
    Map<String, String>? form,
  }) async {
    if (!path.startsWith('/') ||
        path.startsWith('//') ||
        (origin == null && (avs != null || bearer != null))) {
      throw const JmException('账号请求缺少有效的会话线路');
    }
    final base = origin ?? Uri.tryParse(await _resolver.ensureBase());
    if (base == null || !isAccountOrigin(base)) {
      throw const JmNetworkException('当前线路不支持安全登录');
    }
    try {
      return await _requestJson(
        base.origin,
        path,
        query,
        false,
        form: form,
        avs: avs,
        bearer: bearer,
        account: true,
      );
    } on DioException catch (error) {
      // Dio exceptions retain request data and headers.
      throw JmNetworkException('网络连接失败：${error.type.name}');
    }
  }

  Future<String> getText(
    String path, {
    Map<String, Object?> query = const {},
    bool chapterToken = true,
  }) async {
    JmException? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      final base = await _resolver.ensureBase(force: attempt > 0);
      final book = RouteBook.shared;
      final generation = book.epoch;
      final watch = Stopwatch()..start();
      final token = JmToken.create(
        secret: chapterToken
            ? JmConstants.chapterTokenSecret
            : JmConstants.appTokenSecret,
        version: _store.apiVersion,
      );
      try {
        final response = await _dio.get<String>(
          '$base$path',
          queryParameters: _stringParams(query),
          options: Options(
            responseType: ResponseType.plain,
            validateStatus: (_) => true,
            headers: _headers(token),
          ),
        );
        final status = response.statusCode ?? 0;
        final body = response.data ?? '';
        final trimmed = body.trimLeft();
        if (status != 200 || trimmed.isEmpty) {
          throw JmNetworkException('线路返回 HTTP $status');
        }
        if (!trimmed.startsWith('<')) {
          throw const JmFormatException('章节模板返回异常，请切换线路重试');
        }
        book.report(base, true, generation, watch.elapsedMilliseconds, true);
        return body;
      } on JmException catch (error) {
        lastError = error;
        if (attempt == 1) rethrow;
        book.report(base, true, generation, watch.elapsedMilliseconds, false);
        _resolver.markFailed(base);
      } on DioException catch (error) {
        lastError = JmNetworkException('网络连接失败：${error.type.name}');
        if (attempt == 1) throw lastError;
        book.report(base, true, generation, watch.elapsedMilliseconds, false);
        _resolver.markFailed(base);
      }
    }
    throw lastError ?? const JmNetworkException('章节模板加载失败');
  }

  // 小型只读列表首轮停顿时早点换线。第二次仍给慢网完整的传输时间。
  static const _interactiveReads = {
    '/latest',
    '/categories',
    '/categories/filter',
    '/search',
    '/week',
    '/week/filter',
    '/album',
  };

  Future<JmJsonResponse> _requestJson(
    String base,
    String path,
    Map<String, Object?> query,
    bool chapterToken, {
    Map<String, String>? form,
    String? avs,
    String? bearer,
    bool account = false,
    bool fastRetry = false,
  }) async {
    final token = JmToken.create(
      secret: chapterToken
          ? JmConstants.chapterTokenSecret
          : JmConstants.appTokenSecret,
      version: _store.apiVersion,
    );
    final response = await _dio.request<String>(
      '$base$path',
      queryParameters: _stringParams(query),
      data: form,
      options: Options(
        method: form == null ? 'GET' : 'POST',
        connectTimeout: fastRetry ? const Duration(seconds: 4) : null,
        receiveTimeout: fastRetry ? const Duration(seconds: 5) : null,
        contentType: form == null ? null : Headers.formUrlEncodedContentType,
        followRedirects: account ? false : null,
        responseType: ResponseType.plain,
        validateStatus: (_) => true,
        headers: {
          ..._headers(token),
          if (avs != null) 'cookie': 'AVS=$avs',
          if (bearer != null) 'authorization': 'Bearer $bearer',
          if (account) 'cache-control': 'no-cache, no-store',
        },
      ),
    );
    final status = response.statusCode ?? 0;
    final body = response.data ?? '';
    final trimmed = body.trimLeft();
    if (status != 200) {
      if ((!account && status == 403) || status == 429 || status >= 500) {
        throw JmNetworkException('线路返回 HTTP $status');
      }
      throw JmApiException('请求失败（HTTP $status）', code: status);
    }
    if (trimmed.isEmpty) {
      throw const JmNetworkException('接口返回空响应');
    }
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      throw const JmNetworkException('线路返回了非接口内容');
    }

    final json = _decodeJson(trimmed);
    if (json is! Map<String, dynamic>) {
      throw const JmFormatException('接口响应格式异常');
    }
    final rawCode = json['code'] ?? json['status'] ?? json['status_code'];
    final code =
        int.tryParse(rawCode?.toString() ?? '') ??
        (rawCode?.toString().toLowerCase() == 'ok' ? 200 : -1);
    if (code != 200) {
      final message = account
          ? null
          : _firstString(json, [
              'errorMsg',
              'error_msg',
              'msg',
              'message',
              'error',
            ]);
      throw JmApiException(
        message == null || message.isEmpty ? '接口返回错误（$code）' : message,
        code: code,
      );
    }

    var data = json['data'];
    if (data == null) {
      throw const JmFormatException('接口未返回数据');
    }
    if (data is String) {
      final String plain;
      try {
        plain = aesEcbDecryptBase64(data, token.dataKey);
      } catch (_) {
        throw const JmFormatException('接口响应解密失败');
      }
      data = _decodeJson(plain);
    }
    return JmJsonResponse._(data, response.realUri, response.headers);
  }

  Map<String, String> _headers(JmToken token) {
    return {
      'user-agent': JmConstants.mobileUserAgent,
      'token': token.token,
      'tokenparam': token.tokenParam,
      'accept': 'application/json, text/plain, */*',
      'accept-language': 'zh-CN,zh;q=0.9,en;q=0.8',
    };
  }

  Map<String, String> _stringParams(Map<String, Object?> query) {
    final result = <String, String>{};
    for (final entry in query.entries) {
      final value = entry.value;
      if (value != null) result[entry.key] = value.toString();
    }
    return result;
  }

  dynamic _decodeJson(String text) {
    var source = text;
    final objectStart = source.indexOf('{');
    final arrayStart = source.indexOf('[');
    final starts = [objectStart, arrayStart].where((index) => index >= 0);
    if (starts.isEmpty) {
      throw const JmFormatException('接口响应不是有效 JSON');
    }
    final start = starts.reduce((a, b) => a < b ? a : b);
    source = source.substring(start);
    try {
      return jsonDecode(source);
    } catch (_) {
      throw const JmFormatException('接口响应解析失败');
    }
  }

  String? _firstString(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }
}

bool isAccountOrigin(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host.isNotEmpty &&
    uri.userInfo.isEmpty &&
    (uri.path.isEmpty || uri.path == '/') &&
    !uri.hasQuery &&
    !uri.hasFragment;

class JmJsonResponse {
  const JmJsonResponse._(this.data, this.uri, this.headers);

  final Object? data;
  final Uri uri;
  final Headers headers;
}
