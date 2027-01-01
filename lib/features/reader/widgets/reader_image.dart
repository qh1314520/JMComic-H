import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/jm_exception.dart';
import '../../../core/models/reader_document.dart';
import '../../../core/services/page_image_provider.dart';
import '../reader_options.dart';
import 'page_layout.dart';
import '../../../providers/repositories.dart';
import '../../../ui/theme/app_palette.dart';

class ReaderImage extends ConsumerStatefulWidget {
  const ReaderImage({
    super.key,
    required this.page,
    required this.albumId,
    required this.scrambleId,
    this.fit = BoxFit.fitWidth,
    this.expand = false,
    this.onSpread,
    this.second = false,
  });

  final ReaderPageSource page;
  final int albumId;
  final int scrambleId;
  final BoxFit fit;
  final bool expand, second;
  final VoidCallback? onSpread;

  @override
  ConsumerState<ReaderImage> createState() => _ReaderImageState();
}

class _ReaderImageState extends ConsumerState<ReaderImage> {
  int _attempt = 0;
  int _retry = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ReaderImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.url != widget.page.url ||
        oldWidget.page.localPath != widget.page.localPath) {
      _attempt = 0;
      _timer?.cancel();
      _timer = null;
      _retry++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cache = ref.read(pageCacheProvider);
    final options = ref.watch(readerOptions);
    final provider = JmPageImageProvider(
      page: widget.page,
      albumId: widget.albumId,
      scrambleId: widget.scrambleId,
      cache: cache,
    );

    final image = Image(
      key: ValueKey(_retry),
      image: provider,
      fit: widget.fit,
      width: widget.expand ? null : double.infinity,
      height: widget.expand ? double.infinity : null,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return _placeholder(const CircularProgressIndicator(strokeWidth: 2));
      },
      errorBuilder: (context, error, stackTrace) {
        if (error is JmNetworkException &&
            !widget.page.isLocal &&
            _attempt == 0) {
          _timer ??= Timer(const Duration(seconds: 2), () {
            if (mounted) {
              setState(() {
                _attempt++;
                _retry++;
                _timer = null;
              });
            }
          });
          return _placeholder(const CircularProgressIndicator(strokeWidth: 2));
        }
        return _error(context);
      },
    );

    if (options.contains(ReaderOption.trim) ||
        options.contains(ReaderOption.split) &&
            MediaQuery.orientationOf(context) == Orientation.portrait) {
      return PageLayout(
        provider: provider,
        options: options,
        second: widget.second,
        expand: widget.expand,
        onSpread: widget.onSpread,
        fallback: image,
      );
    }
    if (!widget.expand) return image;
    return SizedBox.expand(child: image);
  }

  Widget _placeholder(Widget indicator) {
    final palette = context.palette;
    final content = ColoredBox(
      color: palette.canvas,
      child: Center(child: SizedBox(width: 22, height: 22, child: indicator)),
    );
    if (widget.expand) return content;
    return AspectRatio(aspectRatio: 3 / 4, child: content);
  }

  Widget _error(BuildContext context) {
    final content = ColoredBox(
      color: context.palette.canvas,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.refresh_rounded,
              size: 24,
              color: context.palette.accentText,
            ),
            const SizedBox(height: 8),
            Text(
              '加载失败，点按重试',
              style: TextStyle(
                fontSize: 12,
                color: context.palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
    return GestureDetector(
      onTap: () => setState(() {
        _attempt = 0;
        _retry++;
      }),
      child: widget.expand
          ? content
          : AspectRatio(aspectRatio: 3 / 4, child: content),
    );
  }
}

/// 阅读页缩放：未放大时把纵向手势交给外层列表，放大后才接管平移。
class ReaderZoom extends StatefulWidget {
  const ReaderZoom({super.key, required this.child});

  final Widget child;

  @override
  State<ReaderZoom> createState() => _ReaderZoomState();
}

class _ReaderZoomState extends State<ReaderZoom> {
  final TransformationController _controller = TransformationController();
  bool _zoomed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      transformationController: _controller,
      minScale: 1,
      maxScale: 4,
      panEnabled: _zoomed,
      scaleEnabled: true,
      onInteractionUpdate: (_) {
        final zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
        if (zoomed != _zoomed) {
          setState(() => _zoomed = zoomed);
        }
      },
      child: widget.child,
    );
  }
}
