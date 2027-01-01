/// 把 17182 显示为 1.7万；小于一万保持原样。
String formatCount(num value) {
  final count = value.toInt();
  if (count < 10000) return '$count';
  final wan = count / 10000;
  if (wan == wan.truncateToDouble()) {
    return '${wan.toStringAsFixed(0)}万';
  }
  return '${wan.toStringAsFixed(wan >= 10 ? 0 : 1)}万';
}

/// 首页分组的标题带有「→ 右滑看更多 →」之类的运营文案，去掉后只保留主题。
String cleanSectionTitle(String raw) {
  var title = raw
      .replaceAll(RegExp(r'[→»>]+'), ' ')
      .replaceAll('右滑看更多', ' ')
      .replaceAll('查看更多', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  title = title.replaceAll(RegExp(r'^[·\-—\s]+|[·\-—\s]+$'), '');
  return title.isEmpty ? '推荐' : title;
}

/// 章节目录里去掉重复的漫画标题，只保留「第 N 话」。
String chapterDisplayName(String name, String albumTitle) {
  var result = name.trim();
  if (albumTitle.trim().isNotEmpty) {
    result = result.replaceFirst(albumTitle.trim(), '').trim();
  }
  result = result.replaceAll(RegExp(r'^[-—·\s]+'), '').trim();
  return result.isEmpty ? name.trim() : result;
}
