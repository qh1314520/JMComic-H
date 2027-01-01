import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoRouteTransitionMixin;
import 'package:material_ui/material_ui.dart';

import 'page_switch.dart';

/// Direct manipulation follows the finger. These timings apply only to
/// settling after a gesture, or to a transition started by a tap.
abstract final class AppMotion {
  static const launch = Duration(milliseconds: 580);
  static const press = Duration(milliseconds: 80);
  static const release = Duration(milliseconds: 160);
  static const menu = Duration(milliseconds: 200);
  static const dismiss = Duration(milliseconds: 140);
  static const selection = Duration(milliseconds: 260);
  static const sheet = Duration(milliseconds: 300);
  static const sheetExit = Duration(milliseconds: 200);
  static const fade = Duration(milliseconds: 220);
  static const sweep = Duration(milliseconds: 1260);
  static const curve = Cubic(.22, .72, .22, 1);
  static const settle = Cubic(.32, 0, .16, 1);

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.reduceMotionOf(context);

  static Duration time(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}

/// Push and pop mirror the two directions of a home tab switch.
class AppPageTransitions extends PageTransitionsBuilder {
  const AppPageTransitions();

  @override
  Duration get transitionDuration => PageSwitchFrame.enter;
  @override
  Duration get reverseTransitionDuration => PageSwitchFrame.enter;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _RouteSwitch(
    route: route,
    primary: animation,
    secondary: secondaryAnimation,
    child: child,
  );
}

class _RouteSwitch extends StatefulWidget {
  const _RouteSwitch({
    required this.route,
    required this.primary,
    required this.secondary,
    required this.child,
  });

  final PageRoute<dynamic> route;
  final Animation<double> primary;
  final Animation<double> secondary;
  final Widget child;

  @override
  State<_RouteSwitch> createState() => _RouteSwitchState();
}

class _RouteSwitchState extends State<_RouteSwitch> {
  bool _entered = false;
  bool _covered = false;

  // If a push is reversed before it finishes, retrace it on both pages.
  // The initial offstage layout is not a visible completed push.
  void _onPrimary(AnimationStatus status) {
    if (status == AnimationStatus.completed && !widget.route.offstage) {
      _entered = true;
    }
  }

  void _onSecondary(AnimationStatus status) {
    if (status == AnimationStatus.completed) _covered = true;
    if (status == AnimationStatus.dismissed) _covered = false;
  }

  @override
  void initState() {
    super.initState();
    _onPrimary(widget.primary.status);
    _onSecondary(widget.secondary.status);
    widget.primary.addStatusListener(_onPrimary);
    widget.secondary.addStatusListener(_onSecondary);
  }

  @override
  void dispose() {
    widget.primary.removeStatusListener(_onPrimary);
    widget.secondary.removeStatusListener(_onSecondary);
    super.dispose();
  }

  PageSwitchFrame _frame(bool gesture) {
    final top = widget.primary.value < 1;
    if (!top && widget.secondary.value == 0) return PageSwitchFrame.visible;
    final clock = top ? widget.primary : widget.secondary;
    final reverse =
        (top ? _entered : _covered) &&
        (clock.status == AnimationStatus.reverse || gesture);
    return PageSwitchFrame.route(
      reverse ? 1 - clock.value : clock.value,
      incoming: top != reverse,
      reverse: reverse,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final frame = AppMotion.reduced(context)
        ? PageSwitchFrame.visible
        : _frame(ios && widget.route.popGestureInProgress);
    // Keep the iOS edge recognizer without layering a second slide on top.
    return frame.paint(
      ios
          ? CupertinoRouteTransitionMixin.buildPageTransitions(
              widget.route,
              context,
              kAlwaysCompleteAnimation,
              kAlwaysDismissedAnimation,
              widget.child,
            )
          : widget.child,
    );
  }
}
