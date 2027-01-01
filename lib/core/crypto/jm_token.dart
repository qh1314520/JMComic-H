import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../constants/jm_constants.dart';

String md5Hex(String input) => md5.convert(utf8.encode(input)).toString();

/// `token = md5(timestamp + secret)`，`tokenparam = "timestamp,version"`。
class JmToken {
  const JmToken({
    required this.timestamp,
    required this.token,
    required this.tokenParam,
  });

  final int timestamp;
  final String token;
  final String tokenParam;

  factory JmToken.create({
    required String secret,
    required String version,
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    return JmToken(
      timestamp: timestamp,
      token: md5Hex('$timestamp$secret'),
      tokenParam: '$timestamp,$version',
    );
  }

  /// 响应解密密钥：`md5(timestamp + DataSecret)`。
  String get dataKey => md5Hex('$timestamp${JmConstants.dataSecret}');
}
