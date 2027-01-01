import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/paged.dart';
import '../../providers/repositories.dart';
import '../theme/app_palette.dart';
import 'app_surface.dart';
import 'skeleton.dart';

/// 只有确实发起了请求才显示进度。失败时保留原列表，并由用户决定何时重试。
class PageFooter extends ConsumerWidget {
  const PageFooter({super.key, required this.progress, required this.onLoad});

  final PageProgress progress;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Center(
        child: switch (progress) {
          PageProgress.loading => TweenAnimationBuilder<double>(
            tween: Tween(
              begin: LoadingMotion.reduced(context) ? 1.0 : 0.0,
              end: 1,
            ),
            duration: LoadingMotion.time(context, LoadingMotion.fade),
            curve: LoadingMotion.curve,
            builder: (context, t, child) => Opacity(opacity: t, child: child),
            child: AppSurface(
              borderRadius: 19,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.accentText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '加载中…',
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: context.accentText),
                  ),
                ],
              ),
            ),
          ),
          PageProgress.failed => TextButton.icon(
            onPressed: () {
              ref.read(coverRetryProvider.notifier).retry();
              onLoad();
            },
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('下一页加载失败，重试'),
          ),
          PageProgress.idle => TextButton(
            onPressed: onLoad,
            child: const Text('继续加载'),
          ),
        },
      ),
    );
  }
}
