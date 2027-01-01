import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:synchronized/synchronized.dart';

import '../constants/jm_constants.dart';
import '../utils/image_urls.dart';
import 'cdn_image_loader.dart';

enum CoverPriority { hidden, nearby, visible }

class _CoverJob {
  _CoverJob(this.id, this.tracked);
  final String id;
  final bool tracked;
  final ready = Completer<bool>();
  final cancel = CancelToken();
  late final Future<Uint8List> result;
}

/// 同一作品的不同显示尺寸共用原图。只限制网络请求，磁盘命中无需排队。
class CoverCache {
  CoverCache(Dio dio, this._disk)
    : _loader = CdnImageLoader(
        dio,
        rankCovers: true,
        fallbackDelay: const Duration(milliseconds: 650),
        firstByteLimit: const Duration(milliseconds: 1500),
        receiveLimit: const Duration(seconds: 4),
        validate: _validImage,
      );

  final BaseCacheManager _disk;
  final CdnImageLoader _loader;
  String? get lastSuccessfulHost => _loader.lastSuccessfulHost;
  final _requests = <String, _CoverJob>{};
  final _views = <String, Set<CoverPriority Function()>>{};
  final _waiting = <_CoverJob>[];
  final _writes = Lock();
  int _active = 0;
  int _generation = 0;

  /// 相同作品在多个页面、多个尺寸出现时，只要还有卡片就保留共享任务。
  void Function() observe(String id, CoverPriority Function() priority) {
    (_views[id] ??= {}).add(priority);
    scheduleMicrotask(_pump);
    return () {
      final views = _views[id];
      if (views == null || !views.remove(priority) || views.isNotEmpty) return;
      _views.remove(id);
      // 同一帧内列表换位、路由交接时，允许下一个卡片接管请求。
      scheduleMicrotask(() {
        final job = _requests[id];
        if (_views.containsKey(id) || job == null || !job.tracked) return;
        _requests.remove(id);
        job.cancel.cancel();
        if (_waiting.remove(job)) job.ready.complete(false);
      });
    };
  }

  void _pump() {
    while (_active < 3 && _waiting.isNotEmpty) {
      _CoverJob? best;
      for (final job in _waiting) {
        final views = _views[job.id];
        if (!job.tracked ||
            views?.any((p) => p() == CoverPriority.visible) == true) {
          best = job;
          break;
        }
        if (views?.any((p) => p() == CoverPriority.nearby) == true) {
          best ??= job;
        }
      }
      if (best == null) return;
      _waiting.remove(best);
      _active++;
      best.ready.complete(true);
    }
  }

  static Future<bool> _validImage(Uint8List data) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(data);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      descriptor.dispose();
      return true;
    } catch (_) {
      return false;
    } finally {
      buffer.dispose();
    }
  }

  Future<Uint8List> load(String id, String? url) {
    return _request(
      id,
      'cover_${id}_cover_0',
      coverCandidates(id, preferredUrl: url),
    );
  }

  Future<Uint8List> loadAvatar(int uid, String url, {required bool relative}) {
    final key = 'avatar:$uid:$url';
    final uri = Uri.parse(url);
    // Only mirror JM user images. Other hosts may use private signed URLs.
    final sources =
        uri.path.startsWith('/media/users/') &&
            (relative || JmConstants.imageHosts.contains(uri.origin))
        ? pageUrlCandidates(url)
        : [url];
    return _request(key, key, sources);
  }

  Future<Uint8List> _request(String id, String key, List<String> urls) async {
    final existing = _requests[id];
    if (existing != null) return existing.result;
    final job = _CoverJob(id, _views.containsKey(id));
    job.result = _load(job, key, urls, _generation);
    _requests[id] = job;
    try {
      return await job.result;
    } finally {
      if (identical(_requests[id], job)) _requests.remove(id);
    }
  }

  Future<Uint8List> _load(
    _CoverJob job,
    String key,
    List<String> urls,
    int generation,
  ) async {
    Uint8List? stale;
    try {
      final hit = await _disk.getFileFromCache(key);
      if (hit != null) {
        final bytes = await hit.file.readAsBytes();
        if (await _validImage(bytes)) {
          if (hit.validTill.isAfter(DateTime.now())) return bytes;
          stale = bytes;
        }
      }
    } on FileSystemException {
      // 系统可能刚好回收了临时文件。
    }

    // 每行三张，备用线路启动后也不超过六条并发连接。
    if (job.cancel.isCancelled) throw job.cancel.cancelError!;
    _waiting.add(job);
    _pump();
    if (!await job.ready.future) throw job.cancel.cancelError!;
    final Uint8List data;
    try {
      data = await _loader.fetchBytes(
        urls,
        interactive: true,
        cancelToken: job.cancel,
      );
    } catch (_) {
      if (stale != null) return stale;
      rethrow;
    } finally {
      _active--;
      _pump();
    }
    await _writes.synchronized(() async {
      if (_generation != generation) return;
      try {
        await _disk.putFile(
          urls.first,
          data,
          key: key,
          maxAge: const Duration(days: 7),
        );
      } on FileSystemException {
        // 空间不足时仍显示已接收的封面。
      }
    });
    return data;
  }

  Future<void> clear() {
    _generation++;
    for (final job in _requests.values) {
      if (job.tracked) {
        job.cancel.cancel();
        if (_waiting.remove(job)) job.ready.complete(false);
      }
    }
    _requests.clear();
    return _writes.synchronized(_disk.emptyCache);
  }
}
