import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../theme/app_palette.dart';

/// 保持路由树挂载，首页加载不依赖动画或签到的完成时间。
class LaunchReveal extends StatefulWidget {
  const LaunchReveal({
    super.key,
    required this.child,
    this.themeMode = ThemeMode.system,
  });

  final Widget child;
  final ThemeMode themeMode;

  static const _icon = AssetImage('assets/profile/launch_book.png');

  /// 与本地数据库并行解码，避免原生启动图切换到空白的 Flutter 首帧。
  static Future<void> warmUpIcon() async {
    final stream = _icon.resolve(ImageConfiguration.empty);
    final ready = Completer<void>();
    final listener = ImageStreamListener(
      (image, _) {
        image.dispose();
        if (!ready.isCompleted) ready.complete();
      },
      onError: (_, _) {
        if (!ready.isCompleted) ready.complete();
      },
    );
    stream.addListener(listener);
    try {
      await ready.future.timeout(
        const Duration(milliseconds: 250),
        onTimeout: () {},
      );
    } finally {
      stream.removeListener(listener);
    }
  }

  @override
  State<LaunchReveal> createState() => _LaunchRevealState();
}

class _LaunchRevealState extends State<LaunchReveal>
    with SingleTickerProviderStateMixin {
  static const _channel = MethodChannel('app.jmcomic.jmcomic_h/launch');

  Future<void> _native(String method, [String? argument]) async {
    try {
      await _channel.invokeMethod<void>(method, argument);
    } on MissingPluginException {
      // 独立 Flutter 容器可直接播放。
    } on PlatformException {
      // 系统启动屏定制不可用时，保留应用内动画。
    }
  }

  late final _motion =
      AnimationController(
        vsync: this,
        animationBehavior: AnimationBehavior.preserve,
        duration: AppMotion.launch,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Platform.isAndroid) {
        await _native('waitForExit');
        if (mounted) unawaited(_native('setTheme', widget.themeMode.name));
      }
      if (!mounted || _finished) return;
      if (AppMotion.reduced(context)) {
        _finish();
        return;
      }
      _motion.forward();
    });
  }

  @override
  void didUpdateWidget(LaunchReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (Platform.isAndroid && oldWidget.themeMode != widget.themeMode) {
      unawaited(_native('setTheme', widget.themeMode.name));
    }
  }

  void _finish() {
    _motion.stop();
    setState(() => _finished = true);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (!_finished)
          ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _finish,
              child: FadeTransition(
                opacity: _motion
                    .drive(
                      CurveTween(
                        curve: const Interval(.80, 1, curve: Curves.easeInOut),
                      ),
                    )
                    .drive(Tween(begin: 1.0, end: 0.0)),
                child: _LaunchScene(motion: _motion),
              ),
            ),
          ),
      ],
    );
  }
}

/// 中央书页展开为标题栏，再对齐首页 42dp 顶栏。
class _LaunchScene extends StatelessWidget {
  const _LaunchScene({required this.motion});
  final Animation<double> motion;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduced = AppMotion.reduced(context);
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top + 4;
    final width = math.min(244.0, size.width - 32);
    return ColoredBox(
      color: palette.canvas,
      child: AnimatedBuilder(
        animation: motion,
        child: const Image(
          key: ValueKey('launch-book'),
          image: LaunchReveal._icon,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
        builder: (context, book) {
          final t = motion.value;
          final open = reduced
              ? 1.0
              : const Interval(0, .44, curve: AppMotion.curve).transform(t);
          final text = reduced
              ? 1.0
              : const Interval(.12, .43, curve: Curves.easeOut).transform(t);
          final dock = reduced
              ? 0.0
              : const Interval(.54, .94, curve: AppMotion.settle).transform(t);
          final barWidth =
              86 + (width - 86) * open + (size.width - 20 - width) * dock;
          final barHeight = 86 - 10 * open - 36 * dock;
          final y = (size.height - barHeight) / 2 * (1 - dock) + top * dock;
          final iconSize = (86 - 27 * open) * (1 - dock);
          final radius = BorderRadius.circular(barHeight / 2);
          return Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                top: y,
                width: barWidth,
                height: barHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: radius,
                    border: Border.all(color: palette.border, width: .6),
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: Stack(
                      children: [
                        if (iconSize > 0)
                          Positioned(
                            left: open * 12,
                            top: (barHeight - iconSize) / 2,
                            width: iconSize,
                            height: iconSize,
                            child: book!,
                          ),
                        Positioned(
                          left: 78 - 68 * dock,
                          right: 12,
                          top: 0,
                          bottom: 0,
                          child: Opacity(
                            opacity: text,
                            child: FittedBox(
                              alignment: Alignment.centerLeft,
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'JMComic-H',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      fontSize: 25 - 3 * dock,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -.5,
                                      color: palette.textPrimary,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
