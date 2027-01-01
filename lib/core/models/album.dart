import 'dart:convert';

import '../../core/utils/image_urls.dart';
import '../../core/utils/json_utils.dart';

// Only extract human-readable fields. Never match IDs, URLs or map keys.
List<String> _names(Object? value, {bool tags = false}) {
  final result = <String>{};
  void collect(Object? item, {bool split = false}) {
    if (item is List) {
      for (final child in item) {
        collect(child);
      }
    } else if (item is Map) {
      for (final key in const [
        'name',
        'title',
        'label',
        'text',
        'tagName',
        'tag_name',
        'tagTitle',
        'tag_title',
        'labelName',
        'label_name',
        'authorName',
        'author_name',
        'tag',
      ]) {
        collect(item[key]);
      }
      if (item['name'] == null &&
          item['title'] == null &&
          item['label'] == null) {
        collect(item['value']);
      }
    } else if (item is String) {
      final text = item.trim();
      if (text.isEmpty) return;
      if (split && text.startsWith('[') && text.endsWith(']')) {
        try {
          collect(jsonDecode(text));
          return;
        } on FormatException {
          // A literal tag can itself be bracketed.
        }
      }
      if (split) {
        result.addAll(
          text.split(RegExp(r'[\s,，、;；|]+')).where((s) => s.isNotEmpty),
        );
      } else {
        result.add(text);
      }
    }
  }

  collect(value, split: tags);
  return result.toList(growable: false);
}

List<String> _tags(Map<String, dynamic> json) => {
  for (final key in const [
    'tags',
    'tagList',
    'tag_list',
    'tag',
    'labels',
    'labelList',
    'label_list',
  ])
    if (json[key] case final value?) ..._names(value, tags: true),
}.toList(growable: false);

List<String> _authors(Map<String, dynamic> json) => {
  for (final key in const ['author', 'authors', 'authorName', 'author_name'])
    if (json[key] case final value?) ..._names(value),
}.toList(growable: false);

String _description(Map<String, dynamic> json) => {
  for (final key in const [
    'description',
    'desc',
    'intro',
    'introduction',
    'introduce',
    'content',
    'summary',
    'synopsis',
    'brief',
    'albumDescription',
    'album_description',
    'albumDesc',
    'album_desc',
  ])
    if (json[key] case String text when text.trim().isNotEmpty) text.trim(),
}.join('\n');

class AlbumSummary {
  const AlbumSummary({
    required this.id,
    required this.title,
    required this.author,
    required this.coverUrl,
    this.description = '',
    this.tags = const [],
    this.totalPhotos = 0,
    this.category = '',
    this.updatedAt = 0,
  });

  final String id;
  final String title;
  final String author;
  final String coverUrl;
  final String description;
  final List<String> tags;
  final int totalPhotos;
  final String category;
  final int updatedAt;

  factory AlbumSummary.fromJson(
    Map<String, dynamic> json, {
    String? imageHost,
    int? fallbackUpdatedAt,
  }) {
    final id = jString(jFirst(json, ['id', 'album_id', 'aid', 'photo_id']));
    final rawImage = jStringOrNull(
      jFirst(json, ['image', 'cover', 'photo', 'thumb']),
    );
    final categoryJson = json['category'];
    return AlbumSummary(
      id: id,
      title: jString(jFirst(json, ['name', 'title'])),
      author: _authors(json).join(' / '),
      description: _description(json),
      tags: _tags(json),
      coverUrl: resolveCoverUrl(imageHost, id, rawImage),
      totalPhotos: jInt(
        jFirst(json, ['total_photo', 'total_photos', 'page_count']),
      ),
      category: categoryJson is Map<String, dynamic>
          ? jString(categoryJson['title'])
          : jString(categoryJson),
      updatedAt: jInt(
        jFirst(json, ['update_at', 'updated_at', 'addtime']),
        fallbackUpdatedAt ?? 0,
      ),
    );
  }

  factory AlbumSummary.fromRow(Map<String, Object?> row) {
    return AlbumSummary(
      id: jString(row['album_id']),
      title: jString(row['title']),
      author: jStringOrNull(row['metadata_author']) ?? jString(row['author']),
      description: _description(row),
      tags: _tags(row),
      coverUrl: jString(row['cover_url']),
      totalPhotos: jInt(row['total_photos']),
      category: jString(row['category']),
      updatedAt: jInt(row['updated_at']),
    );
  }

  Map<String, Object?> toFavoriteRow() {
    return {
      'album_id': id,
      'title': title,
      'author': author,
      'cover_url': coverUrl,
      'total_photos': totalPhotos,
      'category': category,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    };
  }

