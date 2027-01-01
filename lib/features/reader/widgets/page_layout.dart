import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../reader_options.dart';

// Keep a safety margin and never shave more than a fifth off one edge.
Rect contentBounds(Uint8List rgba, int w, int h) {
  bool ink(int x, int y) {
    final i = 4 * (y * w + x);
    return rgba[i + 3] > 16 &&
        (rgba[i] < 245 || rgba[i + 1] < 245 || rgba[i + 2] < 245);
  }

  int edge(int size, int length, bool vertical, bool reverse) {
    for (int i = 0; i < size ~/ 5; i++) {
      final k = reverse ? size - 1 - i : i;
      for (int j = 0; j < length; j++) {
        if (vertical ? ink(k, j) : ink(j, k)) return (i - 2).clamp(0, size);
      }
    }
    return 0;
  }

  return Rect.fromLTRB(
    edge(w, h, true, false).toDouble(),
    edge(h, w, false, false).toDouble(),
    (w - edge(w, h, true, true)).toDouble(),
    (h - edge(h, w, false, true)).toDouble(),
  );
}

class PageLayout extends StatefulWidget {
  const PageLayout({
    super.key,
    required this.provider,
    required this.options,
    required this.second,
    required this.expand,
    required this.onSpread,
    required this.fallback,
  });
  final ImageProvider provider;
  final Set<ReaderOption> options;
  final bool second, expand;
  final VoidCallback? onSpread;
  final Widget fallback;
  @override
  State<PageLayout> createState() => _PageLayoutState();
}

class _PageLayoutState extends State<PageLayout> {
  ImageStream? _stream;
  ImageInfo? _frame;
  Rect? _bounds;
  late final _listener = ImageStreamListener(_loaded, onError: (_, _) {});
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(PageLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider ||
        oldWidget.options != widget.options ||
        oldWidget.fallback.key != widget.fallback.key) {
      _resolve();
    }
  }

  void _resolve() {
    _stream?.removeListener(_listener);
    _frame?.dispose();
    _bounds = null;
    _frame = null;
    _stream = widget.provider.resolve(createLocalImageConfiguration(context))
      ..addListener(_listener);
  }

  Future<void> _loaded(ImageInfo frame, bool sync) async {
    _frame?.dispose();
    _frame = frame;
    final img = frame.image;
    final w = img.width, h = img.height;
    var rect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    if (widget.options.contains(ReaderOption.trim) && w * h < 14000000) {
      try {
        final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (!mounted || _frame != frame) return;
        if (data != null) {
          rect = contentBounds(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            w,
            h,
          );
        }
      } catch (_) {
        /* Render the original when pixel readback is unavailable. */
      }
    }
    if (!mounted || _frame != frame) return;
    if (sync && !widget.options.contains(ReaderOption.trim)) {
      _bounds = rect;
    } else {
      setState(() => _bounds = rect);
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _frame?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bounds = _bounds;
    if (bounds == null) return widget.fallback;
    final split =
        widget.options.contains(ReaderOption.split) &&
        MediaQuery.orientationOf(context) == Orientation.portrait &&
        bounds.width >= bounds.height * 1.2;
    if (split && widget.expand && !widget.second && widget.onSpread != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && bounds == _bounds) widget.onSpread?.call();
      });
    }
    Widget piece(bool second) {
      final right = second != widget.options.contains(ReaderOption.rtl);
      final src = !split
          ? bounds
          : Rect.fromLTWH(
              right ? bounds.center.dx : bounds.left,
              bounds.top,
              bounds.width / 2,
              bounds.height,
            );
      return AspectRatio(
        aspectRatio: src.width / src.height,
        child: CustomPaint(painter: _PagePaint(_frame!.image, src)),
      );
    }

    if (widget.expand) return Center(child: piece(widget.second));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [piece(false), if (split) piece(true)],
    );
  }
}

class _PagePaint extends CustomPainter {
  _PagePaint(this.image, this.source);
  final ui.Image image;
  final Rect source;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    image,
    source,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.medium,
  );
  @override
  bool shouldRepaint(_PagePaint old) =>
      old.image != image || old.source != source;
}
