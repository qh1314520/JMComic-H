import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/models/home_section.dart';
import '../../core/models/paged.dart';
import '../../core/utils/format.dart';
import '../../providers/repositories.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/album_grid.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/page_footer.dart';
import '../../ui/widgets/skeleton.dart';

class SectionScreen extends ConsumerStatefulWidget {
  const SectionScreen({super.key, required this.section});

  final HomeSection? section;

  @override
  ConsumerState<SectionScreen> createState() => _SectionScreenState();
}

class _SectionScreenState extends ConsumerState<SectionScreen> {
  final ScrollController _scrollController = ScrollController();
  final List<AlbumSummary> _items = [];
  int _page = 1;
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_error == null && _scrollController.position.extentAfter < 600) {
      _loadMore();
    }
  }

  Future<void> _load({required bool reset}) async {
    final section = widget.section;
    if (section == null) return;
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await ref
          .read(discoveryRepositoryProvider)
          .sectionPage(section, reset ? 1 : _page + 1);
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _error = null;
        AlbumSummary.appendUnique(_items, result.items);
        _page = result.page;
        _total = result.total > 0 ? result.total : _total;
        _hasMore = result.hasMore && result.items.isNotEmpty;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    await _load(reset: false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final section = widget.section;
    final title = section == null ? '推荐' : cleanSectionTitle(section.title);
    return Scaffold(
      backgroundColor: palette.canvas,
      body: Stack(
        fit: StackFit.expand,
        children: [
          CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height:
                      MediaQuery.paddingOf(context).top +
                      AppHeader.contentStart,
                ),
              ),
              if (_total > 0)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Text(
                      '${formatCount(_total)} 部',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: palette.textTertiary),
                    ),
                  ),
                ),
              if (section == null)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.auto_stories_rounded,
                    title: '栏目不存在',
                  ),
                )
              else if (_loading)
                const GridSkeletonSliver(
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 20,
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 28),
                )
              else if (_error != null && _items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorView(
                    message: friendlyError(_error!),
                    onRetry: () => _load(reset: true),
                  ),
                )
              else if (_items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.auto_stories_rounded,
                    title: '暂无内容',
                  ),
                )
              else ...[
                AlbumGridSliver(
                  albums: _items,
                  onTap: (album) =>
                      context.push('/comic/${album.id}', extra: album),
                ),
                if (_hasMore)
                  SliverToBoxAdapter(
                    child: PageFooter(
                      progress: _loadingMore
                          ? PageProgress.loading
                          : _error != null
                          ? PageProgress.failed
                          : PageProgress.idle,
                      onLoad: _loadMore,
                    ),
                  ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 90)),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AppBackHeader(
              title: title,
              onBack: () => Navigator.of(context).maybePop(),
            ),
          ),
        ],
      ),
    );
  }
}