  AlbumSummary copyWith({
    String? coverUrl,
    String? author,
    String? description,
    List<String>? tags,
  }) {
    return AlbumSummary(
      id: id,
      title: title,
      author: author ?? this.author,
      description: description ?? this.description,
      tags: tags ?? this.tags,
      coverUrl: coverUrl ?? this.coverUrl,
      totalPhotos: totalPhotos,
      category: category,
      updatedAt: updatedAt,
    );
  }

  AlbumSummary mergeMetadata(AlbumSummary other) {
    if (id != other.id) return this;
    final extra = other.description;
    if (description.contains(extra) &&
        (other.author.isEmpty || author == other.author) &&
        other.tags.every(tags.contains)) {
      return this;
    }
    return copyWith(
      author: {
        ...author.split(' / '),
        ...other.author.split(' / '),
      }.where((name) => name.isNotEmpty).join(' / '),
      description: extra.isEmpty || description.contains(extra)
          ? description
          : description.isEmpty || extra.contains(description)
          ? extra
          : '$description\n$extra',
      tags: {...tags, ...other.tags}.toList(growable: false),
    );
  }

  /// Keep the first position and cover, including when another page carries
  /// tags or an introduction absent from the first occurrence.
  static void appendUnique(
    List<AlbumSummary> items,
    Iterable<AlbumSummary> more,
  ) {
    final positions = {for (final (i, album) in items.indexed) album.id: i};
    for (final album in more) {
      final index = positions[album.id];
      if (index == null) {
        positions[album.id] = items.length;
        items.add(album);
      } else {
        items[index] = items[index].mergeMetadata(album);
      }
    }
  }
}

class AlbumChapter {
  const AlbumChapter({
    required this.id,
    required this.name,
    required this.sort,
  });

  final String id;
  final String name;
  final int sort;

  factory AlbumChapter.fromJson(Map<String, dynamic> json) {
    return AlbumChapter(
      id: jString(jFirst(json, ['id', 'chapter_id', 'photo_id'])),
      name: jString(jFirst(json, ['name', 'title'])),
      sort: jInt(json['sort']),
    );
  }
}

class AlbumDetail {
  const AlbumDetail({
    required this.id,
    required this.title,
    required this.description,
    required this.authors,
    required this.tags,
    required this.totalPhotos,
    required this.views,
    required this.likes,
    required this.commentCount,
    required this.coverUrl,
    required this.chapters,
    required this.related,
    required this.updatedAt,
    this.seriesId = '',
  });

  final String id;
  final String title;
  final String description;
  final List<String> authors;
  final List<String> tags;
  final int totalPhotos;
  final int views;
  final int likes;
  final int commentCount;
  final String coverUrl;
  final List<AlbumChapter> chapters;
  final List<AlbumSummary> related;
  final int updatedAt;
  final String seriesId;

  String get authorLabel => authors.join(' / ');

  AlbumSummary get summary => AlbumSummary(
    id: id,
    title: title,
    author: authorLabel,
    description: description,
    tags: tags,
    coverUrl: coverUrl,
    totalPhotos: totalPhotos,
    updatedAt: updatedAt,
  );

  factory AlbumDetail.fromJson(Map<String, dynamic> json, {String? imageHost}) {
    final id = jString(jFirst(json, ['id', 'album_id', 'aid']));
    final chapters = (json['series'] is List)
        ? (json['series'] as List)
              .whereType<Map>()
              .map(
                (item) =>
                    AlbumChapter.fromJson(Map<String, dynamic>.from(item)),
              )
              .where((chapter) => chapter.id.isNotEmpty)
              .toList()
        : <AlbumChapter>[];
    chapters.sort((a, b) => a.sort.compareTo(b.sort));
    final related = (json['related_list'] is List)
        ? (json['related_list'] as List)
              .whereType<Map>()
              .map(
                (item) => AlbumSummary.fromJson(
                  Map<String, dynamic>.from(item),
                  imageHost: imageHost,
                ),
              )
              .where((album) => album.id.isNotEmpty)
              .toList()
        : <AlbumSummary>[];
    return AlbumDetail(
      id: id,
      title: jString(jFirst(json, ['name', 'title'])),
      description: _description(json),
      authors: _authors(json),
      tags: _tags(json),
      totalPhotos: jInt(jFirst(json, ['total_photos', 'images', 'page_count'])),
      views: jInt(jFirst(json, ['total_views', 'views'])),
      likes: jInt(jFirst(json, ['likes', 'like_count'])),
      commentCount: jInt(jFirst(json, ['comment_total', 'comment_count'])),
      coverUrl: resolveCoverUrl(
        imageHost,
        id,
        jStringOrNull(jFirst(json, ['image', 'cover'])),
      ),
      chapters: chapters,
      related: related,
      updatedAt: jInt(jFirst(json, ['update_at', 'addtime'])),
      seriesId: jString(json['series_id']),
    );
  }
}
