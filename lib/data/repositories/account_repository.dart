import 'dart:convert';
import 'dart:io';

import '../../core/errors/jm_exception.dart';
import '../../core/models/account.dart';
import '../../core/models/album.dart';
import '../../core/models/paged.dart';
import '../../core/network/jm_api_client.dart';
import '../../core/utils/json_utils.dart';
import '../local/account_session_store.dart';
import 'parse_helpers.dart';

part 'account_actions.dart';

class AccountRepository {
  AccountRepository(this._api, this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final JmApiClient _api;
  final AccountSessionStore _store;
  final DateTime Function() _now;

  Future<AccountProfile?> restore() async => (await _readSession())?.profile;

  Future<AccountProfile> login(String username, String password) async {
    final account = username.trim();
    if (account.isEmpty || password.isEmpty) {
      throw const JmException('请输入账号和密码');
    }
    final response = await _api.accountRequest(
      '/login',
      form: {'username': account, 'password': password},
    );
    final data = _object(response.data, '登录响应格式异常');
    final session = _AccountSession.create(
      Uri.parse(response.uri.origin),
      data,
      avs:
          _ticket(data['s'] ?? data['AVS'] ?? data['avs']) ??
          _avsCookie(response),
      bearer: _ticket(data['jwttoken']),
    );
    await _store.write(jsonEncode(session.toJson()));
    try {
      return await _refreshProfile(session);
    } on JmException {
      // 登录已成功；资料刷新失败时保留登录响应里的资料，不把用户挡在门外。
      return session.profile;
    }
  }

  /// 用已保存的会话读取最新积分、经验与等级；不会清空登录时下发的 Bearer。
  Future<AccountProfile> refresh() async {
    final session = await _readSession();
    if (session == null) {
      throw const JmApiException('请先登录 JMComic 账号', code: 401);
    }
    try {
      return await _refreshProfile(session);
    } on JmApiException catch (error) {
      if (error.code == 401) {
        throw const JmApiException('会话已失效，请重新登录', code: 401);
      }
      rethrow;
    }
  }

  Future<void> logout() => _store.clear();

  String get localDay => _now().toLocal().toIso8601String().substring(0, 10);

  bool signedToday(int uid) => _api.state.signedOn(uid, localDay);

  Future<void> prepareCheckIn() async {
    // 共享首页的初始化任务，等站点配置就绪。账号请求仍使用原登录线路。
    await _api.resolver.ensureBase();
  }

  Future<DailyStatus?> dailyStatus() async {
    final session = await _readSession();
    if (session == null) return null;
    final day = localDay;
    final result = await _daily(session);
    if (result.signedToday == true && day == localDay) {
      await _api.state.markSigned(session.profile.id, day);
    }
    return result;
  }

  Future<CheckInResult> checkIn({
    bool Function()? canAutoSubmit,
    int? expectedUid,
  }) async {
    final session = await _readSession();
    if (session == null ||
        (expectedUid != null && session.profile.id != expectedUid)) {
      throw const JmApiException('请先登录 JMComic 账号', code: 401);
    }
    final uid = session.profile.id;
    final day = localDay;
    if (canAutoSubmit != null && signedToday(uid)) {
      return const CheckInResult(alreadySigned: true);
    }
    final before = await _daily(session);
    if (day != localDay) throw const JmException('日期已变更，请刷新签到状态');
    if (before.signedToday == true) {
      await _api.state.markSigned(uid, day);
      return const CheckInResult(alreadySigned: true);
    }
    // 自动签到仅在站点明确返回未签到，且用户仍启用该功能时提交。
    if (canAutoSubmit != null &&
        (before.signedToday != false || !canAutoSubmit() || signedToday(uid))) {
      throw const JmException('未执行自动签到，请核对今日签到状态');
    }
    String? reward;
    try {
      final response = await _api.accountRequest(
        '/daily_chk',
        origin: session.origin,
        avs: session.avs,
        bearer: session.bearer,
        form: {
          'user_id': '${session.profile.id}',
          'daily_id': '${before.eventId}',
        },
      );
      final data = response.data;
      final message = data is Map ? data['msg'] ?? data['message'] : data;
      if (message is String &&
          RegExp(r'^(?:今日|今天)(?:已|已经|已經)(?:簽到|签到)(?:了)?[!！。]?$')
              .hasMatch(message.trim())) {
        if (day == localDay) await _api.state.markSigned(uid, day);
        return const CheckInResult(alreadySigned: true);
      }
      if (message is String &&
          RegExp(
            r'^(?:Jcoin|EXP):\s*[0-9]+(?:\s+(?:Jcoin|EXP):\s*[0-9]+)*$',
            caseSensitive: false,
          ).hasMatch(message.trim())) {
        reward = message.trim();
      }
    } on JmException catch (error) {
      if (error.code == 401) rethrow;
      // An inconclusive write may already have landed. Read back, never replay.
    }

    // 明确的奖励回执已确认写入，其他响应先回读站点状态。
    if (reward == null) {
      final DailyStatus after;
      try {
        after = await _daily(session);
      } on JmException catch (error) {
        if (error.code == 401) rethrow;
        throw const JmException('未能确认签到结果，请刷新签到状态');
      }
      if (after.signedToday != true || day != localDay) {
        throw const JmException('站点未确认今日签到，请刷新签到状态');
      }
    }
    if (day == localDay) await _api.state.markSigned(uid, day);
    AccountProfile? profile;
    try {
      profile = await _refreshProfile(session);
    } on JmException {
      // 签到已被站点确认；资料刷新失败不应把成功报成失败。
    }
    return CheckInResult(
      alreadySigned: false,
      reward: reward,
      profile: profile,
    );
  }

  /// `GET /login` 携带会话即返回最新资料，不会下发新的 jwttoken，因此不动 Bearer。
  Future<AccountProfile> _refreshProfile(_AccountSession session) async {
    final response = await _api.accountRequest(
      '/login',
      origin: session.origin,
      avs: session.avs,
      bearer: session.bearer,
    );
    final profile = AccountProfile.fromJson(
      _object(response.data, '站点未返回账号资料，请稍后重试'),
      previous: session.profile,
    );
    if (profile.id != session.profile.id) {
      throw const JmFormatException('返回的账号资料与当前账号不一致');
    }
    await _store.write(
      jsonEncode(
        _AccountSession(
          session.origin,
          profile,
          session.avs,
          session.bearer,
        ).toJson(),
      ),
    );
    return profile;
  }

  Future<DailyStatus> _daily(_AccountSession session) async {
    final response = await _api.accountRequest(
      '/daily',
      origin: session.origin,
      avs: session.avs,
      bearer: session.bearer,
      query: {'user_id': session.profile.id},
    );
    return DailyStatus.fromJson(
      _object(response.data, '站点未返回签到活动，可能需要重新登录'),
      _now(),
    );
  }

  Future<_AccountSession?> _readSession() async {
    final raw = await _store.read();
    if (raw == null) return null;
    try {
      final root = _object(jsonDecode(raw), '会话数据异常');
      final origin = Uri.parse(root['origin'] as String);
      return _AccountSession.create(
        origin,
        _object(root['profile'], '会话资料异常'),
        avs: _ticket(root['avs']),
        bearer: _ticket(root['bearer']),
      );
    } on Object {
      throw const JmException('本机会话无法恢复，请清除后重新登录');
    }
  }

  String? _avsCookie(JmJsonResponse response) {
    for (final header
        in response.headers[HttpHeaders.setCookieHeader] ?? const <String>[]) {
      try {
        final cookie = Cookie.fromSetCookieValue(header);
        final expires = cookie.expires;
        if (cookie.name == 'AVS' &&
            (cookie.maxAge == null || cookie.maxAge! > 0) &&
            (expires == null || expires.isAfter(_now()))) {
          return _ticket(cookie.value);
        }
      } on FormatException {
        // Ignore malformed Set-Cookie values without exposing them.
      }
    }
    return null;
  }
}

class CheckInResult {
  const CheckInResult({required this.alreadySigned, this.reward, this.profile});

