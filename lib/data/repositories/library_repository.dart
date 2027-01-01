import '../../core/models/album.dart';
import '../local/app_database.dart';
import '../local/history_entry.dart';

class LibraryRepository {
  LibraryRepository(this._database);

  final AppDatabase _database;

  Future<bool> isFavorite(String albumId) => _database.isFavorite(albumId);

  Future<void> addFavorite(AlbumSummary album) =>
      _database.upsertFavorite(album);

  Future<void> removeFavorite(String albumId) =>
      _database.removeFavorite(albumId);

  Future<List<AlbumSummary>> favorites() => _database.favorites();

  Future<List<AlbumSummary>?> cachedCloudFavorites(int uid) =>
      _database.cachedCloudFavorites(uid);

  Future<Map<String, AlbumSummary?>> recentCloudEdits(int uid) =>
      _database.recentCloudEdits(uid);

  Future<bool> applyCloudSnapshot(
    int uid,
    List<AlbumSummary> albums, {
    Set<String> confirmed = const {},
  }) => _database.applyCloudSnapshot(uid, albums, confirmed: confirmed);

  Future<List<HistoryEntry>> history(int uid) => _database.history(uid);

  Future<HistoryEntry?> historyFor(int uid, String albumId) =>
      _database.historyFor(uid, albumId);

  Future<void> removeHistory(int uid, String albumId) =>
      _database.removeHistory(uid, albumId);

  Future<void> clearHistory(int uid) => _database.clearHistory(uid);
}
