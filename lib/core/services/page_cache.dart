import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:synchronized/synchronized.dart';

import '../errors/jm_exception.dart';
import '../models/reader_document.dart';
import '../utils/image_urls.dart';
import 'cdn_image_loader.dart';

/// 页面原图磁盘缓存。缓存键只取路径与查询串，因此同一张图换 CDN 主机也能命中。
class PageCache {
  PageCache({
    required Dio dio,
    required this.cacheDirectory,
    this.uid = 0,
    String? Function()? recentHost,
  }) : _loader = CdnImageLoader(dio, recentHost: recentHost);

  final CdnImageLoader _loader;
  final Directory cacheDirectory;
  final int uid;
  final Map<String, Future<Uint8List>> _inflight = {};
  int _generation = 0;
  final _writes = Lock();
  Future<void>? _opening;
  String? _openingKey;

  /// 首张图先建立连接，其他页只在确实需要联网时让行。
  /// 不阻塞离线文件和已缓存页面，也不要求必须从第 1 页开始读。
  void prioritize(ReaderPageSource page) {
    final url = page.url;
    if (page.isLocal || url == null || url.isEmpty) return;
    _openingKey = _cacheKey(url);
    final ready = load(
      page,
      reading: true,
    ).then<void>((_) {}, onError: (Object _) {});
    final opening = ready.timeout(
      const Duration(milliseconds: 650),
      onTimeout: () {},
    );
    _opening = opening;
    unawaited(
      opening.whenComplete(() {
        if (identical(_opening, opening)) {
          _opening = null;
          _openingKey = null;
        }
      }),
    );
  }

  Directory get _pagesDirectory =>
      Directory(p.join(cacheDirectory.path, 'pages'));

  Future<Uint8List> load(
    ReaderPageSource page, {
    String? urlOverride,
    bool reading = false,
  }) async {
    if (page.isLocal) {
      return File(page.localPath!).readAsBytes();
    }
    final original = urlOverride ?? page.url;
    if (original == null || original.isEmpty) {
      throw const JmOfflineException('页面地址为空');
    }
    final key = _cacheKey(original);
    final existing = _inflight[key];
    if (existing != null) return existing;
    final file = File(p.join(_pagesDirectory.path, '$key.img'));
    final future = _readOrDownload(original, file, reading: reading);
    _inflight[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inflight[key], future)) _inflight.remove(key);
    }
  }

  Future<Uint8List> _readOrDownload(
    String original,
    File cacheFile, {
    required bool reading,
  }) async {
    final generation = _generation;
    try {
      final bytes = await cacheFile.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    } on FileSystemException {
      // 首次加载、系统回收或用户清理缓存。
    }
    final opening = _opening;
    if (reading && opening != null && _openingKey != _cacheKey(original)) {
      await opening;
    }
    final bytes = await _loader.fetchBytes(
      pageUrlCandidates(original),
      interactive: reading,
    );
    await _writes.synchronized(() async {
      if (_generation != generation) return;
      try {
        await _ensureDirectory();
        final temp = File('${cacheFile.path}.part');
        await temp.writeAsBytes(bytes);
        await temp.rename(cacheFile.path);
      } on FileSystemException {
        // 临时缓存写入失败不影响在线阅读。
      }
    });
    return bytes;
  }

  Future<void> _ensureDirectory() async {
    if (!await _pagesDirectory.exists()) {
      await _pagesDirectory.create(recursive: true);
    }
  }

  final _repairs = <String, Future<Uint8List>>{};

  Future<Uint8List> repair(
    ReaderPageSource page,
    Uint8List bad, {
    String? urlOverride,
  }) {
    final url = urlOverride ?? page.url;
    if (page.isLocal || url == null) throw const JmOfflineException('离线页需重新下载');
    final key = _cacheKey(url);
    return _repairs.putIfAbsent(key, () async {
      try {
        await _writes.synchronized(() async {
          final file = File(p.join(_pagesDirectory.path, '$key.img'));
          try {
            final current = await file.readAsBytes();
            if (current.length == bad.length &&
                md5.convert(current) == md5.convert(bad)) {
              await file.delete();
            }
          } on FileSystemException {
            /* Cache already evicted. */
          }
        });
        final hosts = pageUrlCandidates(url);
        return await load(
          page,
          urlOverride: hosts.length > 1 ? hosts[1] : url,
          reading: true,
        );
      } finally {
        _repairs.remove(key);
      }
    });
  }

  Future<int> sizeBytes() => directorySize(_pagesDirectory);

  static Future<int> directorySize(Directory directory) async {
    var total = 0;
    try {
      await for (final entity in directory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) {
          final size = (await entity.stat()).size;
          if (size > 0) total += size;
        }
      }
    } on FileSystemException {
      // 目录尚未创建或正在清理。
    }
    return total;
  }

  Future<void> clear() {
    _generation++;
    _opening = null;
    _openingKey = null;
    _inflight.clear();
    return _writes.synchronized(() async {
      if (await _pagesDirectory.exists()) {
        await _pagesDirectory.delete(recursive: true);
      }
    });
  }

  String _cacheKey(String url) {
    final uri = Uri.tryParse(url);
    final path = uri == null ? url : '${uri.path}?${uri.query}';
    return md5.convert('$uid:$path'.codeUnits).toString();
  }
}
