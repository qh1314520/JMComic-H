import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/reader_document.dart';
import '../../../core/services/page_image_provider.dart';
import '../../../providers/repositories.dart';

import '../../../ui/theme/app_motion.dart';
import '../../../ui/theme/app_palette.dart';

/// Fetch only after a brief pause. Passing over a page never writes history.
class ReaderPageScrubber extends StatefulWidget {
  const ReaderPageScrubber({
    super.key,
    required this.page,
    required this.total,
    required this.onSeek,
    this.document,
  });

  final int page, total;
  final ReaderDocument? document;
  final ValueChanged<int> onSeek;

  @override
  State<ReaderPageScrubber> createState() => _ReaderPageScrubberState();
}

class _ReaderPageScrubberState extends State<ReaderPageScrubber> {
  final _overlay = OverlayPortalController();
  final _link = LayerLink();
  Timer? _delay;
  int? _shown;
  void _close() {
    _delay?.cancel();
    _overlay.hide();
    _shown = null;
    setState(() => _preview = null);
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  int? _pointer;
  int? _preview;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final last = widget.total - 1;
    final page = _preview ?? widget.page;
    final enabled = last > 0;
    final progress = enabled ? page / last : 1.0;
    return Semantics(
      slider: true,
      label: '阅读进度',
      value: '第 ${page + 1} 页，共 ${widget.total} 页',
      enabled: enabled,
      excludeSemantics: true,
      increasedValue: page < last
          ? '第 ${page + 2} 页，共 ${widget.total} 页'
          : null,
      decreasedValue: page > 0 ? '第 $page 页，共 ${widget.total} 页' : null,
      onIncrease: page < last ? () => widget.onSeek(page + 1) : null,
      onDecrease: page > 0 ? () => widget.onSeek(page - 1) : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const radius = 10.0;
          final track = constraints.maxWidth - 2 * radius;
          int index(double x) =>
              (((x - radius) / track).clamp(0.0, 1.0) * last).round();
          void preview(double x) {
            final target = index(x);
            if (_preview == target) return;
            setState(() => _preview = target);
            _delay?.cancel();
            if (widget.document == null) return;
            _overlay.hide();
            _delay = Timer(const Duration(milliseconds: 125), () {
              if (!mounted || _preview != target) return;
              setState(() => _shown = target);
              _overlay.show();
            });
          }

          // Once a drag is accepted, a gesture recognizer can report
          // pointer cancellation as a drag end. Only an actual up
          // from the initiating finger should commit a seek.
          return CompositedTransformTarget(
            link: _link,
            child: OverlayPortal(
              controller: _overlay,
              overlayChildBuilder: (context) {
                final doc = widget.document;
                final i = _shown;
                if (doc == null || i == null || i >= doc.pages.length) {
                  return const SizedBox.shrink();
                }
                return Positioned(
                  left: 0,
                  top: 0,
                  child: IgnorePointer(
                    child: CompositedTransformFollower(
                      link: _link,
                      showWhenUnlinked: false,
                      targetAnchor: Alignment.topCenter,
                      followerAnchor: Alignment.bottomCenter,
                      offset: Offset((progress - .5) * track, -12),
                      child: Consumer(
                        builder: (context, ref, _) => Container(
                          key: const ValueKey('page-thumbnail'),
                          width: 84,
                          height: 114,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: palette.border),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: Image(
                              fit: BoxFit.contain,
                              image: JmPageImageProvider(
                                page: doc.pages[i],
                                albumId: int.tryParse(doc.chapterId) ?? 0,
                                scrambleId: doc.scrambleId,
                                cache: ref.read(pageCacheProvider),
                              ),
                              errorBuilder: (_, _, _) =>
                                  Center(child: Text('第 ${i + 1} 页')),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) {
                  if (!enabled || _pointer != null) return;
                  _pointer = event.pointer;
                  preview(event.localPosition.dx);
                },
                onPointerMove: (event) {
                  if (event.pointer == _pointer) {
                    preview(event.localPosition.dx);
                  }
                },
                onPointerCancel: (event) {
                  if (event.pointer != _pointer) return;
                  _pointer = null;
                  _close();
                },
                onPointerUp: (event) {
                  if (event.pointer != _pointer) return;
                  _pointer = null;
                  _close();
                  widget.onSeek(index(event.localPosition.dx));
                },
                child: SizedBox(
                  height: 48,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Positioned(
                        top: 4,
                        left: 0,
                        right: 0,
                        height: 16,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${page + 1} / ${widget.total}',
                            style: TextStyle(
                              color: _preview == null
                                  ? palette.textPrimary
                                  : palette.accentText,
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 4,
                        height: 24,
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: radius,
                              ),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 4,
                                color: palette.accent,
                                backgroundColor: palette.border,
                                borderRadius: BorderRadius.circular(2),
                                trackGap: 0,
                                stopIndicatorRadius: 0,
                              ),
                            ),
                            if (enabled)
                              Positioned(
                                left: progress * track,
                                child: AnimatedScale(
                                  scale:
                                      _preview != null &&
                                          !AppMotion.reduced(context)
                                      ? 1.10
                                      : 1,
                                  duration: AppMotion.time(
                                    context,
                                    _preview != null
                                        ? AppMotion.press
                                        : AppMotion.release,
                                  ),
                                  curve: AppMotion.curve,
                                  child: Container(
                                    width: 2 * radius,
                                    height: 2 * radius,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: palette.accent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
