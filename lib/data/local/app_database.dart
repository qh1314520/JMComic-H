import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../core/models/album.dart';
import '../../core/models/download_task.dart';
import 'app_paths.dart';
import 'history_entry.dart';

/// 本地书架：收藏、历史、下载记录。
/// 所有 SQL 都集中在这里，仓库层只做业务编排。
class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;

  static Future<AppDatabase> open(AppPaths paths) async {
    await paths.ensure();
    final db = await openDatabase(
      paths.databasePath,
      version: 6,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createCloudCache(db);
        if (oldVersion < 3) await _createFavoriteEdits(db);
        if (oldVersion < 4) await _createMetadata(db);
        if (oldVersion < 5) {
          // 旧记录没有账号信息，不能直接分配给升级时恰好登录的账号。
          await db.execute('ALTER TABLE history RENAME TO history_v4');
          await _createHistory(db);
          await db.execute('''
            INSERT INTO history
            SELECT -1, album_id, title, author, cover_url, total_photos,
                   category, chapter_id, chapter_name, page, total_pages, updated_at
            FROM history_v4
          ''');
          await db.execute('DROP TABLE history_v4');
        }
        if (oldVersion < 6) {
          // 无法从旧目录推断下载者。保留文件与记录，不分配给升级时的账号。
          await db.execute('ALTER TABLE downloads RENAME TO downloads_v5');
          await db.execute('DROP INDEX IF EXISTS idx_downloads_status');
          await _createDownloads(db);
          await db.execute('''
            INSERT INTO downloads
            SELECT id, -1, album_id, chapter_id, album_title, chapter_name,
                   cover_url, total_pages, done_pages, status, dir,
                   manifest_path, error, created_at, updated_at
            FROM downloads_v5
          ''');
          await db.execute('DROP TABLE downloads_v5');
        }
      },
      onCreate: (db, version) async {
        await _createCloudCache(db);
        await _createFavoriteEdits(db);
        await _createMetadata(db);
        await db.execute('''
          CREATE TABLE favorites (
            album_id TEXT PRIMARY KEY,
            title TEXT NOT NULL DEFAULT '',
            author TEXT NOT NULL DEFAULT '',
            cover_url TEXT NOT NULL DEFAULT '',
            total_photos INTEGER NOT NULL DEFAULT 0,
            category TEXT NOT NULL DEFAULT '',
            updated_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await _createHistory(db);
        await _createDownloads(db);
      },
    );
    return AppDatabase._(db);
  }

  static Future<void> _createDownloads(Database db) async {
    await db.execute('''
          CREATE TABLE downloads (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            uid INTEGER NOT NULL,
            album_id TEXT NOT NULL,
            chapter_id TEXT NOT NULL,
            album_title TEXT NOT NULL DEFAULT '',
            chapter_name TEXT NOT NULL DEFAULT '',
            cover_url TEXT NOT NULL DEFAULT '',
            total_pages INTEGER NOT NULL DEFAULT 0,
            done_pages INTEGER NOT NULL DEFAULT 0,
            status TEXT NOT NULL DEFAULT 'paused',
            dir TEXT NOT NULL DEFAULT '',
            manifest_path TEXT NOT NULL DEFAULT '',
            error TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL DEFAULT 0,
            UNIQUE(uid, album_id, chapter_id)
          )
        ''');
    await db.execute(
      'CREATE INDEX idx_downloads_status ON downloads(uid, status)',
    );
  }

  Future<void> close() => _db.close();

  // Shared by favorites, history and downloads. A progress-only write must
  // never replace the author, description or tags learned from album details.
  static Future<void> _createMetadata(Database db) => db.execute('''
    CREATE TABLE album_metadata (
      album_id TEXT PRIMARY KEY, author TEXT NOT NULL DEFAULT '',
      description TEXT NOT NULL DEFAULT '', tags TEXT NOT NULL DEFAULT '[]',
      detailed INTEGER NOT NULL DEFAULT 0
    )
  ''');

  static void _saveMetadata(
    Batch batch,
    AlbumSummary album, {
    bool detailed = false,
  }) {
    final values = {
      if (album.author.isNotEmpty) 'author': album.author,
      if (album.description.isNotEmpty) 'description': album.description,
      if (album.tags.isNotEmpty) 'tags': jsonEncode(album.tags),
      if (detailed) 'detailed': DateTime.now().millisecondsSinceEpoch,
    };
    if (values.isEmpty) return;
    batch.insert('album_metadata', {
      'album_id': album.id,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    batch.update(
      'album_metadata',
      values,
      where: 'album_id = ?',
      whereArgs: [album.id],
    );
  }

  Future<void> rememberDetail(AlbumSummary album) async {
    final batch = _db.batch();
    _saveMetadata(batch, album, detailed: true);
    await batch.commit(noResult: true);
  }

  Future<({AlbumSummary album, bool detailed})?> metadataFor(String id) async {
    final rows = await _db.query(
      'album_metadata',
      where: 'album_id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return null;
    final recorded = rows.first['detailed'] as int;
    final age = DateTime.now().millisecondsSinceEpoch - recorded;
    return (
      album: AlbumSummary.fromRow(rows.first),
      detailed: age >= 0 && age < const Duration(days: 7).inMilliseconds,
    );
  }

  static const _withMetadata = '''
    SELECT a.*, m.description, m.tags, m.author AS metadata_author
    FROM ''';
  static const _joinMetadata =
      ' a LEFT JOIN album_metadata m ON m.album_id = a.album_id ';

  static Future<void> _createCloudCache(Database db) async {
    await db.execute('''
      CREATE TABLE cloud_favorites (
        uid INTEGER NOT NULL, album_id TEXT NOT NULL,
        title TEXT NOT NULL, author TEXT NOT NULL, cover_url TEXT NOT NULL,
        total_photos INTEGER NOT NULL, category TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY(uid, album_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE favorite_sync (
        uid INTEGER PRIMARY KEY, synced_at INTEGER NOT NULL,
        item_count INTEGER NOT NULL
      )
    ''');
  }

  /// null 表示还未完整同步过，空列表则是已确认的空书架。
  Future<List<AlbumSummary>?> cachedCloudFavorites(int uid) => _db.transaction((
    txn,
  ) async {
    final meta = await txn.query(
      'favorite_sync',
      where: 'uid = ?',
      whereArgs: [uid],
    );
    if (meta.isEmpty) return null;
    final rows = await txn.rawQuery(
      '${_withMetadata}cloud_favorites${_joinMetadata}WHERE a.uid = ? ORDER BY a.rowid DESC',
      [uid],
    );
    return rows.map(AlbumSummary.fromRow).toList(growable: false);
  });

  static Future<void> _createFavoriteEdits(Database db) => db.execute('''
    CREATE TABLE favorite_edits (
      uid INTEGER NOT NULL, album_id TEXT NOT NULL, expires_at INTEGER NOT NULL,
      PRIMARY KEY(uid, album_id)
    )
  ''');

  // 与快照同一事务写入，左连接没有匹配行即表示刚取消收藏。
  Future<Map<String, AlbumSummary?>> recentCloudEdits(int uid) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = await _db.rawQuery(
      '''
      SELECT e.album_id AS edited_id, f.*, m.description, m.tags,
        m.author AS metadata_author FROM favorite_edits e
      LEFT JOIN cloud_favorites f ON f.uid=e.uid AND f.album_id=e.album_id
      LEFT JOIN album_metadata m ON m.album_id=f.album_id
      WHERE e.uid=? AND e.expires_at > ? AND e.expires_at <= ?
      ORDER BY f.rowid DESC
    ''',
      [uid, now, now + _editWindow.inMilliseconds],
    );
    return {
      for (final row in rows)
        row['edited_id'] as String: row['album_id'] == null
            ? null
            : AlbumSummary.fromRow(row),
    };
  }

  static const _editWindow = Duration(seconds: 90);

  Future<bool> applyCloudSnapshot(
    int uid,
    List<AlbumSummary> albums, {
    Set<String> confirmed = const {},
  }) => _db.transaction((txn) async {
    final previous = await txn.rawQuery(
      'SELECT a.album_id, m.description, m.tags, m.author FROM cloud_favorites${_joinMetadata}WHERE a.uid = ?',
      [uid],
    );
    final byId = {for (final row in previous) row['album_id'] as String: row};
    final existing = byId.keys.toSet();
    final incoming = {for (final album in albums) album.id: album};
    final removed = existing.difference(incoming.keys.toSet());
    final added = incoming.values
        .where((a) => !existing.contains(a.id))
        .toList();
    final batch = txn.batch();
    var metadataChanged = false;
    for (final album in albums) {
      final prior = byId[album.id];
      if ((album.author.isNotEmpty && album.author != prior?['author']) ||
          (album.description.isNotEmpty &&
              album.description != prior?['description']) ||
          (album.tags.isNotEmpty && jsonEncode(album.tags) != prior?['tags'])) {
        _saveMetadata(batch, album);
        metadataChanged = true;
      }
    }
    for (final id in removed) {
      batch.delete(
        'cloud_favorites',
        where: 'uid = ? AND album_id = ?',
        whereArgs: [uid, id],
      );
    }
    // 按收藏时间倒序展示，新条目倒序插入，旧行不重写。
    for (final album in added.reversed) {
      batch.insert('cloud_favorites', {
        ...album.toFavoriteRow(),
        'uid': uid,
        'updated_at': album.updatedAt,
      });
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    batch.delete('favorite_edits', where: 'expires_at <= ?', whereArgs: [now]);
    for (final id in confirmed) {
      batch.insert('favorite_edits', {
        'uid': uid,
        'album_id': id,
        'expires_at': now + _editWindow.inMilliseconds,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    batch.insert('favorite_sync', {
      'uid': uid,
      'synced_at': now,
      'item_count': incoming.length,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await batch.commit(noResult: true);
    return metadataChanged || added.isNotEmpty || removed.isNotEmpty;
  });

  // ---------------- 收藏 ----------------

  Future<void> upsertFavorite(AlbumSummary album) async {
    final row = album.toFavoriteRow();
    final batch = _db.batch();
    _saveMetadata(batch, album);
    batch.insert(
      'favorites',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await batch.commit(noResult: true);
  }

  Future<void> removeFavorite(String albumId) async {
    await _db.delete('favorites', where: 'album_id = ?', whereArgs: [albumId]);
  }

  Future<bool> isFavorite(String albumId) async {
    final rows = await _db.query(
      'favorites',
      columns: ['album_id'],
      where: 'album_id = ?',
      whereArgs: [albumId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<List<AlbumSummary>> favorites() async {
    final rows = await _db.rawQuery(
      '${_withMetadata}favorites${_joinMetadata}ORDER BY a.updated_at DESC',
    );
    return rows.map(AlbumSummary.fromRow).toList(growable: false);
  }

  // ---------------- 历史 ----------------

  // 正数为 JM 账号，0 为访客，-1 仅用于尚未认领的旧记录。
  static Future<void> _createHistory(Database db) async {
    await db.execute('''
      CREATE TABLE history (
        uid INTEGER NOT NULL, album_id TEXT NOT NULL,
        title TEXT NOT NULL DEFAULT '', author TEXT NOT NULL DEFAULT '',
        cover_url TEXT NOT NULL DEFAULT '', total_photos INTEGER NOT NULL DEFAULT 0,
        category TEXT NOT NULL DEFAULT '', chapter_id TEXT NOT NULL DEFAULT '',
        chapter_name TEXT NOT NULL DEFAULT '', page INTEGER NOT NULL DEFAULT 0,
        total_pages INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (uid, album_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX history_recent ON history(uid, updated_at DESC)',
    );
  }

  Future<int> legacyHistoryCount() async => Sqflite.firstIntValue(
    await _db.rawQuery('SELECT COUNT(*) FROM history WHERE uid = -1'),
  )!;

  Future<int> importLegacyHistory(int uid) async {
    if (uid <= 0) throw ArgumentError.value(uid, 'uid');
    return _db.transaction((txn) async {
      // 升级后已续读的作品优先保留新进度，旧记录只导入一次。
      final added = await txn.rawUpdate(
        'UPDATE OR IGNORE history SET uid = ? WHERE uid = -1',
        [uid],
      );
      await txn.delete('history', where: 'uid = -1');
      return added;
    });
  }

  Future<void> upsertHistory({
    required int uid,
    required AlbumSummary album,
    required String chapterId,
    required String chapterName,
    required int page,
    required int totalPages,
  }) async {
    final batch = _db.batch();
    _saveMetadata(batch, album);
    batch.insert('history', {
      'uid': uid,
      'album_id': album.id,
      'title': album.title,
      'author': album.author,
      'cover_url': album.coverUrl,
      'total_photos': album.totalPhotos,
      'category': album.category,
      'chapter_id': chapterId,
      'chapter_name': chapterName,
      'page': page,
      'total_pages': totalPages,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await batch.commit(noResult: true);
  }

  Future<List<HistoryEntry>> history(int uid) async {
    final rows = await _db.rawQuery(
      '${_withMetadata}history${_joinMetadata}WHERE a.uid = ? ORDER BY a.updated_at DESC',
      [uid],
    );
    return rows.map(HistoryEntry.fromRow).toList(growable: false);
  }

  Future<HistoryEntry?> historyFor(int uid, String albumId) async {
    final rows = await _db.rawQuery(
      '${_withMetadata}history${_joinMetadata}WHERE a.uid = ? AND a.album_id = ? LIMIT 1',
      [uid, albumId],
    );
    if (rows.isEmpty) return null;
    return HistoryEntry.fromRow(rows.first);
  }

  Future<void> removeHistory(int uid, String albumId) async {
    await _db.delete(
      'history',
      where: 'uid = ? AND album_id = ?',
      whereArgs: [uid, albumId],
    );
  }

  Future<void> clearHistory(int uid) async {
    await _db.delete('history', where: 'uid = ?', whereArgs: [uid]);
  }

  // ---------------- 下载 ----------------

  Future<DownloadTask> createDownload(DownloadTask task) async {
    final row = task.toRow()..remove('id');
    final id = await _db.insert('downloads', row);
    return task.copyWith(
      id: id,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<DownloadTask?> downloadFor(
    int uid,
    String albumId,
    String chapterId,
  ) async {
    final rows = await _db.query(
      'downloads',
      where: 'uid = ? AND album_id = ? AND chapter_id = ?',
      whereArgs: [uid, albumId, chapterId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DownloadTask.fromRow(rows.first);
  }

  Future<List<DownloadTask>> downloads(int uid) async {
    final rows = await _db.query(
      'downloads',
      where: 'uid = ?',
      whereArgs: [uid],
      orderBy: 'created_at DESC',
    );
    return rows.map(DownloadTask.fromRow).toList(growable: false);
  }

  Future<void> updateDownload(DownloadTask task) async {
    await _db.update(
      'downloads',
      task.toRow()..remove('id'),
      where: 'uid = ? AND id = ?',
      whereArgs: [task.uid, task.id],
    );
  }

  Future<void> deleteDownload(int uid, int id) async {
    await _db.delete(
      'downloads',
      where: 'uid = ? AND id = ?',
      whereArgs: [uid, id],
    );
  }

  Future<void> requeueInterruptedDownloads(int uid) async {
    await _db.update(
      'downloads',
      {'status': DownloadStatus.queued.name},
      where: 'uid = ? AND status = ?',
      whereArgs: [uid, DownloadStatus.downloading.name],
    );
  }
}
