import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../browse/category_feed_controller.dart';

// 两个入口共享数据与分页锁，滚动位置仍由各自的列表保存。
final homeFeedProvider = categoryFeedProvider(latestFeedQuery);

/// 首页/搜索结果的悬浮栏可见性；AppShell 用它同步底部悬浮导航。
final homeChromeVisibleProvider = NotifierProvider<HomeChromeVisibility, bool>(
  HomeChromeVisibility.new,
);

class HomeChromeVisibility extends Notifier<bool> {
  Timer? _timer;

  @override
  bool build() {
    ref.onDispose(() => _timer?.cancel());
    return true;
  }

  void setVisible(bool value) {
    _timer?.cancel();
    if (state != value) state = value;
  }

  /// Global chrome choreography:
  /// - hide on forward movement, reveal immediately on reverse;
  /// - top/bottom edge reveals immediately;
  /// - after inertia settles, reveal once after 150ms.
  void handleScroll(
    ScrollNotification notification, {
    bool revealAtBottom = true,
  }) {
    if (notification.metrics.axis != Axis.vertical) return;
    final metrics = notification.metrics;
    if (!metrics.hasContentDimensions) return;
    final atTop = metrics.pixels <= metrics.minScrollExtent + 4;
    final atBottom = metrics.pixels >= metrics.maxScrollExtent - 4;
    final notScrollable =
        metrics.maxScrollExtent <= metrics.minScrollExtent + 1;
    if (atTop || (atBottom && revealAtBottom) || notScrollable) {
      setVisible(true);
      return;
    }
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta != 0) setVisible(delta < 0);
    } else if (notification is ScrollEndNotification) {
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 150), () {
        state = true;
      });
    }
  }
}

/// Move only the controls so the grid stays outside the visibility subscription.
class ScrollChrome extends ConsumerWidget {
  const ScrollChrome({super.key, required this.child, this.bottom = false});

  final Widget child;
  final bool bottom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(homeChromeVisibleProvider);
    final controls = IgnorePointer(
      ignoring: !visible,
      child: TweenAnimationBuilder<double>(
        duration:
            MediaQuery.disableAnimationsOf(context) ||
                MediaQuery.reduceMotionOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        tween: Tween(end: visible ? 0.0 : 1.0),
        curve: Curves.easeOutCubic,
        builder: (context, progress, bar) => FractionalTranslation(
          translation: Offset(0, (bottom ? 1.4 : -1.4) * progress),
          child: Offstage(offstage: progress == 1, child: bar),
        ),
        child: child,
      ),
    );
    // Keep system icons legible even when the bars have slid off screen.
    final safe = MediaQuery.paddingOf(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        controls,
        Positioned(
          left: 0,
          right: 0,
          top: bottom ? null : 0,
          bottom: bottom ? 0 : null,
          height: bottom ? safe.bottom : safe.top,
          child: IgnorePointer(
            child: ColoredBox(color: context.palette.canvas),
          ),
        ),
      ],
    );
  }
}
