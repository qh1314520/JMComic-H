import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/models/paged.dart';
import '../../ui/widgets/album_grid.dart';
import '../../ui/widgets/app_dock.dart';
import '../../ui/widgets/app_refresh_indicator.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/page_footer.dart';
import '../../ui/widgets/skeleton.dart';
import '../home/home_controller.dart';
import 'category_feed_controller.dart';

/// Both tabs share the feed and pagination, but own their scroll positions.
class BrowseFeedView extends ConsumerWidget {
  const BrowseFeedView({
    super.key,
    required this.headerHeight,
    this.query = latestFeedQuery,
  });

  final double headerHeight;
  final CategoryFeedQuery query;

  static const columns = 3;
  static const gridPadding = EdgeInsets.fromLTRB(16, 0, 16, 12);
  static const gap = 9.0;
  static const rowGap = 12.0;
  static const titleSize = 13.0;
  static const authorSize = 11.5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = query == latestFeedQuery
        ? homeFeedProvider
        : categoryFeedProvider(query);

    // The footer watches progress separately. Starting a page request must
    // not rebuild the existing cells or remeasure the filter pills.
    final (items, hasMore, loading, error) = ref.watch(
      provider.select(
        (feed) => (
          feed.value?.items,
          feed.value?.hasMore ?? false,
          feed.isLoading,
          feed.error,
        ),
      ),
    );
    final topInset = MediaQuery.paddingOf(context).top + headerHeight;
    final bottomInset =
        MediaQuery.paddingOf(context).bottom + AppDock.clearanceFor(context);
    final scaler = MediaQuery.textScalerOf(context);
    final captionHeight =
        12 + 2 * scaler.scale(titleSize) * 1.3 + scaler.scale(authorSize) * 1.2;
    return SafeArea(
      top: false,
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width =
              (constraints.maxWidth -
                  gridPadding.horizontal -
                  (columns - 1) * gap) /
              columns;
          final extent = width * 4 / 3 + captionHeight;
          return AppRefreshWrapper(
            origin: topInset,
            enabled: items != null,
            onRefresh: () async {
              final ok = await ref.read(provider.notifier).refresh();
              if (!ok && context.mounted) {
                showAppToast(context, '刷新失败，已保留原列表');
              }
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                final metrics = notification.metrics;
                if (notification is ScrollUpdateNotification &&
                    notification.depth == 0 &&
                    metrics.axis == Axis.vertical &&
                    (notification.scrollDelta ?? 0) > 0 &&
                    metrics.extentAfter < metrics.viewportDimension * 2.25 &&
                    ref.read(provider).value?.canAutoLoad == true) {
                  ref.read(provider.notifier).loadMore();
                }
                return false;
              },
              child: CustomScrollView(
                key: ValueKey(query),
                // Keep recently scrolled rows mounted across direction changes.
                // The cover queue still gives on-screen cards priority.
                scrollCacheExtent: const ScrollCacheExtent.viewport(.75),
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(child: SizedBox(height: topInset + 8)),
                  if (loading && items == null)
                    GridSkeletonSliver(
                      crossAxisCount: columns,
                      mainAxisExtent: extent,
                      crossAxisSpacing: gap,
                      mainAxisSpacing: rowGap,
                      padding: gridPadding,
                    )
                  else if (error != null && items == null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: ErrorView(
                        message: friendlyError(error),
                        onRetry: () => ref.invalidate(provider),
                      ),
                    )
                  else if (items != null)
                    AlbumGridSliver(
                      albums: items,
                      emptySliver: hasMore
                          ? null
                          : SliverFillRemaining(
                              hasScrollBody: false,
                              child: EmptyState(
                                icon: Icons.filter_alt_off_rounded,
                                title: items.isNotEmpty
                                    ? '当前内容已被关键词屏蔽'
                                    : query == latestFeedQuery
                                    ? '暂无内容'
                                    : '这个分类暂时没有内容',
                              ),
                            ),
                      crossAxisCount: columns,
                      mainAxisExtent: extent,
                      crossAxisSpacing: gap,
                      mainAxisSpacing: rowGap,
                      titleSize: titleSize,
                      authorSize: authorSize,
                      radius: 11,
                      coverCacheWidth: width.ceilToDouble().clamp(1.0, 150.0),
                      showBorder: false,
                      padding: gridPadding,
                      onTap: (album) =>
                          context.push('/comic/${album.id}', extra: album),
                    ),
                  if (hasMore)
                    SliverToBoxAdapter(
                      child: Consumer(
                        builder: (context, ref, _) => PageFooter(
                          progress: ref.watch(
                            provider.select(
                              (feed) =>
                                  feed.value?.progress ?? PageProgress.idle,
                            ),
                          ),
                          onLoad: () => ref.read(provider.notifier).loadMore(),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
