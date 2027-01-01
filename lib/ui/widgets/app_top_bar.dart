import 'package:material_ui/material_ui.dart';

import '../theme/app_palette.dart';
import 'app_surface.dart';
import 'pressable.dart';

/// The status area stays on canvas; the controls sample the scrolling content.
class AppHeader extends StatelessWidget {
  const AppHeader({
    super.key,
    required this.child,
    this.inset = 16,
    this.below,
  });

  final Widget child;
  final double inset;
  final Widget? below;

  // The paint is inset without shrinking the 48 dp toolbar hit targets.
  static const extent = 48.0;
  static const paintInset = 4.0;
  static const contentStart = extent + 6;

  @override
  Widget build(BuildContext context) {
    final inner = (inset - 6).clamp(0.0, double.infinity);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: MediaQuery.paddingOf(context).top,
          color: context.palette.canvas,
        ),
        SafeArea(
          top: false,
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Stack(
              children: [
                Positioned.fill(
                  top: paintInset,
                  bottom: below == null ? paintInset : 0,
                  child: const FloatingSurface(
                    borderRadius: 20,
                    child: SizedBox.expand(),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: inner),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(height: extent, child: child),
                      ?below,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class AppLargeTitle extends StatelessWidget {
  const AppLargeTitle({
    super.key,
    required this.title,
    this.actions = const [],
  });
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.55,
                  color: context.palette.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
      ...actions,
    ],
  );
}

class CenteredTitle extends StatelessWidget {
  const CenteredTitle({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
  });
  final String title;
  final Widget? leading, trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(width: 48, child: leading),
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
      SizedBox(width: 48, child: trailing),
    ],
  );
}

class AppBackHeader extends StatelessWidget {
  const AppBackHeader({super.key, required this.title, required this.onBack});
  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => AppHeader(
    inset: 4,
    child: CenteredTitle(
      title: title,
      leading: IconButton(
        tooltip: '返回',
        onPressed: onBack,
        icon: Icon(
          Theme.of(context).platform == TargetPlatform.iOS
              ? Icons.arrow_back_ios_new_rounded
              : Icons.arrow_back_rounded,
          size: 22,
        ),
      ),
    ),
  );
}

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.filled = false,
    this.size = 40,
    this.iconSize = 21,
    this.iconColor,
    this.backgroundColor,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool filled;
  final double size;
  final double iconSize;
  final Color? iconColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    final foreground =
        iconColor ?? (filled ? palette.onAccent : palette.textPrimary);
    final button = Padding(
      padding: const EdgeInsets.all(4),
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(size),
        child: AppSurface(
          width: size,
          height: size,
          borderRadius: size / 2,
          color: filled ? palette.accent : backgroundColor ?? palette.surface,
          child: Center(
            child: Icon(icon, size: iconSize, color: foreground),
          ),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Semantics(label: tooltip, button: true, child: button);
  }
}
