import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.scale = true,
    this.pressedOpacity = 0.72,
    this.behavior = HitTestBehavior.opaque,
    this.splashColor,
    this.highlightColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final bool scale;
  final double pressedOpacity;
  final HitTestBehavior behavior;
  final Color? splashColor;
  final Color? highlightColor;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  bool get _isApple {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null && widget.onLongPress == null) return widget.child;
    if (_isApple) {
      final reduced = AppMotion.reduced(context);
      final duration = AppMotion.time(
        context,
        _pressed ? AppMotion.press : AppMotion.release,
      );
      return GestureDetector(
        behavior: widget.behavior,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedOpacity(
          opacity: _pressed ? widget.pressedOpacity : 1,
          duration: duration,
          curve: AppMotion.curve,
          child: AnimatedScale(
            scale: _pressed && widget.scale && !reduced ? 0.975 : 1,
            duration: duration,
            curve: AppMotion.curve,
            child: widget.child,
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        borderRadius: widget.borderRadius,
        splashColor:
            widget.splashColor ??
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
        highlightColor:
            widget.highlightColor ??
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.04),
        child: widget.child,
      ),
    );
  }
}
