import '../constants/jm_constants.dart';

/// 站点头像可能是带版本号的文件名、相对路径或完整 CDN 地址。
String? resolveAvatarUrl(String? imageHost, String? avatar) {
  final raw = avatar?.trim() ?? '';
  final source = Uri.tryParse(raw);
  if (source == null ||
      source.pathSegments.isEmpty ||
      source.userInfo.isNotEmpty) {
    return null;
  }
  final name = source.pathSegments.last.toLowerCase();
  if (const {'', 'null', 'undefined', '0', 'false'}.contains(name) ||
      RegExp(
        r'^(?:nopic|no[-_]?avatar|default(?:[-_]?avatar)?)(?:[-_](?:male|female))?(?:\.\w+)?$',
      ).hasMatch(name)) {
    return null;
  }
  if (source.hasAuthority) {
    if (source.host.isEmpty ||
        !const {'', 'https', 'http'}.contains(source.scheme)) {
      return null;
    }
    return source.replace(scheme: 'https').toString();
  }
  if (source.hasScheme || source.pathSegments.contains('..')) return null;
  final host = _normalizeHost(imageHost ?? JmConstants.defaultImageHost);
  final path = raw.replaceFirst(RegExp(r'^/+'), '');
  return path.startsWith('media/') ? '$host/$path' : '$host/media/users/$path';
}

/// 统一生成封面与页面图片地址。`image` 字段在列表接口里经常为空，
/// 此时按官方规则用 `media/albums/{id}_3x4.jpg` 合成。
String resolveCoverUrl(String? imageHost, String albumId, String? rawImage) {
  final host = _normalizeHost(imageHost ?? JmConstants.defaultImageHost);
  final raw = rawImage?.trim() ?? '';
  if (raw.isEmpty) return '$host/media/albums/${albumId}_3x4.jpg';
  if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
  if (raw.startsWith('//')) return 'https:$raw';
  if (raw.startsWith('/')) return '$host$raw';
  if (raw.startsWith('media/')) return '$host/$raw';
  if (raw.contains('/')) return '$host/${raw.replaceFirst(RegExp(r'^/+'), '')}';
  if (raw.contains('.')) return '$host/media/albums/$raw';
  return '$host/media/albums/${raw}_3x4.jpg';
}

String coverUrlForHost(String host, String albumId) {
  return '${_normalizeHost(host)}/media/albums/${albumId}_3x4.jpg';
}

String pageUrlForHost({
  required String host,
  required String chapterId,
  required String fileName,
  String cacheSuffix = '',
}) {
  return '${_normalizeHost(host)}/media/photos/$chapterId/$fileName$cacheSuffix';
}

/// 同一路径替换 CDN 主机，用于图片加载失败后的重试。
List<String> pageUrlCandidates(String originalUrl) {
  final uri = Uri.tryParse(originalUrl);
  if (uri == null || uri.host.isEmpty) return [originalUrl];
  final result = <String>[];
  final seen = <String>{};
  for (final host in [uri.host, ...JmConstants.imageHosts.map(_hostOnly)]) {
    if (host.isEmpty || !seen.add(host)) continue;
    result.add(uri.replace(scheme: 'https', host: host).toString());
  }
  return result;
}

List<String> coverCandidates(String albumId, {String? preferredUrl}) {
  final result = <String>[];
  final seen = <String>{};
  if (preferredUrl != null && preferredUrl.isNotEmpty) {
    result.add(preferredUrl);
    final uri = Uri.tryParse(preferredUrl);
    if (uri != null) seen.add(uri.host);
  }
  for (final host in JmConstants.imageHosts) {
    final normalized = _hostOnly(host);
    if (normalized.isEmpty || !seen.add(normalized)) continue;
    result.add(coverUrlForHost(host, albumId));
  }
  return result;
}

String _hostOnly(String url) {
  final uri = Uri.tryParse(url);
  if (uri != null && uri.host.isNotEmpty) return uri.host;
  return url.replaceFirst(RegExp(r'^https?://'), '').split('/').first;
}

String _normalizeHost(String host) {
  final trimmed = host.trim().replaceFirst(RegExp(r'/+$'), '');
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  return 'https://$trimmed';
}
