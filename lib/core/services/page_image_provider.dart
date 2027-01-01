import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../models/reader_document.dart';
import '../services/page_cache.dart';
import '../utils/image_scramble.dart';

/// 漫画页 ImageProvider：取原图 → 解码 → 按分段数还原 → 交给 Flutter 缓存。
///
/// 复原使用 CPU 行拷贝而不是 Canvas：条漫单页高度可能远超 GPU 纹理上限，
/// Canvas `toImage` 在部分设备上会失败；行拷贝只受内存限制。
class JmPageImageProvider extends ImageProvider<JmPageImageProvider> {
  JmPageImageProvider({
    required this.page,
    required this.albumId,
    required this.scrambleId,
    required this.cache,
    this.urlOverride,
  });

  final ReaderPageSource page;
  final int albumId;
  final int scrambleId;
  final PageCache cache;
  final String? urlOverride;

  @override
  Future<JmPageImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<JmPageImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    JmPageImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      _load(key),
      informationCollector: () => <DiagnosticsNode>[
        DiagnosticsProperty<String>(
          '页面',
          urlOverride ?? page.url ?? page.localPath ?? '',
        ),
      ],
    );
  }

  Future<ImageInfo> _load(JmPageImageProvider key) async {
    final bytes = await cache.load(
      page,
      urlOverride: urlOverride,
      reading: true,
    );
    Future<ui.Image> decode(Uint8List data) async {
      final codec = await ui.instantiateImageCodec(data);
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    }

    ui.Image source;
    try {
      source = await decode(bytes);
    } catch (_) {
      if (page.isLocal) rethrow;
      source = await decode(
        await cache.repair(page, bytes, urlOverride: urlOverride),
      );
    }
    final filename = imageFilename(
      page.localPath ?? page.url ?? 'page.${imageExtension(page.url ?? '')}',
    );
    final segments = imageSegmentCount(
      albumId: albumId,
      scrambleId: scrambleId,
      filename: filename,
    );
    if (segments <= 1 ||
        imageExtension(page.url ?? page.localPath ?? '') == 'gif') {
      return ImageInfo(image: source, scale: 1.0);
    }
    try {
      final restored = await _restoreRows(source, segments);
      source.dispose();
      return ImageInfo(image: restored, scale: 1.0);
    } catch (error) {
      source.dispose();
      throw JmImageException('图片还原失败', error);
    }
  }

  Future<ui.Image> _restoreRows(ui.Image source, int segments) async {
    final width = source.width;
    final height = source.height;
    final moves = imageRestoreMoves(height, segments);
    if (moves.isEmpty) return source;

    final raw =
        await source.toByteData(format: ui.ImageByteFormat.rawStraightRgba) ??
        await source.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (raw == null) {
      throw StateError('无法读取图片像素');
    }
    final sourceBytes = raw.buffer.asUint8List(
      raw.offsetInBytes,
      raw.lengthInBytes,
    );
    final rowBytes = width * 4;
    final output = Uint8List(sourceBytes.length);
    for (final move in moves) {
      final sourceStart = move.sourceY * rowBytes;
      final length = move.height * rowBytes;
      if (sourceStart < 0 || sourceStart + length > sourceBytes.length) {
        continue;
      }
      output.setRange(
        move.targetY * rowBytes,
        move.targetY * rowBytes + length,
        sourceBytes,
        sourceStart,
      );
    }
    return _decodeRgba(output, width, height);
  }

  Future<ui.Image> _decodeRgba(Uint8List bytes, int width, int height) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      bytes,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  @override
  bool operator ==(Object other) {
    return other is JmPageImageProvider &&
        other.page.localPath == page.localPath &&
        other.page.url == page.url &&
        other.urlOverride == urlOverride &&
        other.albumId == albumId &&
        other.scrambleId == scrambleId;
  }

  @override
  int get hashCode =>
      Object.hash(page.localPath, page.url, urlOverride, albumId, scrambleId);

  @override
  String toString() =>
      'JmPageImageProvider(${urlOverride ?? page.url ?? page.localPath})';
}

class JmImageException implements Exception {
  const JmImageException(this.message, this.cause);

  final String message;
  final Object cause;

  @override
  String toString() => message;
}
