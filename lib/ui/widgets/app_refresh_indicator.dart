import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_palette.dart';
import 'app_surface.dart';
import 'skeleton.dart';

/// 全站统一的下拉刷新反馈。仅负责手势/状态，不持有列表。
///
/// 使用约束：
/// - [origin] 通常为顶部悬浮胶囊底缘，胶囊从这里向下展开。
/// - [onRefresh] 必须返回真实刷新 Future；完成后立即收起。
class AppRefreshWrapper extends StatefulWidget {
  const AppRefreshWrapper({
    super.key,
    required this.onRefresh,
    required this.origin,
    required this.child,
    this.enabled = true,
  });

  final Future<void> Function() onRefresh;
  final double origin;
  final Widget child;
  final bool enabled;

  @override
  State<AppRefreshWrapper> createState() => _AppRefreshWrapperState();
}

class _AppRefreshWrapperState extends State<AppRefreshWrapper>
    with TickerProviderStateMixin {
  static const _threshold = 75.0;

  double _pull = 0;
  bool _refreshing = false;
  bool _armed = false;
  bool _hapticSent = false;
  late final AnimationController _refreshPulse;
  late final AnimationController _armedPulse;
  AnimationController? _collapse;
  double _collapseFrom = 0;

  @override
  void initState() {
    super.initState();
    _refreshPulse = AnimationController(
      vsync: this,
      duration: LoadingMotion.sweep,
    );
    _armedPulse = AnimationController(
      vsync: this,
      duration: LoadingMotion.fade,
    );
  }

  @override
  void dispose() {
    _refreshPulse.dispose();
    _armedPulse.dispose();
    _collapse?.dispose();
    super.dispose();
  }

  bool _onNotification(ScrollNotification notification) {
    if (_refreshing) return false;
    if (notification.metrics.axis != Axis.vertical || notification.depth != 0) {
      return false;
    }
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _collapse?.dispose();
      _collapse = null;
      _setPull(0);
    } else if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll < 0 &&
        notification.metrics.pixels <= 0) {
      _setPull(_pull - notification.overscroll);
    } else if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) {
        _setPull(-notification.metrics.pixels);
      } else {
        // 弹性滚动在回弹结束才发 ScrollEnd，用松手前的距离判定刷新。
        _release();
      }
    } else if (notification is ScrollEndNotification) {
      _release();
    }
    return false;
  }

  void _setPull(double value) {
    final next = value.clamp(0.0, 130.0);
    if ((next - _pull).abs() < 0.01) return;
    final wasArmed = _armed;
    setState(() => _pull = next);
    if (next >= _threshold && !wasArmed) {
      _armed = true;
      if (!_hapticSent) {
        _hapticSent = true;
        HapticFeedback.mediumImpact();
      }
      if (!LoadingMotion.reduced(context)) _armedPulse.forward(from: 0);
    } else if (next < 60) {
      _armed = false;
      _hapticSent = false;
    }
  }

  void _release() {
    if (_pull == 0 || _collapse != null) return;
    if (_armed) {
      _startRefresh();
    } else {
      _collapseToZero();
    }
  }

  Future<void> _startRefresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _pull = _threshold + 10;
    });
    if (!LoadingMotion.reduced(context)) _refreshPulse.repeat();
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        _refreshPulse.stop();
        _collapseToZero();
      }
    }
  }

  void _collapseToZero() {
    _collapse?.dispose();
    _collapseFrom = _pull;
    if (_collapseFrom <= 0.5 || LoadingMotion.reduced(context)) {
      _clearIndicator();
      return;
    }
    final controller = AnimationController(
      vsync: this,
      duration: LoadingMotion.fade,
    );
    _collapse = controller;
    controller.addListener(() {
      if (!mounted) return;
      setState(
        () => _pull =
            _collapseFrom *
            (1 - LoadingMotion.curve.transform(controller.value)),
      );
    });
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        _clearIndicator();
      }
    });
    controller.forward();
  }

  void _clearIndicator() {
    _collapse?.dispose();
    _collapse = null;
    _refreshPulse.stop();
    _armedPulse.stop();
    if (!mounted) return;
    setState(() {
      _pull = 0;
      _refreshing = false;
      _armed = false;
      _hapticSent = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final palette = context.palette;
    final progress = (_pull / _threshold).clamp(0.0, 1.0);
    // 状态机回到 idle 且偏移归零后，整个指示器不再进入渲染树。
    final showIndicator = _pull > 0.5 || _refreshing;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onNotification,
          child: widget.child,
        ),
        if (showIndicator)
          Positioned(
            top: widget.origin,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _armedPulse,
                builder: (context, child) {
                  final bounce = _armed
                      ? 1 + 0.06 * math.sin(_armedPulse.value * math.pi)
                      : 1.0;
                  return Opacity(
                    opacity: progress,
                    child: Transform.scale(
                      scale: (.85 + .15 * progress) * bounce,
                      child: child,
                    ),
                  );
                },
                child: Center(
                  child: _RefreshCapsule(
                    progress: progress,
                    armed: _armed,
                    refreshing: _refreshing,
                    pulse: _refreshPulse,
                    palette: palette,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _RefreshCapsule extends StatelessWidget {
  const _RefreshCapsule({
    required this.progress,
    required this.armed,
    required this.refreshing,
    required this.pulse,
    required this.palette,
  });

  final double progress;
  final bool armed;
  final bool refreshing;
  final AnimationController pulse;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final accent = palette.accentText;
    return SizedBox(
      width: 176,
      height: 36,
      child: FloatingSurface(
        borderRadius: 18,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: pulse,
                builder: (context, child) {
                  final t = Curves.easeInOutSine.transform(pulse.value);
                  if (refreshing) {
                    return Transform.rotate(
                      angle: t * math.pi * 2,
                      child: Transform.scale(
                        scale: 1 + 0.06 * math.sin(t * math.pi),
                        child: child!,
                      ),
                    );
                  }
                  return child!;
                },
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          value: armed || refreshing ? 1 : progress,
                          strokeWidth: 2,
                          color: accent,
                          backgroundColor: palette.surfaceMuted,
                        ),
                      ),
                      Icon(
                        armed ? Icons.auto_stories_rounded : Icons.menu_book,
                        size: 10,
                        color: armed
                            ? accent
                            : palette.textSecondary.withValues(alpha: 0.75),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Text(
                refreshing
                    ? '正在刷新'
                    : armed
                    ? '松开立即刷新'
                    : '继续下拉刷新',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: armed || refreshing
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: armed || refreshing ? accent : palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
