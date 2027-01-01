import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/models/paged.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/album_grid.dart';
import '../../ui/widgets/page_footer.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/app_dropdown.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/app_refresh_indicator.dart';
import '../../ui/widgets/skeleton.dart';
import 'weekly_controller.dart';

class WeeklyScreen extends ConsumerStatefulWidget {
  const WeeklyScreen({super.key});

  @override
  ConsumerState<WeeklyScreen> createState() => _WeeklyScreenState();
}

class _WeeklyScreenState extends ConsumerState<WeeklyScreen> {
  bool _issuesOpen = false;

  Future<void> _showIssues(
    WeeklyController controller,
    Map<String, String> issues,
  ) async {
    if (_issuesOpen) return;
    setState(() => _issuesOpen = true);
    String? id;
    try {
      id = await showAppDropdown<String>(
        context,
        title: '切换期数',
        width:
            152 +
            (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(0, 14) * 5,
        visibleRows: 4,
        selected: controller.issue,
        options: issues,
      );
    } finally {
      if (mounted) setState(() => _issuesOpen = false);
    }
    if (mounted && id != null && id != controller.issue) {
      await controller.refresh(issueId: id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final feed = ref.watch(weeklyProvider);
    final controller = ref.read(weeklyProvider.notifier);
    final issues = controller.index?.issues;
    final topInset = MediaQuery.paddingOf(context).top;
    const columns = 3;

    return Scaffold(
      backgroundColor: palette.canvas,
      body: Stack(
        children: [
          AppRefreshWrapper(
            origin: topInset + AppHeader.extent,
            enabled: feed.hasValue,
            onRefresh: () async {
              final ok = await controller.refresh();
              if (!ok && context.mounted) {
                showAppToast(context, '刷新失败，已保留原列表');
              }
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (feed.value?.canAutoLoad == true &&
                    notification.metrics.extentAfter < 700) {
                  ref.read(weeklyProvider.notifier).loadMore();
                }
                return false;
              },
              child: CustomScrollView(
                key: ValueKey(controller.issue),
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(
                    child: SizedBox(height: topInset + AppHeader.contentStart),
                  ),
                  ...feed.when(
                    data: (page) => _grid(context, page, columns),
                    loading: () => [
                      GridSkeletonSliver(
                        crossAxisCount: columns,
                        childAspectRatio: 0.53,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      ),
                    ],
                    error: (error, _) => [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: ErrorView(
                          message: friendlyError(error),
                          onRetry: () => ref.invalidate(weeklyProvider),
                        ),
                      ),
                    ],
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AppHeader(
              inset: 4,
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    tooltip: '返回',
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '每周必看',
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (issues != null)
                    TextButton(
                      onPressed: feed.isLoading
                          ? null
                          : () => _showIssues(controller, issues),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.textPrimary,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(issues[controller.issue] ?? '期数'),
                          Icon(
                            _issuesOpen
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _grid(
    BuildContext context,
    PagedAlbums<AlbumSummary> page,
    int columns,
  ) {
    if (page.items.isEmpty && !page.hasMore) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(icon: Icons.calendar_month_rounded, title: '暂无内容'),
        ),
      ];
    }
    return [
      AlbumGridSliver(
        albums: page.items,
        crossAxisCount: columns,
        childAspectRatio: 0.53,
        crossAxisSpacing: 9,
        mainAxisSpacing: 14,
        titleSize: 12.5,
        authorSize: 10.5,
        coverCacheWidth: 150,
        radius: 11,
        showBorder: false,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        onTap: (album) => context.push('/comic/${album.id}', extra: album),
      ),
      if (page.hasMore)
        SliverToBoxAdapter(
          child: PageFooter(
            progress: page.progress,
            onLoad: () => ref.read(weeklyProvider.notifier).loadMore(),
          ),
        ),
    ];
  }
}
