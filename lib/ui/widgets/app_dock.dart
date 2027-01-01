import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../theme/app_palette.dart';
import 'app_dock_motion.dart';
import 'app_tab_bar.dart';
import 'dock_frost.dart';

class DockBackdrop extends RepaintBoundary {
  const DockBackdrop({super.key, required super.child});
  @override
  DockBackdropBoundary createRenderObject(BuildContext context) =>
      DockBackdropBoundary();
}

class DockBackdropBoundary extends RenderRepaintBoundary {
  Future<ui.Image> capture(Rect region, double ratio) =>
      (layer! as OffsetLayer).toImage(region, pixelRatio: ratio);
}

class AppDock extends StatefulWidget {
  const AppDock({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.backdropKey,
  });
  final int currentIndex;
  final ValueChanged<int> onTap;
  final GlobalKey? backdropKey;
  static const height = DockMotion.height;
  static const _gap = 22.0;
  static double clearanceFor(BuildContext context) => height + _gap + 12;
  @override
  State<AppDock> createState() => _AppDockState();
}

class _AppDockState extends State<AppDock> with SingleTickerProviderStateMixin {
  late final _motion = DockMotion(widget.currentIndex);
  late final Ticker _ticker = createTicker(_tick);
  final _surfaceKey = GlobalKey();
  final _labelsKey = GlobalKey();
  Duration _lastFrame = Duration.zero;
  int? _pointer;
  bool _reduced = false;
  bool _capturing = false;
  DateTime? _lastCapture;
  ui.FragmentShader? _glass;
  ui.Image? _scene;
  ui.Image? _frost;
  ui.Image? _icons;
  Rect _sceneRect = Rect.zero;
  Offset? _lastPoint;
  bool get _lensReady =>
      _glass != null && _scene != null && _frost != null && _icons != null;

  @override
  void initState() {
    super.initState();
    unawaited(_prepareGlass());
  }

