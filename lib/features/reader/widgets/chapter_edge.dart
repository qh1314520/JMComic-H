import 'package:material_ui/material_ui.dart';

/// A drag can cross at most one boundary. Only continuous reading may
/// finish a forward drag with momentum; going back needs a deliberate pull.
class ChapterEdge extends StatefulWidget {
  const ChapterEdge({
    super.key,
    required this.child,
    required this.onAdvance,
    this.onRetreat,
    this.continuous = false,
  });
  final Widget child;
  final VoidCallback onAdvance;
  final VoidCallback? onRetreat;
  final bool continuous;

  @override
  State<ChapterEdge> createState() => _ChapterEdgeState();
}

class _ChapterEdgeState extends State<ChapterEdge> {
  double _distance = 0;
  bool _sent = false;
  bool _forward = false;
  bool _mayAdvance = false;
  bool _mayRetreat = false;

  bool _scroll(ScrollNotification event) {
    if (event.depth != 0) return false;
    final metrics = event.metrics;
    if (event is ScrollStartNotification && event.dragDetails != null) {
      _distance = 0;
      _forward = false;
      _sent = false;
      // A long page turn can reach an edge and overscroll in the same
      // update. Only a new drag starting at that edge may leave the chapter.
      // Extents are logical in both reading directions; a single page has both.
      _mayAdvance = widget.continuous || metrics.extentAfter == 0;
      _mayRetreat = widget.continuous || metrics.extentBefore == 0;
    }
    if (_sent) return false;
    if (event is ScrollEndNotification) {
      if (widget.continuous && _forward && metrics.extentAfter == 0) {
        _sent = true;
        widget.onAdvance();
      }
      _forward = false;
    } else if (event is OverscrollNotification && event.dragDetails != null) {
      if (_distance * event.overscroll < 0) _distance = 0;
      _distance += event.overscroll;
      if (_mayAdvance && _distance >= 32 && metrics.extentAfter == 0) {
        _sent = true;
        widget.onAdvance();
      } else if (_mayRetreat && _distance <= -32 && metrics.extentBefore == 0) {
        _sent = true;
        widget.onRetreat?.call();
      }
    } else if (event is ScrollUpdateNotification && event.dragDetails != null) {
      _distance = 0;
      _forward = (event.scrollDelta ?? 0) > 0;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _scroll,
        child: widget.child,
      );
}
