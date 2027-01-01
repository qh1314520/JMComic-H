import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/category_taxonomy.dart';
import '../../data/repositories/category_taxonomy_repository.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/pressable.dart';
import 'category_feed_controller.dart';

class AllCategoriesScreen extends ConsumerWidget {
  const AllCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final active = GoRouterState.of(context).extra;
    final current = active is CategoryTarget ? active : null;
    final async = ref.watch(categoryTaxonomyProvider);
    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: palette.canvas,
      body: Stack(
        children: [
          async.when(
            data: (taxonomy) => CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(height: topInset + AppHeader.contentStart),
                ),
                ..._groups(context, taxonomy, current),
                const SliverToBoxAdapter(child: SizedBox(height: 36)),
              ],
            ),
            loading: () => const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (error, _) => const EmptyState(
              icon: Icons.category_outlined,
              title: '分类加载失败',
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AppBackHeader(title: '全部分类', onBack: () => context.pop()),
          ),
        ],
      ),
    );
  }

  List<Widget> _groups(
    BuildContext context,
    JmTaxonomy taxonomy,
    CategoryTarget? current,
  ) {
    final groups = <(String, List<CategoryTarget>)>[];
    // 主类型由分类页快捷栏承载。用稳定的 slug 兼容简繁体分类名。
    const hidden = {'doujin', 'single', 'short', 'another', 'hanman', 'meiman'};
    for (final category in taxonomy.categories) {
      if (category.subCategories.isEmpty ||
          hidden.contains(category.slug.trim().toLowerCase())) {
        continue;
      }
      groups.add((
        category.name,
        [
          for (final sub in category.subCategories)
            CategoryTarget(
              label: sub.name,
              category: sub.slug,
              key: 'sub:${category.id}:${sub.cid}',
            ),
        ],
      ));
    }
    for (final block in taxonomy.blocks) {
      if (block.tags.isEmpty) continue;
      groups.add((
        block.title,
        [
          for (final tag in block.tags)
            CategoryTarget(label: tag, query: '+$tag', key: 'tag:$tag'),
        ],
      ));
    }

    final widgets = <Widget>[];
    for (final group in groups) {
      widgets.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Text(
              group.$1,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: context.palette.textPrimary,
              ),
            ),
          ),
        ),
      );
      widgets.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisExtent: 47,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final target = group.$2[index];
              return _CategoryCard(
                label: target.label,
                selected:
                    current != null &&
                    (current.key == target.key ||
                        (current.category == target.category &&
                            current.query == target.query)),
                onTap: () => context.pop(target),
              );
            }, childCount: group.$2.length),
          ),
        ),
      );
    }
    return widgets;
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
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
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: surfaceDecoration(context, 14, selected: selected),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? palette.onAccent : palette.textPrimary,
          ),
        ),
      ),
    );
  }
}
