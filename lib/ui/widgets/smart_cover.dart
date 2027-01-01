import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/cover_cache.dart';
import '../../providers/repositories.dart';
import '../theme/app_palette.dart';
import 'skeleton.dart';

class SmartCover extends ConsumerStatefulWidget {
  const SmartCover({
    super.key,
    required this.albumId,
    this.imageUrl,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    this.logicalWidth = 140,
    this.allowRetry = true,
  });
  final String albumId;
  final String? imageUrl;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final double logicalWidth;
  final bool allowRetry;

  @override
  ConsumerState<SmartCover> createState() => _SmartCoverState();
}

class _SmartCoverState extends ConsumerState<SmartCover> {
  CoverCache? _cache;
  String? _id;
  bool _enabled = false;
  int _activation = 0;
  double _screenHeight = 0;
  VoidCallback? _release;

  CoverPriority _priority() {
    if (!_enabled || !mounted) return CoverPriority.hidden;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) {
      return CoverPriority.nearby;
    }
    final top = box.localToGlobal(Offset.zero).dy;
    return top < _screenHeight && top + box.size.height > 0
        ? CoverPriority.visible
        : CoverPriority.nearby;
  }

  @override
  void dispose() {
    _release?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cache = ref.watch(coverCacheProvider);
    final enabled = TickerMode.valuesOf(context).enabled;
    _screenHeight = MediaQuery.sizeOf(context).height;
    if (_cache != cache || _id != widget.albumId || _enabled != enabled) {
      _release?.call();
      _cache = cache;
      _id = widget.albumId;
      if (!_enabled && enabled) _activation++;
      _enabled = enabled;
      _release = cache.observe(widget.albumId, _priority);
    }
    final palette = context.palette;
    final width = (widget.logicalWidth * MediaQuery.devicePixelRatioOf(context))
        .round();
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Image(
        key: ValueKey((widget.albumId, _activation)),
        image: ResizeImage(
          _CoverImage(cache, widget.albumId, widget.imageUrl),
          width: width,
        ),
        fit: widget.fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => Consumer(
          builder: (context, ref, _) {
            // 网络恢复时重新解析失败的图片。隐藏页在重新激活时会自行重试。
            if (_enabled) {
              ref.listen(coverRetryProvider, (_, _) {
                if (mounted && _enabled) setState(() => _activation++);
              });
            }
            return ColoredBox(
              color: palette.surfaceMuted,
              child: Center(
                child: widget.allowRetry
                    ? Semantics(
                        label: '重新加载封面',
                        button: true,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(48, 48),
                            foregroundColor: context.accentText,
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () => setState(() => _activation++),
                          child: const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.refresh_rounded, size: 21),
                              Text('重试', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                        ),
                      )
                    : Icon(
                        Icons.broken_image_outlined,
                        color: palette.textSecondary,
                      ),
              ),
            );
          },
        ),
        frameBuilder: (context, child, frame, syncLoaded) {
          if (syncLoaded) return child;
          return AnimatedSwitcher(
            duration: LoadingMotion.reduced(context)
                ? Duration.zero
                : LoadingMotion.fade,
            switchInCurve: LoadingMotion.curve,
            switchOutCurve: LoadingMotion.curve,
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: frame == null
                ? const SkeletonPulse(child: SkeletonBox(radius: 0))
                : child,
          );
        },
      ),
    );
  }
}

class _CoverImage extends ImageProvider<_CoverImage> {
  const _CoverImage(this.cache, this.id, this.url);
  final CoverCache cache;
  final String id;
  final String? url;

  @override
  Future<_CoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_CoverImage key, ImageDecoderCallback decode) {
    return MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);
  }

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await cache.load(id, url);
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is _CoverImage && other.id == id && other.cache == cache;
  @override
  int get hashCode => Object.hash(id, cache);
}
