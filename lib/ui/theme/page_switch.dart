import 'package:flutter/widgets.dart';

/// One frame shared by the home tabs and both layers of a route transition.
class PageSwitchFrame {
  const PageSwitchFrame(this.dx, this.opacity);

  static const visible = PageSwitchFrame(0, 1);
  static const enter = Duration(milliseconds: 320);
  static const leave = Duration(milliseconds: 290);
  static const reduced = Duration(milliseconds: 140);

  final double dx;
  final double opacity;

  static PageSwitchFrame hidden(int side) => PageSwitchFrame(side * 12.0, 0);

  PageSwitchFrame towards(PageSwitchFrame end, double progress) {
    final slide = Curves.easeInOut.transform(progress);
    final fade = Curves.easeOut.transform(progress);
    return PageSwitchFrame(
      dx + (end.dx - dx) * slide,
      opacity + (end.opacity - opacity) * fade,
    );
  }

  // The two routes share one clock. The outgoing page finishes first.
  static PageSwitchFrame route(
    double progress, {
    required bool incoming,
    required bool reverse,
  }) {
    final side = reverse ? -1 : 1;
    if (incoming) return hidden(side).towards(visible, progress);
    final t = progress * enter.inMilliseconds / leave.inMilliseconds;
    return visible.towards(hidden(-side), t.clamp(0.0, 1.0));
  }

  Widget paint(Widget? child, {bool stationary = false}) => Transform.translate(
    offset: Offset(stationary ? 0 : dx, 0),
    child: Opacity(opacity: opacity, child: child),
  );
}
