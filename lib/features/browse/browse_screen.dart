import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/jm_constants.dart';
import '../../core/models/category_taxonomy.dart';
import '../../data/repositories/category_taxonomy_repository.dart';
import '../../ui/theme/app_motion.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/pressable.dart';
import '../home/home_controller.dart';
import '../search/global_search_overlay.dart';
import '../search/search_history_store.dart';
import 'browse_feed_view.dart';
import 'category_feed_controller.dart';

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key});

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  CategoryTarget _target = latestFeedQuery.target;
  CategorySort _sort = CategorySort.latest;

  CategoryFeedQuery get _feedQuery =>
      !_target.isSearch &&
          _target.category == '0' &&
          _sort == CategorySort.latest
      ? latestFeedQuery
      : CategoryFeedQuery(target: _target, sort: _sort);

  @override
  void initState() {
    super.initState();
    Future<void>(() {
      if (mounted) {
        ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
      }
    });
  }

  void _enterSearch() {
    ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
    openGlobalSearch(ref);
  }

  bool _onScroll(ScrollNotification notification) {
    // A paginated edge can move during a fling. Wait for ScrollEnd before
    // showing the bars so a new page cannot immediately hide them again.
    ref
        .read(homeChromeVisibleProvider.notifier)
        .handleScroll(notification, revealAtBottom: false);
    return false;
  }

  Future<void> _openAllCategories() async {
    final result = await context.push<CategoryTarget>(
      '/categories/all',
      extra: _target,
    );
    if (result != null && mounted) {
      setState(() => _target = result);
      if (result.query case final query?) {
        ref.read(searchHistoryProvider.notifier).add(query);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Scaffold(
      backgroundColor: palette.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: BrowseFeedView(
                query: _feedQuery,
                headerHeight: AppHeader.extent + 2 * _FilterRow.extent(context),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ScrollChrome(
              child: AppHeader(
                below: _filters(context),
                child: AppLargeTitle(
                  title: '分类',
                  actions: [
                    IconButton(
                      onPressed: _enterSearch,
                      tooltip: '搜索',
                      icon: const Icon(Icons.search_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters(BuildContext context) {
    final taxonomy = ref.watch(categoryTaxonomyProvider).value;
    final categories = <(String, String)>[
      ('all', '全部'),
      for (final c in taxonomy?.categories ?? const <TaxonomyCategory>[])
        if (!c.isAll) (c.slug, c.name),
    ];
    if (categories.length == 1) {
      for (final c in JmCategory.all) {
        categories.add((c.slug, c.label));
      }
    }
    final isMainActive = categories.any(
      (c) =>
          (_target.category ?? '0') == (c.$1 == 'all' ? '0' : c.$1) &&
          _target.query == null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        children: [
          _FilterRow(
            label: '类型',
            trailing: _MoreButton(onTap: _openAllCategories),
            children: [
              if (!isMainActive)
                _FilterPill(label: _target.label, selected: true, onTap: () {}),
              for (final c in categories)
                _FilterPill(
                  label: c.$2,
                  selected:
                      (_target.category ?? '0') ==
                          (c.$1 == 'all' ? '0' : c.$1) &&
                      _target.query == null,
                  onTap: () => setState(
                    () => _target = CategoryTarget(
                      label: c.$2,
                      category: c.$1 == 'all' ? '0' : c.$1,
                      key: 'cat:${c.$1}',
                    ),
                  ),
                ),
            ],
          ),
          _FilterRow(
            label: '排序',
            children: [
              for (final sort in CategorySort.values)
                _FilterPill(
                  label: sort.label,
                  selected: _sort == sort,
                  onTap: () => setState(() => _sort = sort),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  static double extent(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(13) * 1.4 + 16).clamp(
        48.0,
        double.infinity,
      );
  const _FilterRow({
    required this.label,
    required this.children,
    this.trailing,
  });

  final String label;
  final List<_FilterPill> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      height: extent(context),
      child: Row(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 34),
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ),
          Expanded(child: LayoutBuilder(builder: _layoutPills)),
          ?trailing,
        ],
      ),
    );
  }

  // Reserve the trailing action first. Distribute spare width across whole
  // labels so the initial viewport never ends in the middle of a word.
  Widget _layoutPills(BuildContext context, BoxConstraints constraints) {
    const gap = 6.0;
    final width = constraints.maxWidth;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    final widths = <double>[];
    var used = 0.0;
    for (final pill in children) {
      painter.text = TextSpan(
        text: pill.label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      );
      painter.layout();
      final minimum = (painter.width.ceilToDouble() + 16).clamp(
        48.0,
        width < 48 ? 48.0 : width,
      );
      final next = used + (widths.isEmpty ? 0 : gap) + minimum;
      if (next > width) break;
      widths.add(minimum);
      used = next;
    }
    painter.dispose();
    final extra = widths.isEmpty
        ? 0.0
        : ((width - used) / widths.length).clamp(0.0, 22.0);
    return ListView.separated(
      key: PageStorageKey('filter-$label'),
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(width: gap),
      itemBuilder: (_, i) => SizedBox(
        width: i < widths.length ? widths[i] + extra : null,
        child: children[i],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: AppMotion.time(context, AppMotion.release),
          curve: AppMotion.curve,
          constraints: const BoxConstraints(minWidth: 48),
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? palette.accent
                : palette.surfaceMuted.withValues(alpha: .62),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? palette.onAccent : palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(left: 7),
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '更多',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.accentText,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 15,
                color: palette.accentText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
