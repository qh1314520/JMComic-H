import '../../core/models/album.dart';
import '../../core/utils/json_utils.dart';

class HistoryEntry {
  const HistoryEntry({
    required this.album,
    required this.chapterId,
    required this.chapterName,
    required this.page,
    required this.totalPages,
    required this.updatedAt,
  });

  final AlbumSummary album;
  final String chapterId;
  final String chapterName;
  final int page;
  final int totalPages;
  final int updatedAt;

  bool get canResume => chapterId.isNotEmpty && page > 0;

  double get progress =>
      totalPages <= 0 ? 0 : (page / totalPages).clamp(0.0, 1.0);

  factory HistoryEntry.fromRow(Map<String, Object?> row) {
    return HistoryEntry(
      album: AlbumSummary.fromRow(row),
      chapterId: jString(row['chapter_id']),
      chapterName: jString(row['chapter_name']),
      page: jInt(row['page']),
      totalPages: jInt(row['total_pages']),
      updatedAt: jInt(row['updated_at']),
    );
  }
}
