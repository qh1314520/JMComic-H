import 'package:flutter/services.dart';

import '../../core/errors/jm_exception.dart';

abstract interface class AccountSessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class PlatformAccountSessionStore implements AccountSessionStore {
  const PlatformAccountSessionStore();

  static const _channel = MethodChannel(
    'app.jmcomic.jmcomic_h/account_session',
  );

  @override
  Future<String?> read() => _call<String>('read');

  @override
  Future<void> write(String value) async {
    await _call<void>('write', value);
  }

  @override
  Future<void> clear() async {
    await _call<void>('clear');
  }

  Future<T?> _call<T>(String method, [String? value]) async {
    try {
      return await _channel.invokeMethod<T>(method, value);
    } on MissingPluginException {
      throw const JmUnsupportedException('当前平台不支持会话持久化');
    } on PlatformException {
      throw const JmException('无法访问本机安全存储');
    }
  }
}
