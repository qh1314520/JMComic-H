import 'package:material_ui/material_ui.dart';

import '../theme/app_palette.dart';
import 'app_surface.dart';
import 'pressable.dart';

class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.leading,
    this.height = 34,
    this.touchPadding = 0,
    this.fontSize = 12.5,
    this.horizontalPadding = 14,
    this.textColor,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading;
  final double height;
  final double touchPadding;
  final double fontSize;
  final double horizontalPadding;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    final foreground =
        textColor ?? (selected ? palette.onAccent : palette.textPrimary);
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: touchPadding),
        child: SizedBox(
          height: height,
          child: AppSurface(
            borderRadius: height / 2,
            color: selected ? palette.accent : palette.surfaceMuted,
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Center(
              widthFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[
                    IconTheme(
                      data: IconThemeData(size: 14, color: foreground),
                      child: leading!,
                    ),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      strutStyle: StrutStyle(
                        fontSize: fontSize,
                        height: 1,
                        leading: 0,
                        forceStrutHeight: true,
                      ),
                      style: TextStyle(
                        fontSize: fontSize,
                        height: 1,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        letterSpacing: -0.1,
                        color: foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AppTag extends StatelessWidget {
  const AppTag({super.key, required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: surfaceDecoration(context, 14),
        child: Center(
          widthFactor: 1,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
