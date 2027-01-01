import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/models/paged.dart';
import '../../core/utils/json_utils.dart';

/// 列表接口的 `data` 可能是对象（含 content/total）或直接数组。
PagedAlbums<AlbumSummary> parseAlbumPage(
  dynamic data, {
  required String? imageHost,
  required int page,
  int pageSize = 80,
  bool requireComplete = false,
}) {
  List<dynamic>? rawItems;
  int total = 0;
  if (data is List) {
    rawItems = data;
  } else if (data is Map) {
    final map = Map<String, dynamic>.from(data);
    total = jInt(jFirst(map, ['total', 'count']));
    for (final key in const ['content', 'list', 'data', 'albums', 'photos']) {
      final value = map[key];
      if (value is List) {
        rawItems = value;
        break;
      }
    }
  }
  if (rawItems == null) throw const JmFormatException('接口未返回漫画列表');
  final rawCount = rawItems.length;
  final items = rawItems
      .whereType<Map>()
      .map(
        (item) => AlbumSummary.fromJson(
          Map<String, dynamic>.from(item),
          imageHost: imageHost,
        ),
      )
      .where((album) => album.id.isNotEmpty)
      .where((album) => RegExp(r'^\d+$').hasMatch(album.id))
      .where((album) {
        final name = album.title.trim().toLowerCase();
        return name.isNotEmpty &&
            name != 'zq' &&
            // 正常作品的标题也可能以 [禁漫天堂] 署名。
            name != '禁漫天堂' &&
            album.coverUrl.trim().isNotEmpty;
      })
      .toList(growable: false);
  if (requireComplete && (rawCount != items.length || total < 0)) {
    throw const JmFormatException('收藏列表数据不完整');
  }
  return PagedAlbums<AlbumSummary>(
    items: items,
    total: total,
    page: page,
    // 先按原始条数判断，避免占位项被过滤后提前截断分页。
    hasMore:
        rawCount > 0 &&
        (total > 0
            ? (page - 1) * pageSize + rawCount < total
            : rawCount >= pageSize),
  );
}
