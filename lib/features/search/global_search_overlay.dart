import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/skeleton.dart';
import '../../core/models/album.dart';
import '../../core/models/paged.dart';
import '../../providers/repositories.dart';
import '../../ui/theme/app_motion.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/album_grid.dart';
import '../../ui/widgets/page_footer.dart';
import '../browse/browse_feed_view.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/widgets/app_dropdown.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/pressable.dart';
import '../settings/account_controller.dart';
import '../settings/settings_controller.dart';
import 'search_controller.dart';
import 'search_filters.dart';
import 'search_filter_sheet.dart';
import 'search_history_card.dart';
import 'search_history_store.dart';
import 'jm_number.dart';
import '../../providers/library_providers.dart';
import '../../providers/album_filter.dart';

import '../settings/rule_book.dart';
import 'saved_search.dart';

enum SearchLayer { closed, input, results }

class _GlobalSearchLayer extends Notifier<SearchLayer> {
  @override
  SearchLayer build() => SearchLayer.closed;

  void show(SearchLayer value) => state = value;
}

final globalSearchLayerProvider =
    NotifierProvider<_GlobalSearchLayer, SearchLayer>(_GlobalSearchLayer.new);

void openGlobalSearch(WidgetRef ref) {
  ref.read(globalSearchLayerProvider.notifier).show(SearchLayer.input);
}

void closeGlobalSearch(WidgetRef ref) {
  ref.read(globalSearchLayerProvider.notifier).show(SearchLayer.closed);
}

/// One shared search surface for home, browse, library and every other tab.
class GlobalSearchOverlay extends ConsumerStatefulWidget {
  const GlobalSearchOverlay({super.key}) : initialQuery = null;
  const GlobalSearchOverlay.route({super.key, required String initialQuery})
    : initialQuery = initialQuery;

  // 详情页压入的每层搜索独立持有查询、筛选和滚动位置，不改动底层搜索。
  final String? initialQuery;

  @override
  ConsumerState<GlobalSearchOverlay> createState() =>
      _GlobalSearchOverlayState();
}

