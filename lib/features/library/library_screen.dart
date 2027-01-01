import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/models/download_task.dart';
import '../../core/models/reader_document.dart';
import '../../data/local/history_entry.dart';
import '../../features/download/download_manager.dart';
import '../../providers/library_providers.dart';
import '../../providers/repositories.dart';
import '../../ui/theme/app_motion.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/album_grid.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/segmented_control.dart';
import '../../ui/widgets/app_refresh_indicator.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/app_dock.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/smart_cover.dart';
import '../home/home_controller.dart';
import '../search/global_search_overlay.dart';
import 'library_controller.dart';
import 'shelf_notes.dart';
import '../download/offline_panel.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  double get _segmentHeight =>
      (MediaQuery.textScalerOf(context).scale(14) * 1.4 + 8).clamp(
        38.0,
        double.infinity,
      );
  late final PageController _pageController;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  int _tab = 0;
  bool _searchOpen = false;
  String _query = '';
  int? _autoOwner;
  bool _selecting = false;
  final _views = [ShelfView.all, ShelfView.all];
  final _orders = [ShelfOrder.original, ShelfOrder.original];
  Future<void> _scan({bool silent = false}) async {
    final user = ref.read(historyUidProvider);
    final albums = ref.read(favoritesProvider).value ?? [];
    final notes = ref.read(shelfNotes.notifier);
    if (albums.isEmpty || notes.running) {
      showAppToast(context, albums.isEmpty ? '暂无收藏' : '正在检测');
      return;
    }
    if (!silent) {
      showAppToast(context, '正在检测 ${albums.length} 部收藏');
    }
    final (checked, failed) = await notes.check(albums);
    if (!silent && mounted && user == ref.read(historyUidProvider)) {
      showAppToast(context, '已检测 $checked 部 · $failed 部稍后重试');
    }
  }

  void _filters() {
    final tab = _tab;
    showShelfOptions(
      context,
      history: tab == 1,
      view: _views[tab],
      order: _orders[tab],
      apply: (v, s) => setState(() {
        _views[tab] = v;
        _orders[tab] = s;
      }),
      scan: _scan,
    );
  }

  bool _batchBusy = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    final seed = ref.read(libraryTabSeedProvider);
    if (seed != null) _tab = seed.clamp(0, 2);
    _pageController = PageController(initialPage: _tab, keepPage: false);
    Future<void>(() {
      if (mounted) {
        ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
        ref.read(libraryTabSeedProvider.notifier).seed(null);
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  LibraryMode get _selectionMode =>
      _searchOpen ? LibraryMode.selectFromSearch : LibraryMode.select;

  void _setSelecting(bool value) {
    if (_batchBusy) return;
    ref
        .read(libraryModeProvider.notifier)
        .setMode(
          value
              ? _selectionMode
              : _searchOpen
              ? LibraryMode.search
              : LibraryMode.browse,
        );
    if (value) {
      ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (_searchOpen || _selecting) {
      ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
      return false;
    }
    ref.read(homeChromeVisibleProvider.notifier).handleScroll(n);
    return false;
  }

  void _switchTab(int tab) {
    if (_batchBusy || _selecting || tab == _tab) return;
    setState(() {
      _tab = tab.clamp(0, 2);
      _selected.clear();
    });
    if (AppMotion.reduced(context)) {
      _pageController.jumpToPage(_tab);
      return;
    }
    _pageController.animateToPage(
      _tab,
      duration: AppMotion.selection,
      curve: AppMotion.settle,
    );
  }

  void _toggleSelected(String key) {
    if (_batchBusy) return;
    setState(() {
      if (_selected.contains(key)) {
        _selected.remove(key);
      } else {
        _selected.add(key);
      }
    });
  }

  void _enterSelection(String key) {
    _searchFocus.unfocus();
    _setSelecting(true);
    _toggleSelected(key);
  }

  void _openSearch() {
    ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
    openGlobalSearch(ref);
  }

  void _closeSearch() {
    ref.read(libraryModeProvider.notifier).setMode(LibraryMode.browse);
  }

  bool _matches(String text) =>
      _query.isEmpty || text.toLowerCase().contains(_query.toLowerCase());

  @override
  Widget build(BuildContext context) {
    ref.listen(libraryModeProvider, (previous, next) {
      if (next == LibraryMode.processing) return;
      setState(() {
        _selecting =
            next == LibraryMode.select || next == LibraryMode.selectFromSearch;
        _searchOpen =
            next == LibraryMode.search || next == LibraryMode.selectFromSearch;
        if (!_selecting) _selected.clear();
        if (!_searchOpen) {
          _searchFocus.unfocus();
          _searchController.clear();
          _query = '';
        }
      });
    });
    ref.listen(libraryTabSeedProvider, (_, index) {
      if (index == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ref.read(libraryTabSeedProvider) != index) return;
        ref.read(libraryTabSeedProvider.notifier).seed(null);
        if (_searchOpen) _closeSearch();
        ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
        _pageController.jumpToPage(index);
      });
    });
    final palette = context.palette;
    final topInset = MediaQuery.paddingOf(context).top;

    ref.listen(cloudSyncProvider, (_, sync) {
      if (sync.hasError &&
          _tab == 0 &&
          TickerMode.valuesOf(context).enabled &&
          ModalRoute.of(context)?.isCurrent == true) {
        showAppToast(context, '收藏同步失败，已保留本地数据');
      }
    });
    final favorites = ref.watch(favoritesProvider);
    final history = ref.watch(shelfHistoryProvider);
    final downloads = ref.watch(downloadManagerProvider);
    final historyMap = {
      for (final entry in history.value ?? const <HistoryEntry>[])
        entry.album.id: entry,
    };

    final notes = ref.watch(shelfNotes);
    if (_tab == 0 &&
        (favorites.value?.isNotEmpty ?? false) &&
        TickerMode.valuesOf(context).enabled) {
      final owner = ref.watch(historyUidProvider) ?? 0;
      final last =
          ref.read(prefsProvider).getInt('shelf.notes.$owner.checked') ?? 0;
      if (_autoOwner != owner &&
          DateTime.now().millisecondsSinceEpoch - last > 86400000) {
        _autoOwner = owner;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              (ref.read(historyUidProvider) ?? 0) == owner &&
              !ref.read(shelfNotes.notifier).running) {
            _scan(silent: true);
          }
        });
      }
    }
    final allHistory = {
      for (final entry in history.value ?? const <HistoryEntry>[])
        entry.album.id: entry,
    };
    final albumDates = {
      for (final a in favorites.value ?? const <AlbumSummary>[])
        a.id: shelfDate(a.updatedAt),
    };
    void arrange(List<_LibraryItem> list, int tab) {
      final filter = _views[tab];
      if (filter != ShelfView.all) {
        list.removeWhere(
          (a) => statusOf(notes[a.key], allHistory[a.key]) != filter,
        );
      }
      int date(_LibraryItem i) =>
          notes[i.key]?['date'] as int? ?? albumDates[i.key] ?? 0;
      int recent(_LibraryItem i) => allHistory[i.key]?.updatedAt ?? 0;
      double percent(_LibraryItem i) =>
          statusOf(notes[i.key], allHistory[i.key]) == ShelfView.done
          ? 1
          : allHistory[i.key]?.progress ?? 0;
      if (_orders[tab] == ShelfOrder.original) return;
      list.sort((a, b) {
        final result = switch (_orders[tab]) {
          ShelfOrder.title => a.title.compareTo(b.title),
          ShelfOrder.updated => date(b).compareTo(date(a)),
          ShelfOrder.progress => percent(b).compareTo(percent(a)),
          _ => recent(b).compareTo(recent(a)),
        };
        return result == 0 ? a.key.compareTo(b.key) : result;
      });
    }

    final favoriteItems = _favoriteItems(
      context,
      favorites.value ?? const [],
      historyMap,
    );
    final historyItems = _historyItems(context, history.value ?? const []);
    arrange(favoriteItems, 0);
    arrange(historyItems, 1);
    final downloadItems = _downloadItems(context, downloads.value);
    final selectable = [favoriteItems, historyItems, downloadItems][_tab];
    if (_selecting && !_batchBusy) {
      _selected.retainAll(selectable.map((item) => item.key));
    }

    final pages = [
      _buildGrid(
        context,
        topInset,
        data: favorites,
        items: favoriteItems,
        empty: const EmptyState(
          icon: Icons.bookmark_outline_rounded,
          title: '暂无收藏',
          actionLabel: '去首页',
        ),
        onRefresh: () => refreshFavorites(ref),
      ),
      _buildGrid(
        context,
        topInset,
        data: history,
        items: historyItems,
        timeline: _orders[1] == ShelfOrder.timeline ? allHistory : null,
        empty: const EmptyState(
          icon: Icons.history_rounded,
          title: '暂无阅读记录',
          actionLabel: '去首页',
        ),
        onRefresh: () => refreshHistory(ref),
      ),
      _buildGrid(
        context,
        topInset,
        data: downloads,
        items: downloadItems,
        empty: const EmptyState(
          icon: Icons.file_download_outlined,
          title: '暂无下载',
          actionLabel: '去首页',
        ),
        onRefresh: () => ref.read(downloadActionsProvider).reload(),
      ),
    ];

    return Scaffold(
      backgroundColor: palette.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: PageView(
                controller: _pageController,
                physics: _selecting
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                onPageChanged: (index) {
                  if (index == 0) ref.invalidate(cloudSyncProvider);
                  setState(() {
                    _tab = index;
                    _selected.clear();
                  });
                },
                children: pages,
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ScrollChrome(
              child: AppHeader(
                below: _selecting
                    ? null
                    : AppSegmentedControl<int>(
                        height: _segmentHeight,
                        pageController: _pageController,
                        embedded: true,
                        segments: const [
                          AppSegment(value: 0, label: '收藏'),
                          AppSegment(value: 1, label: '历史'),
                          AppSegment(value: 2, label: '下载'),
                        ],
                        selected: _tab,
                        onChanged: _switchTab,
                      ),
                child: _topBar(palette, selectable.isNotEmpty),
              ),
            ),
          ),
          if (_selecting)
            Positioned(
              left: 16,
              right: 16,
              bottom: 0,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 10),
                child: _batchBar(selectable),
              ),
            ),
        ],
      ),
    );
  }

  Widget _topBar(AppPalette palette, bool hasItems) {
    if (_selecting) {
      return Row(
        children: [
          Expanded(
            child: Text(
              '${const ['收藏', '历史', '下载'][_tab]} · 已选 ${_selected.length} 部',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          TextButton(
            onPressed: _batchBusy ? null : () => _setSelecting(false),
            child: const Text('取消'),
          ),
        ],
      );
    }
    if (_searchOpen) {
      return Padding(
        padding: const EdgeInsets.only(left: 12, right: 4),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 19, color: palette.textTertiary),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value.trim()),
                style: TextStyle(fontSize: 14.5, color: palette.textPrimary),
                decoration: InputDecoration(
                  hintText: '搜索收藏、历史或下载',
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: palette.textSecondary,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            if (_query.isNotEmpty)
              IconButton(
                tooltip: '清空输入',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: _clearQuery,
              ),
            TextButton(
              onPressed: _closeSearch,
              style: TextButton.styleFrom(
                foregroundColor: palette.accentText,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              child: const Text('取消'),
            ),
          ],
        ),
      );
    }
    return AppLargeTitle(
      title: '书架',
      actions: [
        if (_tab == 2)
          IconButton(
            onPressed: () => showAppSheet<void>(
              context,
              title: '下载与存储',
              child: const OfflinePanel(),
            ),
            icon: const Icon(Icons.tune_rounded, semanticLabel: '下载与存储'),
          ),
        if (_tab < 2)
          IconButton(
            onPressed: _filters,
            icon: Icon(
              Icons.tune_rounded,
              semanticLabel: '筛选与排序',
              color:
                  _views[_tab] != ShelfView.all ||
                      _orders[_tab] != ShelfOrder.original
                  ? palette.accentText
                  : null,
            ),
          ),
        IconButton(
          onPressed: _openSearch,
          icon: const Icon(Icons.search_rounded, semanticLabel: '书架内搜索'),
        ),
        IconButton(
          onPressed: hasItems ? () => _setSelecting(true) : null,
          icon: const Icon(Icons.checklist_rounded, semanticLabel: '管理'),
        ),
      ],
    );
  }

  void _clearQuery() {
    _searchController.clear();
    setState(() => _query = '');
    _searchFocus.requestFocus();
  }

  List<_LibraryItem> _favoriteItems(
    BuildContext context,
    List<AlbumSummary> albums,
    Map<String, HistoryEntry> historyMap,
  ) {
    return [
      for (final album in albums)
        if (_matches('${album.title} ${album.author}'))
          _LibraryItem(
            key: album.id,
            albumId: album.id,
            title: album.title,
            author: album.author,
            coverUrl: album.coverUrl,
            updated:
                statusOf(
                  ref.read(shelfNotes)[album.id],
                  historyMap[album.id],
                ) ==
                ShelfView.changed,
            badge: switch (statusOf(
              ref.read(shelfNotes)[album.id],
              historyMap[album.id],
            )) {
              ShelfView.gone => '已失效',
              ShelfView.done => '已读完',

              _ => null,
            },
            onTap: () => context.push('/comic/${album.id}', extra: album),
            onBadgeTap: () {
              final entry = historyMap[album.id];
              if (entry != null && entry.canResume) {
                context.push(
                  '/read/${album.id}/${entry.chapterId}',
                  extra: ReaderArgs(
                    albumId: album.id,
                    chapterId: entry.chapterId,
                    albumTitle: album.title,
                    chapterName: entry.chapterName,
                    coverUrl: album.coverUrl,
                  ),
                );
              } else {
                context.push('/comic/${album.id}', extra: album);
              }
            },
          ),
    ];
  }

  List<_LibraryItem> _historyItems(
    BuildContext context,
    List<HistoryEntry> entries,
  ) {
    return [
      for (final entry in entries)
        if (_matches('${entry.album.title} ${entry.chapterName}'))
          _historyCard(context, entry),
    ];
  }

  _LibraryItem _historyCard(BuildContext context, HistoryEntry entry) {
    final album = entry.album;
    final resume = entry.canResume;
    void open() {
      if (!resume) {
        context.push('/comic/${album.id}', extra: album);
        return;
      }
      context.push(
        '/read/${album.id}/${entry.chapterId}',
        extra: ReaderArgs(
          albumId: album.id,
          chapterId: entry.chapterId,
          albumTitle: album.title,
          chapterName: entry.chapterName,
          coverUrl: album.coverUrl,
        ),
      );
    }

    return _LibraryItem(
      key: album.id,
      albumId: album.id,
      title: album.title,
      author: resume
          ? (entry.chapterName == album.title ? '' : entry.chapterName)
          : album.author,
      coverUrl: album.coverUrl,
      progress: resume ? entry.progress : null,
      badge: statusOf(ref.read(shelfNotes)[album.id], entry) == ShelfView.done
          ? '已读完'
          : resume
          ? '第 ${entry.page} 页'
          : null,
      cloudHistory: !resume,
      onTap: open,
      onBadgeTap: open,
    );
  }

  List<_LibraryItem> _downloadItems(
    BuildContext context,
    DownloadState? state,
  ) {
    final groups = <String, List<DownloadTask>>{};
    for (final task in state?.tasks ?? const <DownloadTask>[]) {
      groups.putIfAbsent(task.albumId, () => []).add(task);
    }
    final items = <_LibraryItem>[];
    groups.forEach((albumId, tasks) {
      final first = tasks.first;
      if (!_matches(
        '${first.albumTitle} ${tasks.map((e) => e.chapterName).join(' ')}',
      )) {
        return;
      }
      final complete = tasks
          .where((t) => t.status == DownloadStatus.complete)
          .length;
      final total = tasks.length;
      // 每章占相同份额，未获取页数的章节也计入分母。清单落盘后才算完成。
      final completedUnits = tasks.fold<double>(
        0,
        (sum, t) =>
            sum + (t.status == DownloadStatus.complete ? 1 : t.progress),
      );
      final progress = (completedUnits / total).clamp(0.0, 0.99);
      final completeTask = tasks
          .where((t) => t.status == DownloadStatus.complete)
          .firstOrNull;
      final failed = tasks.any((t) => t.status == DownloadStatus.failed);
      final waiting = tasks.any(
        (t) => t.status == DownloadStatus.waitingForNetwork,
      );
      final active = tasks.any(
        (t) =>
            t.status == DownloadStatus.queued ||
            t.status == DownloadStatus.downloading,
      );
      items.add(
        _LibraryItem(
          key: albumId,
          albumId: albumId,
          title: first.albumTitle,
          author: complete == total ? '' : '$total 话',
          coverUrl: first.coverUrl,
          progress: complete == total ? null : progress,
          badge: complete == total
              ? '已缓存 $complete 话'
              : active
              ? '缓存中 ${(progress * 100).round()}%'
              : waiting
              ? DownloadStatus.waitingForNetwork.label
              : failed
              ? '下载失败'
              : '已暂停',
          onTap: total == 1 && completeTask != null
              ? () => _openDownload(context, completeTask)
              : () => _showDownloads(context, albumId),
        ),
      );
    });
    return items;
  }

  void _openDownload(BuildContext context, DownloadTask task) {
    if (task.uid != (ref.read(historyUidProvider) ?? 0)) return;
    context.push(
      '/read/${task.albumId}/${task.chapterId}',
      extra: ReaderArgs(
        albumId: task.albumId,
        chapterId: task.chapterId,
        albumTitle: task.albumTitle,
        chapterName: task.chapterName,
        coverUrl: task.coverUrl,
      ),
    );
  }

  Future<void> _showDownloads(BuildContext context, String albumId) async {
    final selected = await showAppSheet<DownloadTask>(
      context,
      title: '下载章节',
      child: Consumer(
        builder: (context, ref, _) {
          final tasks =
              ref
                  .watch(downloadManagerProvider)
                  .value
                  ?.tasks
                  .where((task) => task.albumId == albumId)
                  .toList() ??
              const <DownloadTask>[];
          final manager = ref.read(downloadActionsProvider);
          return ListView.builder(
            shrinkWrap: true,
            itemCount: tasks.length,
            itemBuilder: (context, index) {
              final task = tasks[index];
              final status = task.status;
              final pages = task.totalPages > 0
                  ? ' · ${task.donePages}/${task.totalPages}'
                  : '';
              return ListTile(
                title: Text(
                  task.chapterName.trim().isEmpty
                      ? '第 ${index + 1} 话'
                      : task.chapterName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  task.error.isEmpty ? '${status.label}$pages' : task.error,
                ),
                trailing: switch (status) {
                  DownloadStatus.complete => IconButton(
                    tooltip: '离线阅读',
                    onPressed: () => Navigator.of(context).pop(task),
                    icon: const Icon(Icons.play_arrow_rounded),
                  ),
                  DownloadStatus.paused || DownloadStatus.failed => TextButton(
                    onPressed: () => manager.resume(task.id),
                    child: Text(
                      status == DownloadStatus.failed ? '重试' : '继续下载',
                    ),
                  ),
                  _ => IconButton(
                    tooltip: '暂停下载',
                    onPressed: () => manager.pause(task.id),
                    icon: const Icon(Icons.pause_rounded),
                  ),
                },
                onTap: status == DownloadStatus.complete
                    ? () => Navigator.of(context).pop(task)
                    : null,
              );
            },
          );
        },
      ),
    );
    if (selected != null && context.mounted) _openDownload(context, selected);
  }

  Widget _buildGrid(
    BuildContext context,
    double topInset, {
    Map<String, HistoryEntry>? timeline,
    required AsyncValue<dynamic> data,
    required List<_LibraryItem> items,
    required EmptyState empty,
    required Future<void> Function() onRefresh,
  }) {
    final start = topInset + AppHeader.contentStart + _segmentHeight;
    final filtered = _tab < 2 && _views[_tab] != ShelfView.all;
    final end =
        MediaQuery.paddingOf(context).bottom +
        (_selecting ? 76 : AppDock.clearanceFor(context));
    if (data.isLoading && !data.hasValue) {
      return GridSkeleton(
        padding: EdgeInsets.fromLTRB(16, start, 16, end),
        crossAxisSpacing: 9,
        mainAxisSpacing: 14,
      );
    }
    if (data.hasError && !data.hasValue) {
      return ErrorView(
        message: friendlyError(data.error!),
        onRetry: () => onRefresh(),
      );
    }
    if (items.isEmpty) {
      return AppRefreshWrapper(
        origin: start,
        onRefresh: onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: start)),
            SliverFillRemaining(
              hasScrollBody: false,
              child: _query.isNotEmpty
                  ? EmptyState(
                      icon: Icons.search_off_rounded,
                      title: '没有匹配的作品',
                      actionLabel: '清空搜索',
                      onAction: _clearQuery,
                    )
                  : filtered
                  ? EmptyState(
                      icon: Icons.filter_alt_off_rounded,
                      title: '没有符合条件的作品',
                      actionLabel: '查看全部',
                      onAction: () => setState(() {
                        if (_tab < 2) {
                          _views[_tab] = ShelfView.all;
                        }
                      }),
                    )
                  : EmptyState(
                      icon: empty.icon,
                      title: empty.title,
                      actionLabel: '去首页',
                      onAction: () => context.go('/home'),
                    ),
            ),
            SliverToBoxAdapter(child: SizedBox(height: end)),
          ],
        ),
      );
    }
    final groups = <String, List<_LibraryItem>>{};
    final now = DateTime.now();
    for (final item in items) {
      final key = timeline == null
          ? ''
          : readingDay(timeline[item.key]?.updatedAt ?? 0, now);
      (groups[key] ??= []).add(item);
    }
    final scaler = MediaQuery.textScalerOf(context);
    // Two title lines and one metadata line must fit even on narrow devices.
    final captionHeight =
        12 + 2 * scaler.scale(13) * 1.3 + scaler.scale(11.5) * 1.3;
    return AppRefreshWrapper(
      origin: start,
      enabled: data.hasValue,
      onRefresh: onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: start)),
          for (final group in groups.entries) ...[
            if (group.key.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Text(
                    group.key,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final tileWidth = (constraints.crossAxisExtent - 2 * 9) / 3;
                  return ArrivingGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisExtent: tileWidth * 4 / 3 + captionHeight,
                      crossAxisSpacing: 9,
                      mainAxisSpacing: 14,
                    ),
                    itemCount: group.value.length,
                    itemBuilder: (context, index) {
                      final item = group.value[index];
                      return Semantics(
                        identifier: 'library-${item.albumId}',
                        selected: _selecting
                            ? _selected.contains(item.key)
                            : null,
                        child: _LibraryCard(
                          item: item,
                          selecting: _selecting,
                          selected: _selected.contains(item.key),
                          onTap: () {
                            if (_selecting) {
                              _toggleSelected(item.key);
                            } else {
                              item.onTap?.call();
                            }
                          },
                          onLongPress: () => _enterSelection(item.key),
                          onBadgeTap: _selecting ? null : item.onBadgeTap,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
          SliverToBoxAdapter(child: SizedBox(height: end)),
        ],
      ),
    );
  }

  Widget _batchBar(List<_LibraryItem> items) {
    final allSelected =
        items.isNotEmpty && items.every((item) => _selected.contains(item.key));
    final label = _tab == 0
        ? '取消收藏'
        : _tab == 1
        ? '删除历史'
        : '删除下载';
    final large = MediaQuery.textScalerOf(context).scale(14) >= 22;
    return FloatingSurface(
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(
        height: large ? 204 : 58,
        child: Flex(
          direction: large ? Axis.vertical : Axis.horizontal,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _batchBusy || items.isEmpty
                  ? null
                  : () => setState(() {
                      _selected.clear();
                      if (!allSelected) {
                        _selected.addAll(items.map((e) => e.key));
                      }
                    }),
              child: Text(allSelected ? '取消全选' : '全选'),
            ),
            if (_tab < 2)
              IconButton(
                icon: const Icon(
                  Icons.done_all_rounded,
                  semanticLabel: '批量标记已读',
                ),
                onPressed: _selected.isEmpty || _batchBusy
                    ? null
                    : () {
                        final notes = ref.read(shelfNotes.notifier);
                        final ids = Set<String>.of(_selected);
                        final done = ids.every(
                          (id) => (ref.read(shelfNotes)[id]?['mark'] ?? 0) > 0,
                        );
                        notes.mark(ids, !done);
                        _setSelecting(false);
                        showAppToast(
                          context,
                          done ? '已取消手动标记' : '已标记 ${ids.length} 部已读',
                        );
                      },
              ),
            FilledButton(
              onPressed: _batchBusy || _selected.isEmpty ? null : _applyBatch,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                ),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(_batchBusy ? '处理中…' : label),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _applyBatch() async {
    if (_batchBusy || _selected.isEmpty) return;
    final selected = Set<String>.of(_selected);
    final tab = _tab;
    final count = selected.length;
    final (title, action, detail) = switch (tab) {
      0 => ('取消收藏 $count 部漫画？', '取消收藏', '登录时会同步取消云端收藏。'),
      1 => ('删除 $count 部漫画的阅读历史？', '删除历史', '删除本机进度并隐藏这些记录，JM 云端历史仍会保留。'),
      _ => ('删除 $count 部漫画的下载？', '删除下载', '将停止相关下载并删除这些作品的全部离线章节。'),
    };
    final owner = ref.read(historyUidProvider);
    if (!await confirmRemoval(
          context,
          title: title,
          action: action,
          detail: detail,
        ) ||
        !mounted ||
        !_selecting ||
        tab != _tab) {
      return;
    }
    setState(() => _batchBusy = true);
    ref.read(libraryModeProvider.notifier).setMode(LibraryMode.processing);
    final repo = ref.read(libraryRepositoryProvider);
    try {
      if (ref.read(historyUidProvider) != owner) {
        throw const JmException('账号已切换，请重新选择');
      }
      if (tab == 0) {
        final albums = ref.read(favoritesProvider).value ?? const [];
        final targets = albums.where((a) => selected.contains(a.id)).toList();
        if (targets.length != selected.length) {
          throw const JmException('收藏列表已更新，请重新选择');
        }
        final failures = await ref
            .read(favoriteEditorProvider)
            .removeFavorites(targets);
        if (!mounted) return;
        if (failures.isNotEmpty) {
          setState(() => _selected.retainAll(failures.keys));
          showAppToast(
            context,
            failures.length == targets.length
                ? friendlyError(failures.values.first)
                : '${failures.length} 部未取消收藏，请重试',
          );
          return;
        }
      } else if (tab == 1) {
        if (owner != null) {
          await ref.read(historySyncProvider).hide(owner, selected);
        }
        for (final id in selected) {
          await repo.removeHistory(owner ?? 0, id);
          if (mounted) ref.invalidate(albumHistoryProvider(id));
        }
        if (mounted) ref.invalidate(historyProvider(owner));
      } else {
        final tasks =
            ref.read(downloadManagerProvider).value?.tasks ??
            const <DownloadTask>[];
        final manager = ref.read(downloadActionsProvider);
        for (final task in tasks.where((t) => selected.contains(t.albumId))) {
          await manager.remove(task.id);
        }
        await manager.reload();
      }
    } catch (error) {
      if (mounted) showAppToast(context, friendlyError(error));
      return;
    } finally {
      if (mounted) {
        setState(() => _batchBusy = false);
        ref.read(libraryModeProvider.notifier).setMode(_selectionMode);
      }
    }
    if (mounted) {
      _setSelecting(false);
      showAppToast(context, switch (tab) {
        0 => '已取消收藏 $count 部漫画',
        1 => '已删除 $count 部漫画的阅读历史',
        _ => '已删除 $count 部漫画的下载',
      });
    }
  }
}

class _LibraryItem {
  const _LibraryItem({
    required this.key,
    required this.albumId,
    required this.title,
    required this.author,
    required this.coverUrl,
    this.progress,
    this.badge,
    this.cloudHistory = false,
    this.updated = false,
    this.onTap,
    this.onBadgeTap,
  });

  final String key;
  final String albumId;
  final String title;
  final String author;
  final String coverUrl;
  final double? progress;
  final String? badge;
  final bool cloudHistory;
  final bool updated;
  final VoidCallback? onTap;
  final VoidCallback? onBadgeTap;
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    required this.item,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    this.onBadgeTap,
  });

  final _LibraryItem item;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onBadgeTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SmartCover(
                  albumId: item.albumId,
                  allowRetry: !selecting,
                  imageUrl: item.coverUrl,
                  logicalWidth: 160,
                  borderRadius: BorderRadius.circular(10),
                ),
                if (item.progress != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(10),
                      ),
                      child: LinearProgressIndicator(
                        value: item.progress,
                        minHeight: 2.5,
                        color: palette.accent,
                        backgroundColor: AppPalette.dark.surfaceMuted,
                      ),
                    ),
                  ),
                if (!selecting && item.badge != null)
                  Positioned(
                    left: 5,
                    right: 5,
                    bottom: 6,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.badge!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!selecting && item.cloudHistory)
                  Positioned(
                    left: 5,
                    bottom: 6,
                    child: Semantics(
                      button: true,
                      label: '云端历史',
                      onTap: onBadgeTap,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onBadgeTap,
                        child: Container(
                          width: 28,
                          height: 26,
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.cloud_done_outlined,
                            size: 16,
                            color: palette.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (selecting)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: selected ? palette.accent : palette.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: palette.textSecondary,
                          width: 1.2,
                        ),
                      ),
                      child: selected
                          ? Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: palette.onAccent,
                            )
                          : null,
                    ),
                  )
                else if (item.updated)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Semantics(
                      button: true,
                      label: '有更新，继续阅读',
                      excludeSemantics: true,
                      onTap: onBadgeTap,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onBadgeTap,
                        child: SizedBox.square(
                          dimension: 44,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: palette.accent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '更新',
                                maxLines: 1,
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.onAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
          if (item.author.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.3,
                color: palette.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
