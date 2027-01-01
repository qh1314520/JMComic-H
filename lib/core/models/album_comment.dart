import '../errors/jm_exception.dart';
import '../utils/json_utils.dart';

class AlbumCommentPage {
  const AlbumCommentPage(this.comments, this.total);

  factory AlbumCommentPage.fromJson(Object? data) {
    if (data is! Map<String, dynamic> || data['list'] is! List) {
      throw const JmFormatException('评论数据格式异常');
    }
    return AlbumCommentPage(
      (data['list'] as List).map(AlbumComment.fromJson).toList(growable: false),
      jIntOrNull(data['total']),
    );
  }

  final List<AlbumComment> comments;
  final int? total;
}

class AlbumComment {
  const AlbumComment({
    required this.id,
    required this.author,
    required this.body,
    required this.date,
    required this.replies,
  });

  factory AlbumComment.fromJson(Object? data) {
    if (data is! Map<String, dynamic> || data['content'] is! String) {
      throw const JmFormatException('评论条目格式异常');
    }
    final replies = data['replys'];
    return AlbumComment(
      id: jString(data['CID']),
      author:
          jStringOrNull(data['nickname']) ??
          jStringOrNull(data['username']) ??
          '匿名用户',
      body: _plainText(data['content'] as String),
      date: jString(data['addtime']),
      replies: replies is List
          ? replies.map(AlbumComment.fromJson).toList(growable: false)
          : const [],
    );
  }

  final String id;
  final String author;
  final String body;
  final String date;
  final List<AlbumComment> replies;

  static String _plainText(String html) => html
      .replaceAll(
        RegExp(r'<br\b[^>]*>|</(?:p|div)>', caseSensitive: false),
        '\n',
      )
      .replaceAll(RegExp(r'<img\b[^>]*>', caseSensitive: false), '[图片]')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAllMapped(
        RegExp(r'&(amp|lt|gt|quot|apos|nbsp|#\d+|#x[\da-fA-F]+);'),
        (match) {
          final entity = match[1]!;
          return switch (entity) {
            'amp' => '&',
            'lt' => '<',
            'gt' => '>',
            'quot' => '"',
            'apos' => "'",
            'nbsp' => ' ',
            _ => _numericEntity(entity) ?? match[0]!,
          };
        },
      )
      .trim();

  static String? _numericEntity(String entity) {
    final hex = entity.startsWith('#x');
    final scalar = int.tryParse(
      entity.substring(hex ? 2 : 1),
      radix: hex ? 16 : 10,
    );
    return scalar != null &&
            scalar > 0 &&
            scalar <= 0x10ffff &&
            (scalar < 0xd800 || scalar > 0xdfff)
        ? String.fromCharCode(scalar)
        : null;
  }
}
