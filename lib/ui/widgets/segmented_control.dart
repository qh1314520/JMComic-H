import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../theme/app_palette.dart';
import 'pressable.dart';

class AppSegment<T> {
  const AppSegment({required this.value, required this.label});

  final T value;
  final String label;
}

/// Shared segmented selection for library, detail and reader.
class AppSegmentedControl<T> extends StatelessWidget {
  const AppSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 38,
    this.embedded = false,
    this.pageController,
  });

  final List<AppSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;
  final bool embedded;
  final PageController? pageController;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final controller = pageController;
    final activeIndex = segments.indexWhere((s) => s.value == selected);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final itemWidth = width / segments.length;
        final indicator = SizedBox(
          width: itemWidth - 6,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(height / 2),
              border: Border.all(color: palette.border, width: .6),
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: const SizedBox(width: 18, height: 2.5),
                ),
              ),
            ),
          ),
        );
        Widget place(double index, Widget? child) => Transform.translate(
          offset: Offset(index * itemWidth, 0),
          child: child,
        );
        final content = Stack(
          children: [
            Positioned(
              left: 3,
              top: 3,
              bottom: 3,
              child: controller == null
                  ? TweenAnimationBuilder<double>(
                      tween: Tween(end: activeIndex.toDouble()),
                      duration: AppMotion.time(context, AppMotion.selection),
                      curve: AppMotion.settle,
                      builder: (_, value, child) => place(value, child),
                      child: indicator,
                    )
                  : AnimatedBuilder(
                      animation: controller,
                      builder: (_, child) {
                        final page = controller.hasClients
                            ? controller.page
                            : null;
                        return place(
                          (page ?? activeIndex.toDouble()).clamp(
                            0.0,
                            segments.length - 1.0,
                          ),
                          child,
                        );
                      },
                      child: indicator,
                    ),
            ),
            Row(
              children: [
                for (var index = 0; index < segments.length; index++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: index == activeIndex,
                      child: Pressable(
                        onTap: () => onChanged(segments[index].value),
                        scale: false,
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: AppMotion.time(
                              context,
                              AppMotion.release,
                            ),
                            curve: AppMotion.curve,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: index == activeIndex
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: index == activeIndex
                                  ? palette.textPrimary
                                  : palette.textSecondary,
                            ),
                            child: Text(
                              segments[index].label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
        if (embedded) return SizedBox(height: height, child: content);
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: palette.surfaceMuted,
            borderRadius: BorderRadius.circular(height / 2),
          ),
          child: content,
        );
      },
    );
  }
}