  Future<void> _prepareGlass() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/dock_prism.frag',
      );
      if (mounted) setState(() => _glass = program.fragmentShader());
    } catch (error) {
      debugPrint('Dock shader unavailable: $error');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = AppMotion.reduced(context);
    if (_reduced) {
      _ticker.stop();
      _motion.rest(widget.currentIndex);
    }
  }

  @override
  void didUpdateWidget(AppDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      if (_reduced) {
        _motion.rest(widget.currentIndex);
      } else {
        _motion.select(widget.currentIndex);
        _wake();
      }
    }
  }

  void _wake() {
    if (_reduced || _ticker.isActive) return;
    _lastFrame = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = math.min((elapsed - _lastFrame).inMicroseconds / 1e6, .05);
    _lastFrame = elapsed;
    final moving = _motion.step(dt);
    if (!moving && !(_motion.held && widget.backdropKey != null)) {
      _ticker.stop();
    }
    setState(() {});
    if (_motion.opacity > .001) unawaited(_captureScene());
  }

  // The reference consumes an explicit scene texture. Capture only the narrow
  // band behind the dock, excluding the dock itself, while the lens is active.
  // Its logical origin is carried with the image, with no backend-dependent UVs.
  Future<void> _captureScene({bool force = false}) async {
    if (_capturing || _glass == null || widget.backdropKey == null) return;
    final now = DateTime.now();
    if (!force &&
        _lastCapture != null &&
        now.difference(_lastCapture!).inMilliseconds < 50) {
      return;
    }
    _capturing = true;
    _lastCapture = now;
    ui.Image? nextScene, nextFrost, nextIcons;
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final scene = widget.backdropKey!.currentContext?.findRenderObject();
      final surface = _surfaceKey.currentContext?.findRenderObject();
      final labels = _labelsKey.currentContext?.findRenderObject();
      if (scene is! DockBackdropBoundary ||
          surface is! RenderBox ||
          labels is! RenderRepaintBoundary) {
        return;
      }
      if (scene.debugNeedsPaint || labels.debugNeedsPaint) return;
      final rect = Rect.fromLTWH(
        -32,
        -40,
        surface.size.width + 64,
        AppDock.height + 80,
      );
      final sourceRect = MatrixUtils.transformRect(
        surface.getTransformTo(scene),
        rect,
      );
      final ratio = math.min(3.0, MediaQuery.devicePixelRatioOf(context));
      nextScene = await scene.capture(sourceRect, ratio);
      if (!mounted) return;
      nextFrost = await createDockFrost(nextScene, sigma: 10 * ratio);
      if (!mounted) return;
      nextIcons = await labels.toImage(pixelRatio: ratio);
      if (!mounted) return;
      final oldScene = _scene;
      final oldFrost = _frost;
      final oldIcons = _icons;
      setState(() {
        _scene = nextScene;
        _frost = nextFrost;
        _icons = nextIcons;
        _sceneRect = rect;
      });
      nextScene = nextFrost = nextIcons = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldScene?.dispose();
        oldFrost?.dispose();
        oldIcons?.dispose();
      });
    } catch (error) {
      debugPrint('Dock scene capture unavailable: $error');
    } finally {
      nextScene?.dispose();
      nextFrost?.dispose();
      nextIcons?.dispose();
      _capturing = false;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _glass?.dispose();
    _scene?.dispose();
    _frost?.dispose();
    _icons?.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || e.buttons != kPrimaryButton) return;
    _pointer = e.pointer;
    _lastPoint = e.localPosition;
    if (!_reduced) {
      setState(() => _motion.press(e.localPosition, timeStamp: e.timeStamp));
      _wake();
      unawaited(_captureScene(force: true));
    }
  }

  void _move(PointerMoveEvent e) {
    if (_pointer != e.pointer) return;
    _lastPoint = e.localPosition;
    if (_reduced) return;
    setState(() => _motion.move(e.localPosition, timeStamp: e.timeStamp));
    _wake();
  }

  void _end(PointerEvent e) {
    if (_pointer != e.pointer) return;
    _pointer = null;
    final choose = e is PointerUpEvent;
    final point = choose ? e.localPosition : _lastPoint!;
    int index;
    if (_reduced) {
      index = _motion.tabAt(point.dx);
      if (choose) setState(() => _motion.rest(index));
    } else {
      if (choose && point != _lastPoint) {
        _motion.move(point, timeStamp: e.timeStamp);
      }
      index = _motion.release(choose: choose);
      _wake();
    }
    if (choose && index != widget.currentIndex) widget.onTap(index);
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        safe.left + 14,
        22,
        safe.right + 14,
        safe.bottom + 22,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: LayoutBuilder(
            builder: (context, bounds) {
              _motion.layout(bounds.maxWidth);
              return Listener(
                key: const ValueKey('dock-input'),
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _end,
                onPointerCancel: _end,
                child: SizedBox(
                  width: bounds.maxWidth,
                  height: AppDock.height,
                  child: Transform.translate(
                    offset: _motion.translation,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(
                        _motion.scaleX,
                        _motion.scaleY,
                        1,
                      ),
                      child: SizedBox(
                        key: _surfaceKey,
                        child: _paintDock(context),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _paintDock(BuildContext context) {
    final dark = context.isDark;
    final lens = _motion.lens;
    final face = _motion.face;
    final tint = (dark ? const Color(0xFF17171A) : const Color(0xFFF7F7FA))
        .withValues(alpha: .70);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: SizedBox(
            key: const ValueKey('dock-bar'),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fromRect(
                  rect: face,
                  child: DecoratedBox(
                    key: const ValueKey('dock-bar-face'),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      shadows: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: dark ? .18 : .12,
                          ),
                          offset: const Offset(0, 8),
                          blurRadius: 41,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: ColoredBox(
                          color: tint,
                          child: CustomPaint(
                            painter: _GlassRim(dark: dark, strength: .8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned.fromRect(
          rect: _motion.selection,
          child: IgnorePointer(
            child: DecoratedBox(
              key: const ValueKey('dock-selection'),
              decoration: ShapeDecoration(
                color: Colors.black.withValues(
                  alpha: (dark ? .34 : .075) * (1 - _motion.opacity),
                ),
                shape: const StadiumBorder(),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(key: _labelsKey, child: _labels(context)),
        ),
        if (_motion.opacity > .001)
          Positioned.fromRect(
            rect: lens,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('dock-lens'),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  shadows: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: .1 * _motion.opacity,
                      ),
                      offset: Offset(0, 6 * _motion.opacity),
                      blurRadius: 12,
                      spreadRadius: -2,
                    ),
                  ],
                ),
                child: CustomPaint(
                  painter: _lensReady
                      ? _LensPainter(
                          shader: _glass!,
                          scene: _scene!,
                          frost: _frost!,
                          icons: _icons!,
                          sceneRect: _sceneRect,
                          lens: lens,
                          width: _motion.width,
                          amount: _motion.opacity,
                          face: face,
                          tint: tint,
                          lift: _motion.amount,
                          accent: context.palette.accent,
                        )
                      : _GlassRim(dark: dark, strength: _motion.opacity),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _labels(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        for (var i = 0; i < AppTabBar.items.length; i++)
          Expanded(
            child: Semantics(
              container: true,
              button: true,
              selected: i == widget.currentIndex,
              label: AppTabBar.items[i].label,
              excludeSemantics: true,
              onTap: () => widget.onTap(i),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 1,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 1,
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: CustomPaint(
                            painter: _DockIcon(i, _labelColor(context, i)),
                          ),
                        ),
                        Text(
                          AppTabBar.items[i].label,
                          maxLines: 1,
                          style: TextStyle(
                            color: _labelColor(context, i),
                            height: 1.2,
                            fontSize: 10,
                            fontWeight: i == widget.currentIndex
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
  // The lifted lens paints the accent through its own moving icon mask.
  // Outside it, the old tab returns to the ordinary colour until landing.
  Color _labelColor(BuildContext context, int i) =>
      i == widget.currentIndex && !(_lensReady && _motion.opacity >= .25)
      ? context.palette.accent
      : context.isDark
      ? const Color(0xFFC9C9CF)
      : const Color(0xFF55555C);
}

class _LensPainter extends CustomPainter {
  const _LensPainter({
    required this.shader,
    required this.scene,
    required this.frost,
    required this.icons,
    required this.sceneRect,
    required this.lens,
    required this.width,
    required this.amount,
    required this.face,
    required this.tint,
    required this.lift,
    required this.accent,
  });
  final ui.FragmentShader shader;
  final ui.Image scene;
  final ui.Image frost;
  final ui.Image icons;
  final Rect sceneRect;
  final Rect lens;
  final double width;
  final double amount;
  final Rect face;
  final Color tint;
  final double lift;
  final Color accent;
  @override
  void paint(Canvas canvas, Size size) {
    // The canvas and every uniform use logical coordinates relative to the
    // lens box. Image dimensions are normalized explicitly by sceneRect.
    var slot = 0;
    for (final value in <double>[
      sceneRect.left - lens.left,
      sceneRect.top - lens.top,
      sceneRect.width,
      sceneRect.height,
      -lens.left,
      -lens.top,
      width,
      AppDock.height,
      size.width / 2,
      size.height / 2,
      size.width,
      size.height,
      amount,
      lift,
      face.width,
      face.height,
      tint.r,
      tint.g,
      tint.b,
      tint.a,
      accent.r,
      accent.g,
      accent.b,
    ]) {
      shader.setFloat(slot++, value);
    }
    shader
      ..setImageSampler(0, scene)
      ..setImageSampler(1, icons)
      ..setImageSampler(2, frost);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_LensPainter oldDelegate) => true;
}

class _GlassRim extends CustomPainter {
  const _GlassRim({required this.dark, required this.strength});
  final bool dark;
  final double strength;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          // Dark glass needs a restrained rim on a plain page. Keep the
          // directional highlight subtle instead of carrying light-theme
          // white intensity across the entire left semicircle.
          colors: dark
              ? [
                  Colors.white.withValues(alpha: .12 * strength),
                  Colors.white.withValues(alpha: .09 * strength),
                  Colors.white.withValues(alpha: .08 * strength),
                ]
              : [
                  Colors.white.withValues(alpha: strength),
                  Colors.white.withValues(alpha: .12 * strength),
                  Colors.black.withValues(alpha: .16 * strength),
                ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassRim oldDelegate) =>
      dark != oldDelegate.dark || strength != oldDelegate.strength;
}

// A consistent 1.5px stroke in a 24-unit view box, as in the reference.
class _DockIcon extends CustomPainter {
  const _DockIcon(this.index, this.color);
  final int index;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    _draw(
      canvas,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  void _draw(Canvas canvas, Paint pen) {
    switch (index) {
      case 0:
        canvas.drawPath(
          Path()
            ..moveTo(3, 10)
            ..lineTo(12, 3)
            ..lineTo(21, 10)
            ..moveTo(5, 9)
            ..lineTo(5, 19)
            ..quadraticBezierTo(5, 21, 7, 21)
            ..lineTo(10, 21)
            ..lineTo(10, 14)
            ..lineTo(14, 14)
            ..lineTo(14, 21)
            ..lineTo(17, 21)
            ..quadraticBezierTo(19, 21, 19, 19)
            ..lineTo(19, 9),
          pen,
        );
      case 1:
        for (final x in [4.0, 14.0]) {
          for (final y in [4.0, 14.0]) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, 6, 6),
                const Radius.circular(1.5),
              ),
              pen,
            );
          }
        }
      case 2:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 3, 8, 18),
            const Radius.circular(2),
          ),
          pen,
        );
        canvas.drawLine(const Offset(2, 7), const Offset(10, 7), pen);
        canvas.drawLine(const Offset(5.75, 17), const Offset(6.25, 17), pen);
        canvas.save();
        canvas.translate(15, 12);
        canvas.rotate(-.22);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-3.5, -9, 7, 18),
            const Radius.circular(2),
          ),
          pen,
        );
        canvas.drawLine(const Offset(-3.5, -5), const Offset(3.5, -5), pen);
        canvas.drawLine(const Offset(-.25, 5), const Offset(.25, 5), pen);
        canvas.restore();
      case 3:
        canvas.drawCircle(const Offset(12, 7), 4, pen);
        canvas.drawPath(
          Path()
            ..moveTo(4, 21)
            ..cubicTo(4, 12, 20, 12, 20, 21),
          pen,
        );
    }
  }

  @override
  bool shouldRepaint(_DockIcon oldDelegate) =>
      index != oldDelegate.index || color != oldDelegate.color;
}
