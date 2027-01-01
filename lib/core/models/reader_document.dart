import '../../core/utils/image_scramble.dart';

class ReaderRequest {
  const ReaderRequest({
    required this.albumId,
    required this.chapterId,
    this.albumTitle = '',
    this.chapterName = '',
    this.coverUrl = '',
  });

  final String albumId;
  final String chapterId;
  final String albumTitle;
  final String chapterName;
  final String coverUrl;

  @override
  bool operator ==(Object other) {
    return other is ReaderRequest &&
        other.albumId == albumId &&
        other.chapterId == chapterId;
  }

  @override
  int get hashCode => Object.hash(albumId, chapterId);
}

class ReaderDocument {
  const ReaderDocument({
    required this.request,
    required this.pages,
    required this.scrambleId,
    required this.initialPage,
    required this.offline,
    required this.albumTitle,
    required this.chapterName,
    required this.coverUrl,
  });

  final ReaderRequest request;
  final List<ReaderPageSource> pages;
  final int scrambleId;
  final int initialPage;
  final bool offline;
  final String albumTitle;
  final String chapterName;
  final String coverUrl;

  String get albumId => request.albumId;
  String get chapterId => request.chapterId;

  int segmentCountFor(ReaderPageSource page) {
    final file = page.localPath ?? page.url ?? '';
    return imageSegmentCount(
      albumId: int.tryParse(request.chapterId) ?? 0,
      scrambleId: scrambleId,
      filename: imageFilename(file),
    );
  }
}

class ReaderPageSource {
  const ReaderPageSource({required this.index, this.url, this.localPath});

  final int index;
  final String? url;
  final String? localPath;

  bool get isLocal => localPath != null && localPath!.isNotEmpty;
}

class ReaderArgs {
  const ReaderArgs({
    required this.albumId,
    required this.chapterId,
    this.albumTitle = '',
    this.chapterName = '',
    this.coverUrl = '',
  });

  final String albumId;
  final String chapterId;
  final String albumTitle;
  final String chapterName;
  final String coverUrl;
}
