/// 统一的、可直接展示给用户的异常。
class JmException implements Exception {
  const JmException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message;
}

class JmNetworkException extends JmException {
  const JmNetworkException(super.message);
}

/// A request failed before a usable server response arrived.
class JmTransportException extends JmNetworkException {
  const JmTransportException(super.message);
}

class JmApiException extends JmException {
  const JmApiException(super.message, {super.code});
}

class JmFormatException extends JmException {
  const JmFormatException(super.message);
}

class JmOfflineException extends JmException {
  const JmOfflineException(super.message);
}

class JmUnsupportedException extends JmException {
  const JmUnsupportedException(super.message);
}

String friendlyError(Object error) {
  if (error is JmException) return error.message;
  final text = error.toString();
  if (text.contains('SocketException') || text.contains('Connection')) {
    return '网络连接失败，请检查网络后重试';
  }
  if (text.contains('TimeoutException') || text.contains('timeout')) {
    return '请求超时，请稍后重试';
  }
  return '加载失败，请稍后重试';
}