  final bool alreadySigned;
  final String? reward;

  /// 签到确认后重新读取的资料；刷新失败时为 null，界面沿用原有资料。
  final AccountProfile? profile;
}

class _AccountSession {
  const _AccountSession(this.origin, this.profile, this.avs, this.bearer);

  factory _AccountSession.create(
    Uri origin,
    Map<String, dynamic> profile, {
    required String? avs,
    required String? bearer,
  }) {
    if (!isAccountOrigin(origin) || (avs == null && bearer == null)) {
      throw const JmFormatException('登录响应未提供可用的会话凭据');
    }
    return _AccountSession(
      origin,
      AccountProfile.fromJson(profile),
      avs,
      bearer,
    );
  }

  final Uri origin;
  final AccountProfile profile;
  final String? avs;
  final String? bearer;

  Map<String, Object?> toJson() => {
    'origin': origin.origin,
    'profile': profile.toJson(),
    'avs': avs,
    'bearer': bearer,
  };
}

Map<String, dynamic> _object(Object? value, String error) {
  if (value is Map<String, dynamic>) return value;
  throw JmFormatException(error);
}

String? _ticket(Object? value) {
  if (value is! String || value.isEmpty) return null;
  // RFC 6265 cookie-octet; also admits the Bearer characters used by the API.
  return value.codeUnits.every(
        (c) =>
            c >= 0x21 &&
            c <= 0x7e &&
            c != 0x22 &&
            c != 0x2c &&
            c != 0x3b &&
            c != 0x5c,
      )
      ? value
      : null;
}
