import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// AES-ECB / PKCS7。协议里的密钥是 32 个字符的 MD5 十六进制串，
/// 因此实际使用 AES-256（Java 侧 `SecretKeySpec` 也按 32 字节处理）。

String aesEcbDecryptBase64(String cipherText, String key) {
  final encrypted = base64Decode(cipherText);
  final keyBytes = Uint8List.fromList(utf8.encode(key));
  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    ECBBlockCipher(AESEngine()),
  );
  cipher.init(
    false,
    PaddedBlockCipherParameters<CipherParameters, CipherParameters?>(
      KeyParameter(keyBytes),
      null,
    ),
  );
  final plain = cipher.process(encrypted);
  return utf8.decode(plain);
}

String aesEcbEncryptBase64(String plainText, String key) {
  final keyBytes = Uint8List.fromList(utf8.encode(key));
  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    ECBBlockCipher(AESEngine()),
  );
  cipher.init(
    true,
    PaddedBlockCipherParameters<CipherParameters, CipherParameters?>(
      KeyParameter(keyBytes),
      null,
    ),
  );
  final encrypted = cipher.process(Uint8List.fromList(utf8.encode(plainText)));
  return base64Encode(encrypted);
}
