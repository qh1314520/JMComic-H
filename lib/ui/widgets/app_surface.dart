import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoSwitch;
import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../theme/app_palette.dart';

/// Opaque surface with an inside divider. The border never changes child layout.
BoxDecoration surfaceDecoration(
  BuildContext context,
  double radius, {
  Color? fill,
  bool selected = false,
}) {
  final p = context.palette;
  assert(fill == null || fill.a == 1);
  return BoxDecoration(
    color: selected ? p.accent : fill ?? p.surfaceMuted,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: selected ? p.accentText : p.border, width: .6),
  );
}

class AppSurface extends StatelessWidget {
  const AppSurface({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 24,
    this.padding = EdgeInsets.zero,
    this.color,
    required this.child,
  });
  final double? width, height;
  final double borderRadius;
  final EdgeInsets padding;
  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(borderRadius);
    final fill = color ?? palette.surface;
    assert(fill.a == 1, 'Use an opaque surface color');
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: fill == palette.accent
                  ? palette.accentText
                  : palette.border,
              width: .6,
            ),
          ),
          child: ColoredBox(
            color: fill,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Only for controls floating above content. Clip *before* filtering so
/// scrolling does not require a full-screen blur, and keep the ink sharp.
class FloatingSurface extends StatelessWidget {
  const FloatingSurface({
    super.key,
    required this.borderRadius,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final double borderRadius;
  final EdgeInsets padding;
  final Widget child;

  static final _blur = ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(borderRadius);
    final contrast = MediaQuery.highContrastOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            // An offset outer mask cuts a hard strip along the lower edge.
            color: Colors.black.withValues(alpha: context.isDark ? .16 : .065),
            blurRadius: 10,
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: _blur,
          enabled: !contrast,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: palette.border.withValues(alpha: contrast ? 1 : .38),
                width: 1 / MediaQuery.devicePixelRatioOf(context),
              ),
            ),
            child: ColoredBox(
              color: contrast
                  ? palette.surface
                  : palette.surface.withValues(
                      alpha: context.isDark ? .68 : .62,
                    ),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class AppSlider extends StatefulWidget {
  const AppSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.height = 34,
  });

  final double value;
  final double min;
  final double max;
  final double height;
  final ValueChanged<double> onChanged;

  @override
  State<AppSlider> createState() => _AppSliderState();
}

class _AppSliderState extends State<AppSlider> {
  bool _active = false;

  void _update(BuildContext context, double dx, double width) {
    final t = (dx / width).clamp(0.0, 1.0);
    widget.onChanged(widget.min + (widget.max - widget.min) * t);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final t = ((widget.value - widget.min) / (widget.max - widget.min)).clamp(
      0.0,
      1.0,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const thumb = 22.0;
        final x = (width - thumb) * t;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            setState(() => _active = true);
            _update(context, d.localPosition.dx - thumb / 2, width - thumb);
          },
          onTapUp: (_) => setState(() => _active = false),
          onTapCancel: () => setState(() => _active = false),
          onHorizontalDragStart: (_) => setState(() => _active = true),
          onHorizontalDragUpdate: (d) {
            _update(context, d.localPosition.dx - thumb / 2, width - thumb);
          },
          onHorizontalDragEnd: (_) => setState(() => _active = false),
          onHorizontalDragCancel: () => setState(() => _active = false),
          child: SizedBox(
            height: widget.height,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: t,
                    minHeight: 5,
                    color: palette.accent,
                    backgroundColor: palette.border,
                    stopIndicatorRadius: 0,
                    trackGap: 0,
                  ),
                ),
                Positioned(
                  left: x,
                  child: AnimatedScale(
                    scale: _active && !AppMotion.reduced(context) ? 1.10 : 1,
                    duration: AppMotion.time(
                      context,
                      _active ? AppMotion.press : AppMotion.release,
                    ),
                    curve: AppMotion.curve,
                    child: Container(
                      width: thumb,
                      height: thumb,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: palette.accent, width: 2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

void showAppToast(BuildContext context, String message) {
  final overlay = Overlay.of(context);
  var visible = true;
  final entry = OverlayEntry(
    builder: (context) => Positioned(
      left: 32,
      right: 32,
      bottom: MediaQuery.paddingOf(context).bottom + 104,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          duration: AppMotion.time(
            context,
            visible ? AppMotion.menu : AppMotion.dismiss,
          ),
          curve: AppMotion.curve,
          tween: Tween(begin: 0, end: visible ? 1.0 : 0.0),
          builder: (_, value, child) => Transform.translate(
            offset: Offset(0, 6 * (1 - value)),
            child: Opacity(
              opacity: value,
              alwaysIncludeSemantics: true,
              child: child,
            ),
          ),
          child: AppSurface(
            height: 44,
            borderRadius: 22,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    decoration: TextDecoration.none,
                    fontSize: 12,
                    color: context.palette.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Future<void>.delayed(const Duration(milliseconds: 2060), () async {
    if (!entry.mounted) return;
    visible = false;
    entry.markNeedsBuild();
    await Future<void>.delayed(AppMotion.dismiss);
    if (entry.mounted) entry.remove();
  });
}

class AppSurfaceCard extends StatelessWidget {
  const AppSurfaceCard({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      borderRadius: borderRadius,
      padding: padding,
      child: child,
    );
  }
}

/// One thumb and track treatment in preferences, sheets and reader controls.
class AppToggle extends StatelessWidget {
  const AppToggle({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      height: 48,
      child: Center(
        widthFactor: 1,
        child: CupertinoSwitch(
          value: value,
          activeTrackColor: palette.accent,
          inactiveTrackColor: MediaQuery.highContrastOf(context)
              ? palette.textTertiary
              : context.isDark
              ? const Color(0xFF48484A)
              : const Color(0xFFE1E1E6),
          thumbColor: Colors.white,
          onChanged: onChanged,
        ),
      ),
    );
  }
}