class _GlobalSearchOverlayState extends ConsumerState<GlobalSearchOverlay>
    with SingleTickerProviderStateMixin {
  late final _reveal = AnimationController(
    vsync: this,
    duration: AppMotion.fade,
    reverseDuration: AppMotion.dismiss,
  );
  bool _closing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_closing && AppMotion.reduced(context)) {
      _reveal.value = _editing ? 1 : 0;
    }
  }

  void _showEditor(bool show) {
    if (AppMotion.reduced(context)) {
      _reveal.value = show ? 1 : 0;
    } else if (show) {
      _reveal.forward();
    } else {
      _reveal.reverse();
    }
  }

  static final _editorBlur = ImageFilter.blur(sigmaX: 24, sigmaY: 24);

  late final TextEditingController _controller;
  late final FocusNode _focus;
  String _submitted = '';
  SearchField? _field;
  bool _skip = false;
  void _openSaved(SavedSearch saved) {
    _field = saved.field;
    _selectedFilters.clear();
    _sort = SearchSort.latest;
    _submit(saved.query);
  }

  SearchSort _sort = SearchSort.latest;
  final _selectedFilters = <String, TagFilterMode>{};
  static const _customKey = 'search.custom_tags';
  bool _routeEditing = false;
  bool get _editing => widget.initialQuery != null
      ? _routeEditing
      : ref.read(globalSearchLayerProvider) == SearchLayer.input;
  set _editing(bool editing) {
    _showEditor(editing);
    if (editing) _focusEditor();
    if (widget.initialQuery != null) {
      _routeEditing = editing;
    } else {
      ref
          .read(globalSearchLayerProvider.notifier)
          .show(editing ? SearchLayer.input : SearchLayer.results);
    }
  }

  void _focusEditor() {
    // A tab's nested Navigator can still own focus when the overlay opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing && ModalRoute.of(context)?.isCurrent == true) {
        _focus.requestFocus();
      }
    });
  }

  bool _sortOpen = false;

  Future<void> _showSort() async {
    if (_sortOpen) return;
    setState(() => _sortOpen = true);
    try {
      final sort = await showAppDropdown<SearchSort>(
        context,
        width: 164,
        selected: _sort,
        options: {for (final sort in SearchSort.values) sort: sort.label},
      );
      if (mounted && sort != null) setState(() => _sort = sort);
    } finally {
      if (mounted) setState(() => _sortOpen = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialQuery?.trim() ?? '';
    _controller = TextEditingController(text: initial);
    _focus = FocusNode();
    _submitted = initial;
    _routeEditing = initial.isEmpty;
    if (_editing) {
      _focusEditor();
      _reveal.forward();
    }
    // Detail links start on results, bypassing text submission. Record once
    // per route, never during rebuilds, pagination or return navigation.
    if (initial.isNotEmpty) {
      final owner = ref.read(accountStorageUidProvider);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            owner != null &&
            ref.read(accountStorageUidProvider) == owner) {
          ref.read(searchHistoryProvider.notifier).add(initial);
        }
      });
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _hasResults => _submitted.isNotEmpty || _selectedFilters.isNotEmpty;

  void _close() {
    if (_closing) return;
    _focus.unfocus();
    if (_editing && _hasResults) {
      _controller.value = TextEditingValue(
        text: _submitted,
        selection: TextSelection.collapsed(offset: _submitted.length),
      );
      setState(() => _editing = false);
      return;
    }
    if (widget.initialQuery != null) {
      if (ModalRoute.of(context)?.isCurrent == true) context.pop();
    } else if (_editing &&
        !AppMotion.reduced(context) &&
        !_reveal.isDismissed) {
      setState(() => _closing = true);
      _reveal.reverse().whenComplete(() {
        if (mounted) closeGlobalSearch(ref);
      });
    } else {
      closeGlobalSearch(ref);
    }
  }

  Future<void> _confirmClear() async {
    final owner = ref.read(accountStorageUidProvider);
    if (owner == null) return;
    _focus.unfocus();
    final confirmed = await confirmRemoval(
      context,
      title: '清空搜索历史？',
      action: '清空',
    );
    if (!mounted) return;
    if (confirmed) await ref.read(searchHistoryProvider.notifier).clear(owner);
    if (mounted && _editing) _focus.requestFocus();
  }

  Future<void> _submit(String value) async {
    final text = value.trim();
    if (text.isEmpty && _selectedFilters.isEmpty) return;
    _focus.unfocus();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
    setState(() {
      _skip = false;
      _submitted = text;
      _editing = false;
    });
    await _remember(text);
    final albumId = albumIdFromJmNumber(text);
    if (albumId != null && mounted) {
      // Keep the submitted search layer under the detail route. If this ID
      // does not resolve to a manga, system back returns to its search result
      // (and lets the user correct the number) instead of the home tab.
      context.push('/comic/$albumId');
    }
  }

  Future<void> _remember(String term) {
    // Keep tag-only searches replayable using the existing +/- syntax.
    final value = term.isNotEmpty
        ? term
        : _selectedFilters.entries
              .map(
                (e) =>
                    '${e.value == TagFilterMode.include ? '+' : '-'}${e.key}',
              )
              .join(' ');
    return ref.read(searchHistoryProvider.notifier).add(value);
  }

  void _clear() {
    _controller.clear();
    _focus.requestFocus();
  }

  SearchRequest _request(String text) => SearchRequest(
    text: text,
    sort: _sort,
    filters: [
      for (final entry in _selectedFilters.entries)
        TagFilter(entry.key, entry.value),
    ],
    convertTraditional: ref.read(settingsProvider).autoTraditionalSearch,
  );

  Future<void> _showFilters() async {
    _focus.unfocus();
    final prefs = ref.read(prefsProvider);
    final selection = await showAppSheet<FilterSelection>(
      context,
      title: '标签过滤',
      child: SearchFilterSheet(
        filters: _selectedFilters,
        custom: prefs.getStringList(_customKey) ?? const [],
      ),
    );
    if (!mounted || selection == null) return;
    final editing = _editing;
    final term = editing ? _controller.text.trim() : _submitted;
    setState(() {
      _selectedFilters
        ..clear()
        ..addAll(selection.filters);
      if (term.isEmpty && _selectedFilters.isEmpty) _editing = true;
    });
    if (term.isNotEmpty || _selectedFilters.isNotEmpty) {
      ref.invalidate(searchProvider(_request(term)));
      if (editing) {
        await _submit(term);
      } else if (term.isEmpty) {
        await _remember(term);
      }
    }
    await prefs.setStringList(_customKey, selection.custom);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final palette = context.palette;
    return PopScope(
      canPop: widget.initialQuery != null && !(_editing && _hasResults),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_hasResults)
            ExcludeSemantics(
              excluding: _editing,
              child: IgnorePointer(
                ignoring: _editing,
                child: TickerMode(
                  enabled: !_editing,
                  child: _results(top, palette),
                ),
              ),
            ),
          // Animate the tint and controls inside the blur. Opacity around
          // BackdropFilter would move it to a layer without the source grid.
          AnimatedBuilder(
            animation: _reveal,
            child: _editing ? _editor(palette) : null,
            builder: (context, child) {
              if (child == null &&
                  (_reveal.isDismissed || AppMotion.reduced(context))) {
                return const SizedBox.shrink();
              }
              final t = AppMotion.reduced(context)
                  ? 1.0
                  : AppMotion.curve.transform(_reveal.value);
              return IgnorePointer(
                ignoring: _closing || child == null,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: t == 1
                        ? _editorBlur
                        : ImageFilter.blur(sigmaX: 24 * t, sigmaY: 24 * t),
                    enabled: !MediaQuery.highContrastOf(context) && t > 0,
                    child: child == null
                        ? const SizedBox.expand()
                        : Opacity(
                            opacity: t,
                            alwaysIncludeSemantics: true,
                            child: child,
                          ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _results(double top, AppPalette palette) {
    ref.watch(settingsProvider.select((value) => value.autoTraditionalSearch));
    final request = _request(_submitted);
    final results = ref.watch(searchProvider(request));
    ref.watch(savedSearches);
    ref.watch(shelfHistoryProvider);
    if (_field != null) {
      ref.watch(searchDetailsProvider);
      ref.watch(searchDictionary);
    }
    return Material(
      color: palette.canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) => _resultsView(
                results,
                request,
                top + AppHeader.contentStart + 2,
                constraints.maxWidth,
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
                    onPressed: _close,
                    tooltip: '返回',
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 17,
                    ),
                  ),
                  Expanded(
                    child: Pressable(
                      onTap: () => setState(() => _editing = true),
                      borderRadius: BorderRadius.circular(18),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: palette.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _submitted.isEmpty ? '搜索结果' : _submitted,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _filterButton(),
                  Semantics(
                    button: true,
                    label: '排序，当前${_sort.label}',
                    child: Pressable(
                      onTap: _showSort,
                      borderRadius: BorderRadius.circular(18),
                      child: ExcludeSemantics(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                            maxWidth: 88,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (MediaQuery.textScalerOf(context).scale(14) >
                                    20)
                                  Icon(
                                    Icons.sort_rounded,
                                    size: 21,
                                    color: palette.accent,
                                  )
                                else ...[
                                  Flexible(
                                    child: Text(
                                      _sort.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: palette.accent,
                                      ),
                                    ),
                                  ),
                                  AnimatedRotation(
                                    turns: _sortOpen ? .5 : 0,
                                    duration: AppMotion.time(
                                      context,
                                      AppMotion.release,
                                    ),
                                    curve: AppMotion.curve,
                                    child: Icon(
                                      Icons.expand_more_rounded,
                                      size: 17,
                                      color: palette.accent,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _editor(AppPalette palette) {
    final history = ref.watch(searchHistoryProvider);
    final owner = ref.watch(accountStorageUidProvider);
    final large = MediaQuery.textScalerOf(context).scale(16) > 24;
    final contrast = MediaQuery.highContrastOf(context);
    return Material(
      color: contrast
          ? palette.canvas
          : palette.canvas.withValues(alpha: context.isDark ? .72 : .66),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                16,
                0,
                10,
                AppHeader.contentStart - AppHeader.extent,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          top: AppHeader.paintInset,
                          bottom: AppHeader.paintInset,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: palette.surface.withValues(
                                alpha: contrast ? 1 : .9,
                              ),
                              shape: StadiumBorder(
                                side: contrast
                                    ? BorderSide(color: palette.textSecondary)
                                    : BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller,
                          builder: (context, value, _) => TextField(
                            controller: _controller,
                            focusNode: _focus,
                            textAlignVertical: TextAlignVertical.center,
                            textInputAction: TextInputAction.search,
                            onSubmitted: _submit,
                            style: TextStyle(
                              fontSize: 17,
                              color: palette.textPrimary,
                            ),
                            cursorColor: palette.accent,
                            decoration: InputDecoration(
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.only(right: 12),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                size: 22,
                                color: palette.textSecondary,
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 42,
                                minHeight: AppHeader.extent,
                              ),
                              suffixIcon: value.text.isEmpty
                                  ? null
                                  : IconButton(
                                      onPressed: _clear,
                                      icon: Icon(
                                        Icons.cancel_rounded,
                                        size: 20,
                                        color: palette.textTertiary,
                                        semanticLabel: '清空输入',
                                      ),
                                    ),
                              hintText: large ? '搜索' : '搜索漫画、作者',
                              hintMaxLines: 1,
                              hintStyle: TextStyle(color: palette.textTertiary),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: _close,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, AppHeader.extent),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      foregroundColor: palette.accent,
                      textStyle: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    child: const Text('取消', maxLines: 1),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: ListView(
                primary: false,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom + 16,
                ),
                children: [
                  if (history.isNotEmpty && owner != null)
                    SearchHistoryCard(
                      key: ValueKey(owner),
                      history: history,
                      pinned: ref.read(searchHistoryProvider.notifier).pinned,
                      onPin: (term) => ref
                          .read(searchHistoryProvider.notifier)
                          .toggle(owner, term),
                      onSelect: _submit,
                      onRemove: (term) => ref
                          .read(searchHistoryProvider.notifier)
                          .remove(owner, term),
                      onClear: _confirmClear,
                    ),
                  SubscriptionList(open: _openSaved),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterButton() {
    final palette = context.palette;
    final active = _selectedFilters.isNotEmpty;
    return IconButton(
      onPressed: _showFilters,
      icon: Semantics(
        label: active ? '标签过滤，已选 ${_selectedFilters.length} 项' : '标签过滤',
        excludeSemantics: true,
        child: Badge(
          isLabelVisible: active,
          backgroundColor: palette.accent,
          textColor: palette.onAccent,
          label: Text('${_selectedFilters.length}'),
          child: Icon(
            Icons.tune_rounded,
            size: 20,
            color: active ? palette.accentText : palette.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _resultsView(
    AsyncValue<PagedAlbums<AlbumSummary>> results,
    SearchRequest request,
    double top,
    double width,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    const columns = BrowseFeedView.columns;
    const gap = BrowseFeedView.gap;
    const rowGap = BrowseFeedView.rowGap;
    final cardWidth =
        (width - BrowseFeedView.gridPadding.horizontal - (columns - 1) * gap) /
        columns;
    final extent =
        cardWidth * 4 / 3 +
        12 +
        2 * scaler.scale(BrowseFeedView.titleSize) * 1.3 +
        scaler.scale(BrowseFeedView.authorSize) * 1.2;
    void loadMore() => ref.read(searchProvider(request).notifier).loadMore();
    return results.when(
      loading: () => Semantics(
        label: '正在搜索',
        liveRegion: true,
        child: CustomScrollView(
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          slivers: [
            GridSkeletonSliver(
              mainAxisExtent: extent,
              crossAxisCount: columns,
              crossAxisSpacing: gap,
              mainAxisSpacing: rowGap,
              padding: BrowseFeedView.gridPadding.copyWith(top: top),
            ),
          ],
        ),
      ),
      error: (error, _) => ErrorView(
        message: friendlyError(error),
        onRetry: () => ref.invalidate(searchProvider(request)),
      ),
      data: (page) {
        if (page.items.isEmpty) {
          if (page.hasMore) {
            return PageFooter(progress: page.progress, onLoad: loadMore);
          }
          return EmptyState(
            icon: Icons.search_off_rounded,
            title: '没有找到相关内容',
            actionLabel: request.hasFilters ? '调整筛选' : '修改关键词',
            onAction: request.hasFilters
                ? _showFilters
                : () => setState(() => _editing = true),
          );
        }
        final spec = SavedSearch(
          [
            request.text,
            for (final f in request.filters)
              '${f.mode == TagFilterMode.include ? '+' : '-'}${f.label}',
          ].join(' ').trim(),
          _field,
        );
        final info = _field == null ? null : ref.watch(searchDetailsProvider);
        final dictionary = _field == null
            ? null
            : ref.watch(searchDictionary).value;
        final visible = <AlbumSummary>[];
        int pending = 0;
        for (final item in page.items) {
          final detail = info?.results[item.id];
          final a = detail == null ? item : item.mergeMetadata(detail);
          if (spec.matches(a, dictionary)) {
            visible.add(a);
            continue;
          }
          if (info != null &&
              !info.results.containsKey(a.id) &&
              (_field == SearchField.description && a.description.isEmpty ||
                  _field == SearchField.tags && a.tags.isEmpty ||
                  _field == SearchField.author && a.author.isEmpty)) {
            info.load(a.id);
            pending++;
          }
        }
        final marks = {
          for (final h in ref.watch(shelfHistoryProvider).value ?? [])
            h.album.id as String: h.canResume == true ? '读至第${h.page}页' : '已浏览',
        };
        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (page.canAutoLoad && notification.metrics.extentAfter < 700) {
              loadMore();
            }
            return false;
          },
          child: CustomScrollView(
            key: ValueKey(request),
            primary: false,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: top)),
              SliverToBoxAdapter(
                child: SearchTools(
                  saved: spec,
                  choose: (f) => setState(() => _field = f),
                  skip: _skip,
                  toggle: () => setState(() => _skip = !_skip),
                  ids: [for (final a in visible) a.id],
                ),
              ),
              if (visible.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(pending > 0 ? '正在检查作品信息' : '当前范围内没有匹配结果'),
                    ),
                  ),
                ),
              AlbumGridSliver(
                albums: visible,
                marks: marks,
                skipBlocking: _skip,
                crossAxisCount: columns,
                crossAxisSpacing: gap,
                mainAxisSpacing: rowGap,
                mainAxisExtent: extent,
                showBorder: false,
                titleSize: BrowseFeedView.titleSize,
                authorSize: BrowseFeedView.authorSize,
                onTap: (album) =>
                    context.push('/comic/${album.id}', extra: album),
                padding: BrowseFeedView.gridPadding,
              ),
              if (page.hasMore)
                SliverToBoxAdapter(
                  child: PageFooter(progress: page.progress, onLoad: loadMore),
                ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: MediaQuery.paddingOf(context).bottom + 20,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
