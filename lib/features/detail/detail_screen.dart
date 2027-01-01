import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/models/reader_document.dart';
import '../../core/utils/format.dart';
import '../../data/local/history_entry.dart';
import '../../data/repositories/account_repository.dart';
import '../../features/download/download_manager.dart';
import '../../providers/library_providers.dart';
import '../../providers/repositories.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_chips.dart';
import '../../ui/widgets/app_sheet.dart';
import '../search/saved_search.dart';
import '../settings/account_controller.dart';
import '../settings/rule_book.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/chapter_list.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/segmented_control.dart';
import '../../ui/widgets/app_dropdown.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/smart_cover.dart';
import 'album_comments.dart';
import 'favorite_taps.dart';
import 'reading_icon.dart';

double _coverWidth(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * .30).clamp(88.0, 116.0);

class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key, required this.albumId, this.preview});

  final String albumId;
  final AlbumSummary? preview;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  bool _submitting = false;
  Future<void> _like(String id) async {
    if (_submitting) return;
    if (ref.read(accountProvider).value == null) {
      _snack('请先在“我的”登录');
      return;
    }
    setState(() => _submitting = true);
    final repo = ref.read(accountRepositoryProvider);
    try {
      await repo.likeAlbum(id);
      if (mounted) _snack('已提交喜欢');
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  final ScrollController _scrollController = ScrollController();
  bool _collapsedTitle = false;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    final collapsed =
        _scrollController.hasClients && _scrollController.offset > 64;
    if (collapsed != _collapsedTitle) {
      setState(() => _collapsedTitle = collapsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(albumDetailProvider(widget.albumId));
    final history = ref.watch(
      albumHistoryProvider(async.value?.id ?? widget.albumId),
    );
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.canvas,
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: LoadingMotion.reduced(context)
                ? Duration.zero
                : LoadingMotion.fade,
            switchInCurve: LoadingMotion.curve,
            switchOutCurve: LoadingMotion.curve,
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [
                for (final old in previous)
                  ExcludeSemantics(child: IgnorePointer(child: old)),
                ?current,
              ],
            ),
            child: async.when(
              data: (detail) => _buildDetail(detail, history.asData?.value),
              loading: () => _DetailSkeleton(preview: widget.preview),
              error: (error, _) => _DetailSkeleton(
                preview: widget.preview,
                error: error is JmNetworkException
                    ? '详情加载失败，请检查网络后重试'
                    : friendlyError(error),
                onRetry: () =>
                    ref.invalidate(albumDetailProvider(widget.albumId)),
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
                    tooltip: '返回',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: LoadingMotion.reduced(context)
                          ? Duration.zero
                          : LoadingMotion.fade,
                      switchInCurve: LoadingMotion.curve,
                      switchOutCurve: LoadingMotion.curve,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [...previous, ?current],
                      ),
                      child: Text(
                        _collapsedTitle && async.hasValue
                            ? async.requireValue.title
                            : '漫画详情',
                        key: ValueKey(_collapsedTitle),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  if (async.isLoading)
                    Padding(
                      padding: const EdgeInsets.only(right: 17),
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.accentText,
                          semanticsLabel: '正在加载详情',
                        ),
                      ),
                    )
                  else if (async.hasValue)
                    IconButton(
                      tooltip: '账号操作',
                      icon: const Icon(Icons.more_horiz_rounded),
                      onPressed: _submitting
                          ? null
                          : () async {
                              final action = await showAppDropdown<String>(
                                context,
                                options: const {
                                  'like': '喜欢作品',
                                  'manage': '关注与屏蔽',
                                },
                                selected: null,
                                width: 154,
                              );
                              if (mounted && action == 'manage') {
                                await _manage(async.requireValue);
                              }
                              if (mounted && action == 'like') {
                                await _like(widget.albumId);
                              }
                            },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetail(AlbumDetail detail, HistoryEntry? history) {
    final uid = ref.watch(accountProvider.select((value) => value.value?.id));
    final stored =
        ref.watch(isFavoriteProvider(detail.id)).asData?.value ?? false;
    final favorite =
        ref.watch(favoriteTapsProvider((albumId: detail.id, uid: uid))) ??
        stored;
    final chapters = detail.chapters.isEmpty
        ? <AlbumChapter>[AlbumChapter(id: detail.id, name: '第 1 话', sort: 1)]
        : detail.chapters;
    final lastChapter = chapters
        .where((c) => c.id == history?.chapterId)
        .firstOrNull;

    return Stack(
      children: [
        Positioned.fill(
          child: CustomScrollView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height:
                      MediaQuery.paddingOf(context).top +
                      AppHeader.contentStart,
                ),
              ),
              SliverToBoxAdapter(
                child: _headline(detail, lastChapter, chapters.first, favorite),
              ),
              if (detail.description.trim().isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: _copyable(
                      '简介',
                      detail.description,
                      _ExpandableDescription(text: detail.description.trim()),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  child: AppSegmentedControl<int>(
                    height: 44,
                    segments: const [
                      AppSegment(value: 0, label: '章节'),
                      AppSegment(value: 1, label: '评论'),
                    ],
                    selected: _tab,
                    onChanged: (value) => setState(() => _tab = value),
                  ),
                ),
              ),
              if (_tab == 0)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: AppSurface(
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 5,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: (MediaQuery.sizeOf(context).height * .40)
                              .clamp(174.0, 290.0),
                        ),
                        child: ChapterList(
                          // A new reading session may end on the same chapter.
                          // Only recreate its local viewport, never the slivers.
                          key: ValueKey((detail.id, history?.updatedAt)),
                          chapters: chapters,
                          albumTitle: detail.title,
                          currentId: lastChapter?.id,
                          onSelect: (chapter) => _openReader(detail, chapter),
                          onDownload: (chapter) =>
                              _downloadChapters(detail, [chapter]),
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: AlbumComments(
                    key: ValueKey(detail.id),
                    albumId: detail.id,
                  ),
                ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: MediaQuery.paddingOf(context).bottom + 24,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _headline(
    AlbumDetail detail,
    AlbumChapter? lastChapter,
    AlbumChapter firstChapter,
    bool favorite,
  ) {
    final palette = context.palette;
    final stats = <String>[
      if (detail.totalPhotos > 0) '${formatCount(detail.totalPhotos)} 页',
      if (detail.views > 0) '${formatCount(detail.views)} 浏览',
      if (detail.likes > 0) '${formatCount(detail.likes)} 喜欢',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _coverWidth(context),
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: SmartCover(
                    albumId: detail.id,
                    imageUrl: detail.coverUrl,
                    logicalWidth: 130,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _copyable(
                      '标题',
                      detail.title,
                      Text(
                        detail.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontSize: 23,
                              height: 1.22,
                              letterSpacing: -0.5,
                              color: palette.textPrimary,
                            ),
                      ),
                    ),
                    if (detail.authorLabel.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 4,
                        runSpacing: 2,
                        children: [
                          for (final (index, author) in detail.authors.indexed)
                            Semantics(
                              identifier: 'detail-author-$index',
                              button: true,
                              child: _copyable(
                                '作者',
                                author,
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                    minWidth: 44,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: 1,
                                    child: Text(
                                      author,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: context.accentText,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ),
                                onTap: () => _searchFor(author),
                              ),
                            ),
                        ],
                      ),
                    ],
                    _copyable(
                      '番号',
                      'JM${detail.id}',
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                'JM${detail.id}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.copy_outlined,
                              size: 15,
                              color: palette.textSecondary,
                            ),
                          ],
                        ),
                      ),
                      onTap: () => _copy('番号', 'JM${detail.id}'),
                    ),
                    if (stats.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      _copyable(
                        '统计信息',
                        stats.join('  ·  '),
                        Text(
                          stats.join('  ·  '),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: palette.textSecondary,
                                fontSize: 12,
                              ),
                        ),
                      ),
                    ],
                    if (detail.tags.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 0,
                        children: [
                          for (final (index, tag)
                              in detail.tags.take(4).indexed)
                            Semantics(
                              identifier: 'detail-tag-$index',
                              button: true,
                              child: _copyable(
                                '标签',
                                tag,
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: AppTag(label: tag),
                                ),
                                onTap: () => _searchFor(tag),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () =>
                      _openReader(detail, lastChapter ?? firstChapter),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: ReadingIcon(color: palette.onAccent),
                  label: Text(lastChapter == null ? '开始阅读' : '继续阅读'),
                ),
              ),
              const SizedBox(width: 10),
              CircleIconButton(
                tooltip: favorite ? '取消收藏' : '收藏',
                icon: favorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                onTap: () => _toggleFavorite(detail, favorite),
                size: 50,
                iconSize: 23,
                iconColor: favorite ? palette.accentText : null,
                backgroundColor: favorite ? palette.accentSoft : null,
              ),
              const SizedBox(width: 10),
              CircleIconButton(
                tooltip: '下载',
                icon: Icons.download_rounded,
                onTap: () => _downloadChapters(
                  detail,
                  detail.chapters.isEmpty
                      ? [AlbumChapter(id: detail.id, name: '第 1 话', sort: 1)]
                      : detail.chapters,
                ),
                size: 50,
                iconSize: 22,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _searchFor(String text) {
    final query = text.trim();
    if (query.isEmpty || ModalRoute.of(context)?.isCurrent != true) return;
    context.push('/search', extra: query);
  }

  Widget _copyable(
    String label,
    String text,
    Widget child, {
    VoidCallback? onTap,
  }) => Semantics(
    onLongPressHint: '复制$label',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: () => _copy(label, text),
      child: child,
    ),
  );

  Future<void> _manage(AlbumDetail detail) async {
    final uid = ref.read(accountStorageUidProvider);
    if (uid == null) return;
    final following = ref.read(savedSearches).map((s) => s.label).toSet();
    await showAppSheet<void>(
      context,
      title: '关注与屏蔽',
      child: Builder(
        builder: (ctx) => SingleChildScrollView(
          child: Column(
            children: [
              for (final (name, field) in [
                for (final a in detail.authors) (a, SearchField.author),
                for (final t in detail.tags) (t, SearchField.tags),
              ])
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(name),
                    if (field == SearchField.author)
                      TextButton(
                        onPressed: () {
                          final saved = SavedSearch(name, field);
                          final remove = following.contains(saved.label);
                          ref
                              .read(savedSearches.notifier)
                              .set(uid, saved, remove: remove);
                          Navigator.pop(ctx);
                          _snack(remove ? '已取消关注' : '已关注作者');
                        },
                        child: Text(
                          following.contains(SavedSearch(name, field).label)
                              ? '取消关注'
                              : '关注作者',
                        ),
                      ),
                    TextButton(
                      onPressed: () {
                        blockField(ref, uid, name, field);
                        Navigator.pop(ctx);
                        _snack('已添加屏蔽规则');
                      },
                      child: Text('屏蔽${field.label}'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copy(String label, String text) async {
    if (text.trim().isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: text.trim()));
      if (!mounted) return;
      HapticFeedback.selectionClick();
      _snack('已复制$label');
    } on PlatformException {
      if (mounted) _snack('复制失败，请重试');
    }
  }

  void _openReader(AlbumDetail detail, AlbumChapter chapter) {
    openReader(context, detail, chapter);
  }

  void openReader(
    BuildContext context,
    AlbumDetail detail,
    AlbumChapter chapter,
  ) {
    context.push(
      '/read/${detail.id}/${chapter.id}',
      extra: ReaderArgs(
        albumId: detail.id,
        chapterId: chapter.id,
        albumTitle: detail.title,
        chapterName: chapter.name,
        coverUrl: detail.coverUrl,
      ),
    );
  }

  Future<void> _toggleFavorite(AlbumDetail detail, bool favorite) async {
    final album = detail.summary;
    try {
      final uid = ref.read(accountProvider).value?.id;
      final saved = await ref
          .read(favoriteTapsProvider((albumId: detail.id, uid: uid)).notifier)
          .toggle(album, favorite);
      if (mounted && saved != null) _snack(saved ? '已收藏' : '已取消收藏');
    } catch (error) {
      if (mounted) _snack(friendlyError(error));
    }
  }

  Future<void> _downloadChapters(
    AlbumDetail detail,
    List<AlbumChapter> chapters,
  ) async {
    if (chapters.isEmpty) return;
    final owner = ref.read(historyUidProvider);
    var selected = chapters;
    if (chapters.length > 1) {
      final picked = await showAppSheet<List<AlbumChapter>>(
        context,
        title: '选择章节',
        child: _ChapterPickerSheet(
          albumTitle: detail.title,
          chapters: chapters,
        ),
      );
      if (picked == null || picked.isEmpty) return;
      selected = picked;
    }
    if (!mounted || owner != ref.read(historyUidProvider)) return;
    try {
      await ref.read(downloadActionsProvider).enqueue(detail.summary, selected);
    } catch (error) {
      if (mounted) _snack(friendlyError(error));
      return;
    }
    if (!mounted || owner != ref.read(historyUidProvider)) return;
    _snack('已加入下载');
  }

  void _snack(String message) {
    showAppToast(context, message);
  }
}

class _ExpandableDescription extends StatefulWidget {
  const _ExpandableDescription({required this.text});

  final String text;

  @override
  State<_ExpandableDescription> createState() => _ExpandableDescriptionState();
}

class _ExpandableDescriptionState extends State<_ExpandableDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: palette.textSecondary, fontSize: 14, height: 1.55);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 3,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final hasMore = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: LoadingMotion.time(
                context,
                _expanded ? LoadingMotion.selection : LoadingMotion.release,
              ),
              curve: LoadingMotion.curve,
              alignment: Alignment.topCenter,
              child: Text(
                widget.text,
                maxLines: _expanded ? null : 3,
                overflow: _expanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (hasMore) ...[
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(_expanded ? '收起' : '展开'),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ChapterPickerSheet extends StatefulWidget {
  const _ChapterPickerSheet({required this.albumTitle, required this.chapters});

  final String albumTitle;
  final List<AlbumChapter> chapters;

  @override
  State<_ChapterPickerSheet> createState() => _ChapterPickerSheetState();
}

class _ChapterPickerSheetState extends State<_ChapterPickerSheet> {
  late final Set<String> _selected = {widget.chapters.first.id};

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final allSelected = _selected.length == widget.chapters.length;
    return SizedBox(
      height: 430,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_selected.length} / ${widget.chapters.length}',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: palette.textTertiary),
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    if (allSelected) {
                      _selected.clear();
                    } else {
                      _selected.addAll(widget.chapters.map((item) => item.id));
                    }
                  });
                },
                child: Text(allSelected ? '全不选' : '全选'),
              ),
            ],
          ),
          Expanded(
            child: ListView.builder(
              itemCount: widget.chapters.length,
              itemBuilder: (context, index) {
                final chapter = widget.chapters[index];
                final selected = _selected.contains(chapter.id);
                final name = chapterDisplayName(
                  chapter.name,
                  widget.albumTitle,
                );
                return Pressable(
                  onTap: () {
                    setState(() {
                      if (selected) {
                        _selected.remove(chapter.id);
                      } else {
                        _selected.add(chapter.id);
                      }
                    });
                  },
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            name.isEmpty ? '第 ${index + 1} 话' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.textPrimary),
                          ),
                        ),
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 21,
                          color: selected
                              ? palette.accentText
                              : palette.textTertiary,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () {
                      final picked = widget.chapters
                          .where((chapter) => _selected.contains(chapter.id))
                          .toList();
                      Navigator.of(context).pop(picked);
                    },
              child: Text('下载 ${_selected.length} 章'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton({this.preview, this.error, this.onRetry});
  final AlbumSummary? preview;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final album = preview;
    final waiting = error == null;
    return SafeArea(
      child: Column(
        children: [
          const SizedBox(height: AppHeader.contentStart),
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: SkeletonPulse(
                enabled: waiting,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (waiting || album != null)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: _coverWidth(context),
                            child: AspectRatio(
                              aspectRatio: 3 / 4,
                              child: album == null
                                  ? const SkeletonBox()
                                  : SmartCover(
                                      albumId: album.id,
                                      imageUrl: album.coverUrl,
                                      logicalWidth: 130,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (album != null)
                                  Text(
                                    album.title,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          fontSize: 23,
                                          height: 1.22,
                                          letterSpacing: -.5,
                                          color: palette.textPrimary,
                                        ),
                                  )
                                else ...const [
                                  SkeletonBox(height: 22, radius: 6),
                                  SizedBox(height: 8),
                                  FractionallySizedBox(
                                    widthFactor: .74,
                                    child: SkeletonBox(height: 22, radius: 6),
                                  ),
                                ],
                                const SizedBox(height: 7),
                                if (album != null && album.author.isNotEmpty)
                                  Text(
                                    album.author,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          fontSize: 12.5,
                                          color: palette.accentText,
                                        ),
                                  )
                                else if (waiting)
                                  const SkeletonBox(
                                    width: 84,
                                    height: 12,
                                    radius: 5,
                                  ),
                                if (waiting) ...const [
                                  SizedBox(height: 12),
                                  SkeletonBox(width: 88, height: 10, radius: 4),
                                  SizedBox(height: 12),
                                  FractionallySizedBox(
                                    widthFactor: .8,
                                    child: SkeletonBox(height: 11, radius: 4),
                                  ),
                                  SizedBox(height: 14),
                                  Row(
                                    children: [
                                      Flexible(
                                        child: SkeletonBox(
                                          width: 64,
                                          height: 26,
                                          radius: 9,
                                        ),
                                      ),
                                      SizedBox(width: 6),
                                      Flexible(
                                        child: SkeletonBox(
                                          width: 52,
                                          height: 26,
                                          radius: 9,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 18),
                    if (!waiting)
                      AppSurface(
                        child: ErrorView(
                          message: error!,
                          onRetry: onRetry,
                          retryLabel: '重新加载',
                        ),
                      )
                    else ...[
                      const Row(
                        children: [
                          Expanded(child: SkeletonBox(height: 50, radius: 14)),
                          SizedBox(width: 14),
                          SkeletonBox(width: 50, height: 50, radius: 25),
                          SizedBox(width: 14),
                          SkeletonBox(width: 50, height: 50, radius: 25),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const SkeletonBox(width: 74, height: 16, radius: 6),
                      const SizedBox(height: 14),
                      const SkeletonBox(height: 12, radius: 5),
                      const SizedBox(height: 9),
                      const FractionallySizedBox(
                        widthFactor: .7,
                        child: SkeletonBox(height: 12, radius: 5),
                      ),
                      const SizedBox(height: 22),
                      const AppSurface(
                        borderRadius: 20,
                        padding: EdgeInsets.all(5),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: .5,
                            child: SkeletonBox(height: 30, radius: 15),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < 6; i++)
                        Container(
                          height: 54,
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: surfaceDecoration(context, 14),
                          child: Row(
                            children: [
                              const SkeletonBox(
                                width: 32,
                                height: 32,
                                radius: 10,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: i.isEven ? .65 : .48,
                                    child: const SkeletonBox(
                                      height: 13,
                                      radius: 5,
                                    ),
                                  ),
                                ),
                              ),
                              const SkeletonBox(
                                width: 24,
                                height: 24,
                                radius: 12,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
