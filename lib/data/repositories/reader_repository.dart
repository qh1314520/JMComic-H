import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/models/download_task.dart';
import '../../core/models/reader_document.dart';
import '../local/app_database.dart';
import 'album_repository.dart';

class ReaderRepository {
  ReaderRepository({
    required AlbumRepository albums,
    required AppDatabase database,
    required this.owner,
  }) : _albums = albums,
       _database = database;

  final AlbumRepository _albums;
  final AppDatabase _database;
  // 打开阅读器时固定归属，退出时的异步写入不能跟随之后的换号。
  final Future<int> owner;

  Future<ReaderDocument> load(ReaderRequest request) async {
    final uid = await owner;
    final history = await _database.historyFor(uid, request.albumId);
    final int resumePage =
        history != null &&
            history.chapterId == request.chapterId &&
            history.page > 0
        ? history.page - 1
        : 0;

    final downloaded = await _database.downloadFor(
      uid,
      request.albumId,
      request.chapterId,
    );
    if (downloaded != null && downloaded.status == DownloadStatus.complete) {
      final document = await _loadOffline(downloaded, request, resumePage);
      if (document != null) return document;
    }

    final template = await _albums.template(request.chapterId);
    final pages = await _albums.pagesFor(template);
    if (pages.isEmpty) {
      throw const JmFormatException('本章节没有可阅读的图片');
    }
    final effectiveAlbumId = request.albumId;
    final effectiveRequest = ReaderRequest(
      albumId: effectiveAlbumId,
      chapterId: template.chapterId,
      albumTitle: request.albumTitle,
      chapterName: request.chapterName,
      coverUrl: request.coverUrl,
    );
    return ReaderDocument(
      request: effectiveRequest,
      pages: pages,
      scrambleId: template.scrambleId,
      initialPage: resumePage.clamp(0, pages.length - 1).toInt(),
      offline: false,
      albumTitle: request.albumTitle,
      chapterName: request.chapterName,
      coverUrl: request.coverUrl,
    );
  }

  Future<ReaderDocument?> _loadOffline(
    DownloadTask task,
    ReaderRequest request,
    int resumePage,
  ) async {
    if (task.manifestPath.isEmpty) return null;
    final manifestFile = File(task.manifestPath);
    if (!await manifestFile.exists()) return null;
    try {
      final json = jsonDecode(await manifestFile.readAsString());
      if (json is! Map<String, dynamic>) return null;
      final manifest = DownloadManifest.fromJson(json);
      if (manifest.albumId != request.albumId ||
          manifest.chapterId != request.chapterId) {
        return null;
      }
      final pages = <ReaderPageSource>[];
      for (var index = 0; index < manifest.files.length; index++) {
        final file = File(p.join(task.dir, manifest.files[index]));
        if (!await file.exists()) return null;
        pages.add(ReaderPageSource(index: index, localPath: file.path));
      }
      if (pages.isEmpty) return null;
      final effectiveRequest = ReaderRequest(
        albumId: task.albumId,
        chapterId: task.chapterId,
        albumTitle: manifest.albumTitle,
        chapterName: manifest.chapterName,
        coverUrl: manifest.coverUrl,
      );
      return ReaderDocument(
        request: effectiveRequest,
        pages: pages,
        scrambleId: manifest.scrambleId,
        initialPage: resumePage.clamp(0, pages.length - 1).toInt(),
        offline: true,
        albumTitle: manifest.albumTitle.isNotEmpty
            ? manifest.albumTitle
            : request.albumTitle,
        chapterName: manifest.chapterName.isNotEmpty
            ? manifest.chapterName
            : request.chapterName,
        coverUrl: manifest.coverUrl.isNotEmpty
            ? manifest.coverUrl
            : request.coverUrl,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveProgress({
    required ReaderDocument document,
    required int pageIndex,
  }) async {
    if (document.pages.isEmpty) return;
    final albumId = document.request.albumId;
    final album = AlbumSummary(
      id: albumId,
      title: document.albumTitle.isNotEmpty
          ? document.albumTitle
          : document.chapterName,
      author: '',
      coverUrl: document.coverUrl,
      totalPhotos: document.pages.length,
    );
    await _database.upsertHistory(
      uid: await owner,
      album: album,
      chapterId: document.chapterId,
      chapterName: document.chapterName,
      page: pageIndex.clamp(0, document.pages.length - 1).toInt() + 1,
      totalPages: document.pages.length,
    );
  }
}
