import '../../core/utils/json_utils.dart';
import 'album.dart';

class HomeSection {
  const HomeSection({
    required this.id,
    required this.title,
    required this.albums,
    this.type = '',
    this.slug = '',
    this.filterValue = '',
  });

  final String id;
  final String title;
  final List<AlbumSummary> albums;
  final String type;
  final String slug;
  final String filterValue;

  factory HomeSection.fromJson(Map<String, dynamic> json, {String? imageHost}) {
    final content = _albumList(json, imageHost);
    return HomeSection(
      id: jString(jFirst(json, ['id', 'filter_val'])),
      title: jString(jFirst(json, ['title', 'name'])),
      albums: content,
      type: jString(json['type']),
      slug: jString(json['slug']),
      filterValue: jString(jFirst(json, ['filter_val', 'filterValue'])),
    );
  }

  static List<AlbumSummary> _albumList(
    Map<String, dynamic> json,
    String? imageHost,
  ) {
    for (final key in const ['content', 'list', 'albums', 'photos']) {
      final value = json[key];
      if (value is List) {
        return value
            .whereType<Map>()
            .map(
              (item) => AlbumSummary.fromJson(
                Map<String, dynamic>.from(item),
                imageHost: imageHost,
              ),
            )
            .where((album) => album.id.isNotEmpty)
            .toList(growable: false);
      }
    }
    return const [];
  }
}
