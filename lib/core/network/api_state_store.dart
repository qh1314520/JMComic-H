import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../constants/jm_constants.dart';
import '../models/remote_setting.dart';

/// 协议状态（线路、版本、图源、发布页）的持久化。
/// 单独一层，避免页面/仓库直接读写 SharedPreferences。
class ApiStateStore {
  ApiStateStore(this._prefs);

  final SharedPreferences _prefs;

  bool signedOn(int uid, String day) =>
      _prefs.getString('account.daily.$uid') == day;

  Future<void> markSigned(int uid, String day) async {
    final previous = _prefs.getString('account.daily.$uid');
    if (!await _prefs.setString('account.daily.$uid', day)) {
      throw StateError('签到日期保存失败');
    }
    final key = 'calendar.$uid';
    final dates = {...?_prefs.getStringList(key), ?previous, day};
    await _prefs.setStringList(key, dates.toList()..sort());
  }

  static const _kBaseUrl = 'jm.api.base';
  static const _kVersion = 'jm.api.version';
  static const _kImageHost = 'jm.api.imageHost';
  static const _kReleasePage = 'jm.api.releasePage';
  static const _kMainWebHost = 'jm.api.mainWebHost';
  static const _kDomains = 'jm.api.domains';

  String? get baseUrl => _prefs.getString(_kBaseUrl);

  set baseUrl(String? value) {
    if (value == null || value.isEmpty) {
      _prefs.remove(_kBaseUrl);
    } else {
      _prefs.setString(_kBaseUrl, value);
    }
  }

  String get apiVersion =>
      _prefs.getString(_kVersion) ?? JmConstants.defaultApiVersion;

  String get imageHost =>
      _prefs.getString(_kImageHost) ?? JmConstants.defaultImageHost;

  String get releasePage =>
      _prefs.getString(_kReleasePage) ?? JmConstants.releasePage;

  String get mainWebHost => _prefs.getString(_kMainWebHost) ?? '18comic.vip';

  List<String> get cachedDomains {
    final raw = _prefs.getString(_kDomains);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .map((item) => item.toString())
            .where((item) => item.isNotEmpty)
            .toList();
      }
    } catch (_) {
      // 损坏的缓存不应阻断启动。
    }
    return const [];
  }

  Future<void> saveDomains(List<String> domains) async {
    await _prefs.setString(_kDomains, jsonEncode(domains));
  }

  Future<void> applySetting(RemoteSetting setting, {String? baseUrl}) async {
    // 先同步更新各字段的内存值，让胜出后的首个请求直接用新版本和图源。
    await Future.wait([
      if (baseUrl != null && baseUrl.isNotEmpty)
        _prefs.setString(_kBaseUrl, baseUrl),
      _prefs.setString(_kVersion, setting.apiVersion),
      _prefs.setString(_kImageHost, setting.imageHost),
      _prefs.setString(_kReleasePage, setting.releasePage),
      _prefs.setString(_kMainWebHost, setting.mainWebHost),
    ]);
  }
}
