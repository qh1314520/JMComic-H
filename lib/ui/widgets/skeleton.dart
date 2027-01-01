import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../theme/app_palette.dart';

typedef LoadingMotion = AppMotion;

/// One clock per group. Paint the pulse without rebuilding the surrounding list.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;
  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: LoadingMotion.sweep,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateClock();
  }

  @override
  void didUpdateWidget(SkeletonPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) _updateClock();
  }

  void _updateClock() {
    if (!widget.enabled || LoadingMotion.reduced(context)) {
      _clock.stop();
      _clock.value = 0;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Sweep(clock: _clock, child: widget.child);
}

class _Sweep extends InheritedWidget {
  const _Sweep({required this.clock, required super.child});
  final Animation<double> clock;
  @override
  bool updateShouldNotify(_Sweep oldWidget) => clock != oldWidget.clock;
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height, this.radius = 11});
  final double? width;
  final double? height;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final clock = context.dependOnInheritedWidgetOfExactType<_Sweep>()?.clock;
    return SizedBox(
      width: width ?? double.infinity,
      height: height ?? double.infinity,
      child: CustomPaint(
        painter: _SweepPainter(
          clock,
          radius,
          Color.lerp(
            palette.canvas,
            palette.textSecondary,
            context.isDark ? .17 : .135,
          )!,
          Color.lerp(
            palette.surface,
            palette.accent,
            context.isDark ? .18 : .075,
          )!,
        ),
      ),
    );
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.clock, this.radius, this.base, this.light)
    : super(repaint: clock);
  final Animation<double>? clock;
  final double radius;
  final Color base, light;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..color = base;
    if (clock != null) {
      final t = 1 - (2 * clock!.value - 1).abs();
      paint.color = Color.lerp(base, light, Curves.easeInOutSine.transform(t))!;
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) =>
      clock != old.clock ||
      radius != old.radius ||
      base != old.base ||
      light != old.light;
}

class GridSkeleton extends StatelessWidget {
  const GridSkeleton({
    super.key,
    this.count = 24,
    this.crossAxisCount = 3,
    this.childAspectRatio = .53,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 32),
    this.crossAxisSpacing = 12,
    this.mainAxisSpacing = 20,
  });
  final int count, crossAxisCount;
  final double childAspectRatio, crossAxisSpacing, mainAxisSpacing;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.palette.canvas,
    child: CustomScrollView(
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      slivers: [
        GridSkeletonSliver(
          count: count,
          crossAxisCount: crossAxisCount,
          childAspectRatio: childAspectRatio,
          padding: padding,
          crossAxisSpacing: crossAxisSpacing,
          mainAxisSpacing: mainAxisSpacing,
        ),
      ],
    ),
  );
}

class GridSkeletonSliver extends StatelessWidget {
  const GridSkeletonSliver({
    super.key,
    this.count = 24,
    this.crossAxisCount = 3,
    this.childAspectRatio = .53,
    this.mainAxisExtent,
    this.padding = const EdgeInsets.fromLTRB(14, 0, 14, 20),
    this.crossAxisSpacing = 9,
    this.mainAxisSpacing = 14,
  });
  final int count, crossAxisCount;
  final double? mainAxisExtent;
  final double childAspectRatio, crossAxisSpacing, mainAxisSpacing;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => SkeletonPulse(
    child: SliverPadding(
      padding: padding,
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          childAspectRatio: childAspectRatio,
          mainAxisExtent: mainAxisExtent,
          crossAxisSpacing: crossAxisSpacing,
          mainAxisSpacing: mainAxisSpacing,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => GridSkeletonCell(index: index),
          childCount: count,
          addSemanticIndexes: false,
        ),
      ),
    ),
  );
}

class GridSkeletonCell extends StatelessWidget {
  const GridSkeletonCell({super.key, required this.index});
  final int index;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AspectRatio(aspectRatio: 3 / 4, child: SkeletonBox()),
        const SizedBox(height: 9),
        FractionallySizedBox(
          widthFactor: const [.94, .78, .87][index % 3],
          child: const SkeletonBox(height: 11, radius: 5),
        ),
        const SizedBox(height: 7),
        FractionallySizedBox(
          widthFactor: const [.48, .56, .4][index % 3],
          child: const SkeletonBox(height: 9, radius: 4),
        ),
      ],
    ),
  );
}
