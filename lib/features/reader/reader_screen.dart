import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/network/route_book.dart';
import '../../core/models/album.dart';
import '../../core/models/reader_document.dart';
import '../../core/services/page_image_provider.dart';
import '../../core/utils/format.dart';
import '../../data/repositories/reader_repository.dart';
import '../../features/settings/settings_controller.dart';
import '../../providers/library_providers.dart';
import '../../providers/repositories.dart';
import '../../ui/theme/app_motion.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/widgets/chapter_list.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/pressable.dart';
import 'reader_controller.dart';
import '../download/download_manager.dart';
import '../download/offline_tools.dart';
import 'reader_preload.dart';
import 'reader_options.dart';
import 'widgets/chapter_edge.dart';
import 'widgets/reader_image.dart';
import 'widgets/reader_page_scrubber.dart';
import 'widgets/reader_settings_panel.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.args});

  final ReaderArgs args;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  static const _volumeChannel = MethodChannel(
    'app.jmcomic.jmcomic_h/reader_volume',
  );
  GlobalKey<_ReaderCanvasState> _canvasKey = GlobalKey<_ReaderCanvasState>();
  ReaderMode? _canvasMode;
  String? _canvasChapterId;
  late final ReaderRequest _request;
  final _progress = ValueNotifier<int>(-1);
  int get _page => _progress.value;
  bool _chromeVisible = true;
  final _barPointers = <int>{};
  Timer? _noticeTimer;
  String? _notice;
  late final _preload = ReaderPreload(_loadPage);
  final _pace = ReadingPace();
  final _elapsed = Stopwatch()..start();
  final _sinceTurn = Stopwatch();
  ReaderDocument? _adjacent;
  bool _landAtEnd = false;
  AlbumChapter? _next;
  String? _preparedId;
  Future<ReaderDocument>? _prepared;
  bool _changing = false;
  bool _showWait = false;
  bool _leaving = false;
  bool _volumeKeysSuspended = false;
  Timer? _volumeRepeat;
  bool _appResumed = true;
  final _brightness = ValueNotifier<double>(1);
  String _clock = '';
  Timer? _clockTimer;
  Timer? _saveTimer;
  ReaderDocument? _document;
  late final ReaderRepository _readerRepository;
  late final ProviderContainer _container;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _volumeChannel.setMethodCallHandler(_onVolumeMethodCall);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncVolumeKeys());
    _container = ProviderScope.containerOf(context, listen: false);
    _readerRepository = ref.read(readerRepositoryProvider);
    _request = ReaderRequest(
      albumId: widget.args.albumId,
      chapterId: widget.args.chapterId,
      albumTitle: widget.args.albumTitle,
      chapterName: widget.args.chapterName,
      coverUrl: widget.args.coverUrl,
    );
    _updateClock();
    _clockTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _updateClock(),
    );
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopVolumeRepeat();
    _volumeChannel.invokeMethod<void>('keepAwake', false).ignore();
    _volumeChannel.setMethodCallHandler(null);
    if (Platform.isAndroid) {
      _volumeChannel.invokeMethod<void>('setEnabled', false).ignore();
    }
    _clockTimer?.cancel();
    _noticeTimer?.cancel();
    _saveTimer?.cancel();
    _preload.clear();
    _progress.dispose();
    _brightness.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    _syncVolumeKeys();
  }

  @override
  void didHaveMemoryPressure() {
    _pace.pressure(_elapsed.elapsedMilliseconds);
    _preload.clear();
  }

  bool get _canTurnByVolume =>
      mounted &&
      _appResumed &&
      !_volumeKeysSuspended &&
      !_leaving &&
      ref.read(settingsProvider).volumePageTurn;

  void _stopVolumeRepeat() {
    _volumeRepeat?.cancel();
    _volumeRepeat = null;
  }

  Future<Object?> _onVolumeMethodCall(MethodCall call) async {
    if (call.method == 'onVolumeKeyUp') {
      _stopVolumeRepeat();
      return null;
    }
    if (call.method != 'onVolumeKey' || !_canTurnByVolume) return null;
    final direction = call.arguments;
    if (direction != 'up' && direction != 'down') return null;
    _stopVolumeRepeat();
    void turn() {
      if (!_canTurnByVolume) {
        _stopVolumeRepeat();
        return;
      }
      if (_changing || _barPointers.isNotEmpty) return;
      _hideChrome();
      unawaited(
        _canvasKey.currentState?.turnByVolume(forward: direction == 'down'),
      );
    }

    // Turn immediately on press. Keep a single cancellable timer and leave
    // room for the longer (300 ms) continuous-mode scroll between ticks.
    _volumeRepeat = Timer(const Duration(milliseconds: 500), () {
      _volumeRepeat = Timer.periodic(
        const Duration(milliseconds: 380),
        (_) => turn(),
      );
      turn();
    });
    turn();
    return null;
  }

  void _syncVolumeKeys() {
    if (!mounted) return;
    _volumeChannel
        .invokeMethod<void>(
          'keepAwake',
          !_leaving &&
              _appResumed &&
              ref.read(readerOptions).contains(ReaderOption.awake),
        )
        .ignore();
    final enabled = _canTurnByVolume;
    if (!enabled) _stopVolumeRepeat();
    if (!Platform.isAndroid || !mounted) return;
    _volumeChannel.invokeMethod<void>('setEnabled', enabled).ignore();
  }

  void _updateClock() {
    final now = DateTime.now();
    final value =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    if (mounted && _clock != value) setState(() => _clock = value);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(readerProvider(_request));
    ref.listen(readerOptions, (_, _) {
      _syncVolumeKeys();
      final current = _document;
      if (current != null && !_leaving) _precache(current, _page);
    });
    ref.listen(settingsProvider.select((s) => s.preloadPages), (_, _) {
      final current = _document;
      if (current != null && !_leaving) _precache(current, _page);
    });
    ref.listen(settingsProvider.select((s) => s.volumePageTurn), (_, _) {
      _syncVolumeKeys();
    });
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _persistAndRefresh();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemBars(Theme.of(context).brightness),
        child: Scaffold(
          backgroundColor: context.palette.canvas,
          body: AnimatedSwitcher(
            duration: AppMotion.time(context, AppMotion.fade),
            reverseDuration: AppMotion.time(context, AppMotion.release),
            switchInCurve: AppMotion.curve,
            switchOutCurve: AppMotion.curve,
            child: async.when(
              data: (document) => KeyedSubtree(
                key: const ValueKey('reader-content'),
                child: _buildReader(document),
              ),
              loading: () => _ChapterLoading(
                key: const ValueKey('reader-loading'),
                args: widget.args,
              ),
              error: (error, _) => KeyedSubtree(
                key: const ValueKey('reader-error'),
                child: _ReaderError(
                  message: friendlyError(error),
                  onRetry: () =>
                      ref.read(readerProvider(_request).notifier).retry(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  (bool, bool, bool)? _geometry;
  Widget _buildReader(ReaderDocument document) {
    final mode = ref.watch(settingsProvider.select((s) => s.readerMode));
    final options = ref.watch(readerOptions);
    final split =
        options.contains(ReaderOption.split) &&
        MediaQuery.orientationOf(context) == Orientation.portrait;
    final geometry = (
      split,
      options.contains(ReaderOption.trim),
      options.contains(ReaderOption.rtl),
    );
    if (_canvasMode != mode ||
        _canvasChapterId != document.chapterId ||
        _geometry != geometry) {
      _geometry = geometry;
      _canvasMode = mode;
      _canvasChapterId = document.chapterId;
      _canvasKey = GlobalKey<_ReaderCanvasState>();
    }
    final initial = _document == null;
    final fresh = _document != document;
    _document = document;
    if (_page < 0) {
      _progress.value = document.initialPage;
      _landAtEnd = _page > 0 && _page == document.pages.length - 1;
    }
    final detailAsync = ref.watch(albumDetailProvider(document.albumId));
    final chapters = detailAsync.value?.chapters ?? const <AlbumChapter>[];
    final currentIndex = chapters.indexWhere(
      (chapter) => chapter.id == document.chapterId,
    );
    final previous = currentIndex > 0 ? chapters[currentIndex - 1] : null;
    final next = currentIndex >= 0 && currentIndex + 1 < chapters.length
        ? chapters[currentIndex + 1]
        : null;
    void turn(bool backwards) {
      if (_changing || _leaving || document != _document || _debouncing) return;
      final target = backwards ? previous : next;
      if (target != null) {
        _goToChapter(document, target, atEnd: backwards);
        return;
      }
      _stopVolumeRepeat();
      _markTurn();
      if (detailAsync.isLoading) {
        _showNotice('正在获取章节');
      } else if (detailAsync.hasError) {
        ref.invalidate(albumDetailProvider(document.albumId));
        _showNotice('正在重试加载章节');
      } else {
        _showNotice(backwards ? '已是第一话' : '已读至最后一话');
      }
    }

    final detail = detailAsync.value;
    if (detail != null && currentIndex >= 0 && _planned != document.chapterId) {
      _planned = document.chapterId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_leaving && document == _document) {
          _offlinePlan(document, detail, chapters, currentIndex);
        }
      });
    }
    if (fresh || next?.id != _next?.id) {
      _next = next;
      if (initial && !document.offline) {
        ref.read(pageCacheProvider).prioritize(document.pages[_page]);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_leaving && document == _document) {
          _precache(document, _page);
          if (fresh) {
            ref
                .read(historySyncProvider)
                .opened(
                  _readerRepository.owner,
                  document.albumId,
                  document.chapterId,
                );
          }
        }
      });
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        _ReaderCanvas(
          key: _canvasKey,
          document: document,
          initialIndex: _page.clamp(0, document.pages.length - 1),
          mode: mode,
          onTap: _toggleChrome,
          onDrag: _hideChrome,
          onPageChanged: (index) => _onPageChanged(document, index),
          landAtEnd: _landAtEnd,
          onAdvance: () => turn(false),
          onRetreat: () => turn(true),
        ),
        if (_showWait)
          const Positioned.fill(
            child: Center(
              child: AppSurface(
                padding: EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder<double>(
              valueListenable: _brightness,
              builder: (_, brightness, _) => ColoredBox(
                color: Colors.black.withValues(alpha: (1 - brightness) * 0.72),
              ),
            ),
          ),
        ),
        if (_notice case final message?)
          IgnorePointer(
            child: SafeArea(
              minimum: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                alignment: const Alignment(0, .24),
                child: Semantics(
                  liveRegion: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xDB18181B),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: _ChromeVisibility(
            visible: _chromeVisible,
            top: true,
            child: _ReaderTopBar(
              document: document,
              clock: _clock,
              number: chapters.length > 1 && currentIndex >= 0
                  ? currentIndex + 1
                  : null,
              onBack: _close,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _ChromeVisibility(
            visible: _chromeVisible,
            // Include the margins and system inset in the hit area. A tap
            // between the floating controls and the screen edge isn't a
            // canvas gesture, nor is a second touch while dragging the thumb.
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _barPointers.add(e.pointer),
              onPointerUp: (e) => _barPointers.remove(e.pointer),
              onPointerCancel: (e) => _barPointers.remove(e.pointer),
              child: ValueListenableBuilder<int>(
                valueListenable: _progress,
                builder: (_, page, _) => _ReaderBottomBar(
                  key: ValueKey((document.chapterId, mode, _chromeVisible)),
                  page: page,
                  total: document.pages.length,
                  document: document,
                  mode: mode,
                  onChapters: () => _showChapters(document, chapters),
                  onSettings: () => _showReadingSettings(),
                  onBrightness: () =>
                      _showReadingSettings(brightnessOnly: true),
                  onToggleMode: () => _setMode(mode.other),
                  onSeek: (index) {
                    if (_changing || _leaving || document != _document) return;
                    _canvasKey.currentState?.seekToPage(index);
                  },
                  onPrevious: previous == null ? null : () => turn(true),
                  onNext: next == null ? null : () => turn(false),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String? _planned;

  Future<void> _offlinePlan(
    ReaderDocument doc,
    AlbumDetail detail,
    List<AlbumChapter> chapters,
    int index,
  ) async {
    if (!ref
        .read(prefsProvider)
        .getKeys()
        .any((k) => k.startsWith('offline.options.'))) {
      return;
    }
    final uid = await _readerRepository.owner;
    if (!mounted ||
        _leaving ||
        doc != _document ||
        (ref.read(historyUidProvider) ?? 0) != uid) {
      return;
    }
    final options = ref.read(offlineOptions(uid));
    if (!options.contains(OfflineOption.smart) &&
        !options.contains(OfflineOption.clean)) {
      return;
    }
    try {
      final actions = ref.read(downloadActionsProvider);
      if (actions.uid == uid) {
        await actions.plan(detail.summary, chapters, index);
      }
    } catch (_) {
      if (mounted && !_leaving) _showNotice('自动离线暂不可用');
    }
  }

  void _onPageChanged(ReaderDocument document, int index) {
    if (_leaving || document != _document || index == _page) return;
    _pace.turn(_elapsed.elapsedMilliseconds);
    _progress.value = index;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), () {
      _save(document, index);
    });
    _precache(document, index);
  }

  void _precache(ReaderDocument document, int index) {
    final next = _next;
    final max = ref.read(settingsProvider).preloadPages;
    final adaptive = ref.read(readerOptions).contains(ReaderOption.adaptive);
    _preload.update(
      document,
      index,
      RouteBook.shared.weak && !document.offline
          ? 1
          : adaptive
          ? _pace.window(
              max,
              _elapsed.elapsedMilliseconds,
              full:
                  imageCache.currentSizeBytes >
                  imageCache.maximumSizeBytes * .9,
            )
          : max,
      next: next == null ? null : () => _prepare(document, next),
    );
  }

  Future<void> _loadPage(
    ReaderDocument document,
    int index,
    bool decode,
  ) async {
    if (!mounted || _leaving) return;
    final cache = ref.read(pageCacheProvider);
    final page = document.pages[index];
    final timer = Stopwatch()..start();
    if (!decode) {
      await cache.load(page, reading: true);
      if (!page.isLocal) _pace.fetched(timer.elapsedMilliseconds);
      return;
    }
    Object? failure;
    await precacheImage(
      JmPageImageProvider(
        page: page,
        albumId: int.tryParse(document.chapterId) ?? 0,
        scrambleId: document.scrambleId,
        cache: cache,
      ),
      context,
      onError: (error, _) => failure = error,
    );
    if (!page.isLocal) _pace.fetched(timer.elapsedMilliseconds);
    if (failure != null) throw failure!;
  }

  Future<ReaderDocument> _prepare(
    ReaderDocument document,
    AlbumChapter chapter,
  ) {
    final adjacent = _adjacent;
    if (adjacent != null && adjacent.chapterId == chapter.id) {
      return Future.value(adjacent);
    }
    if (_preparedId == chapter.id && _prepared != null) return _prepared!;
    _preparedId = chapter.id;
    final load = _readerRepository.load(
      ReaderRequest(
        albumId: document.albumId,
        chapterId: chapter.id,
        albumTitle: document.albumTitle,
        chapterName: chapter.name,
        coverUrl: document.coverUrl,
      ),
    );
    _prepared = load;
    unawaited(
      load.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_prepared, load)) _prepared = null;
        },
      ),
    );
    return load;
  }

  Future<void> _save(ReaderDocument document, int index) async {
    final prefs = _container.read(prefsProvider);
    await _readerRepository.saveProgress(document: document, pageIndex: index);
    if (index == document.pages.length - 1 &&
        prefs.getKeys().any((s) => s.startsWith('offline.options.'))) {
      final uid = await _readerRepository.owner;
      await prefs.setBool(
        'offline.read.$uid.${document.albumId}.${document.chapterId}',
        true,
      );
    }
  }

  void _showNotice(String message) {
    if (_leaving || _notice == message) return;
    _noticeTimer?.cancel();
    setState(() => _notice = message);
    _noticeTimer = Timer(const Duration(milliseconds: 950), _clearNotice);
  }

  void _clearNotice() {
    _noticeTimer?.cancel();
    if (_notice != null && mounted) setState(() => _notice = null);
  }

  void _toggleChrome() {
    if (_barPointers.isNotEmpty || _volumeKeysSuspended || _leaving) return;
    setState(() => _chromeVisible = !_chromeVisible);
  }

  void _hideChrome() {
    if (_barPointers.isNotEmpty || _volumeKeysSuspended || _leaving) return;
    if (_chromeVisible) setState(() => _chromeVisible = false);
  }

  void _setMode(ReaderMode next) {
    if (_leaving || ref.read(settingsProvider).readerMode == next) return;
    final document = _document;
    _landAtEnd =
        document != null && _page > 0 && _page == document.pages.length - 1;
    if (document != null) _precache(document, _page);
    ref.read(settingsProvider.notifier).setReaderMode(next);
  }

  void _close() {
    _saveTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    Navigator.of(context).maybePop();
  }

  void _persistAndRefresh() {
    _leaving = true;
    _clearNotice();
    _syncVolumeKeys();
    _preload.clear();
    _saveTimer?.cancel();
    final document = _document;
    if (document == null || _page < 0) return;
    unawaited(
      _save(document, _page).then((_) {
        _container.invalidate(albumHistoryProvider(document.albumId));
        _container.invalidate(historyProvider);
      }),
    );
  }

  bool get _debouncing =>
      _sinceTurn.isRunning && _sinceTurn.elapsedMilliseconds < 160;

  void _markTurn() => _sinceTurn
    ..reset()
    ..start();

  Future<void> _goToChapter(
    ReaderDocument document,
    AlbumChapter chapter, {
    bool atEnd = false,
  }) async {
    if (_changing || _leaving || document != _document || _debouncing) return;
    _clearNotice();
    _changing = true;
    final wait = Timer(const Duration(milliseconds: 180), () {
      if (mounted && !_leaving) setState(() => _showWait = true);
    });
    try {
      final target = await _prepare(document, chapter);
      if (!mounted || _leaving) return;
      // precacheImage keeps its listener until the end of the frame. Hand off
      // to ReaderImage immediately, including when a page exceeds cache limits.
      final landing = atEnd ? target.pages.length - 1 : 0;
      await _loadPage(
        target,
        landing,
        true,
      ).timeout(const Duration(seconds: 15));
      if (!mounted || _leaving || document != _document) return;
      _saveTimer?.cancel();
      _preload.clear();
      _prepared = null;
      _markTurn();
      _adjacent = document;
      _landAtEnd = atEnd;
      _progress.value = landing;
      ref.read(readerProvider(_request).notifier).openChapter(target);
      unawaited(_save(target, _progress.value));
    } catch (_) {
      _stopVolumeRepeat();
      if (mounted && !_leaving) _showNotice('切章失败，请重试');
    } finally {
      wait.cancel();
      _changing = false;
      if (_showWait && mounted && !_leaving) setState(() => _showWait = false);
    }
  }

  Future<void> _showReadingSettings({bool brightnessOnly = false}) async {
    final wasChromeVisible = _chromeVisible;
    _clearNotice();
    _volumeKeysSuspended = true;
    _syncVolumeKeys();
    setState(() => _chromeVisible = false);
    try {
      await showAppSheet<void>(
        context,
        title: brightnessOnly ? null : '阅读设置',
        child: brightnessOnly
            ? SingleChildScrollView(
                child: ReaderBrightnessControl(brightness: _brightness),
              )
            : ReaderSettingsPanel(
                brightness: _brightness,
                onModeChanged: _setMode,
              ),
      );
    } finally {
      if (mounted) {
        _volumeKeysSuspended = false;
        _syncVolumeKeys();
        setState(() => _chromeVisible = wasChromeVisible);
      }
    }
  }

  Future<void> _showChapters(
    ReaderDocument document,
    List<AlbumChapter> chapters,
  ) async {
    _clearNotice();
    _volumeKeysSuspended = true;
    _syncVolumeKeys();
    try {
      if (chapters.isEmpty) {
        try {
          final detail = await ref.read(
            albumDetailProvider(document.albumId).future,
          );
          if (!mounted) return;
          await _showChapterSheet(document, detail.chapters);
        } catch (_) {
          if (mounted) _showNotice('章节加载失败，请重试');
        }
        return;
      }
      await _showChapterSheet(document, chapters);
    } finally {
      _volumeKeysSuspended = false;
      _syncVolumeKeys();
    }
  }

  Future<void> _showChapterSheet(
    ReaderDocument document,
    List<AlbumChapter> chapters,
  ) async {
    if (!mounted || document != _document) return;
    final items = chapters.isEmpty
        ? [
            AlbumChapter(
              id: document.chapterId,
              name: document.chapterName,
              sort: 1,
            ),
          ]
        : chapters;
    final selected = await showAppSheet<AlbumChapter>(
      context,
      title: '章节',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 378),
        child: Builder(
          builder: (sheet) => ChapterList(
            chapters: items,
            albumTitle: document.albumTitle,
            currentId: document.chapterId,
            currentLabel: '当前',
            scaleRows: true,
            onSelect: (chapter) {
              if (ModalRoute.of(sheet)?.isCurrent != true) return;
              HapticFeedback.selectionClick();
              Navigator.of(sheet).pop(chapter);
            },
          ),
        ),
      ),
    );
    if (!mounted || document != _document) return;
    if (selected != null && selected.id != document.chapterId) {
      _goToChapter(document, selected);
    }
  }
}

class _ReaderCanvas extends StatefulWidget {
  const _ReaderCanvas({
    super.key,
    required this.document,
    required this.initialIndex,
    required this.mode,
    required this.onTap,
    required this.onDrag,
    required this.onPageChanged,
    required this.onAdvance,
    required this.onRetreat,
    required this.landAtEnd,
  });

  final ReaderDocument document;
  final int initialIndex;
  final ReaderMode mode;
  final VoidCallback onTap;
  final VoidCallback onDrag;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onAdvance;
  final VoidCallback onRetreat;
  final bool landAtEnd;

  @override
  State<_ReaderCanvas> createState() => _ReaderCanvasState();
}

class _ReaderCanvasState extends State<_ReaderCanvas> {
  late final ItemScrollController _itemScrollController;
  late final ScrollOffsetController _scrollOffsetController;
  late final ItemPositionsListener _positionsListener;
  PageController? _pageController;
  late final _sheets = List.generate(
    widget.document.pages.length,
    (i) => (i, false),
    growable: true,
  );
  void _spread(int index) {
    if (!mounted || _sheets.contains((index, true))) return;
    final at = _sheets.indexOf((index, false)) + 1;
    final controller = _pageController!;
    if (!controller.hasClients) return;
    final current = controller.page?.round() ?? 0;
    setState(() => _sheets.insert(at, (index, true)));
    if (current >= at ||
        (_endAnchor &&
            current == at - 1 &&
            index == widget.document.pages.length - 1)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            controller.hasClients &&
            controller.page?.round() == current) {
          controller.jumpToPage(current + 1);
        }
      });
    }
  }

  late final bool _endAnchor = widget.landAtEnd;
  late bool _holdLanding = _endAnchor;
  int _touches = 0;
  Offset? _origin;
  bool _rejectTap = false;
  bool _scrolling = false;
  bool _volumeAnimating = false;

  void _pointerDown(PointerDownEvent event) {
    _touches++;
    _origin = _touches == 1 ? event.position : null;
    _rejectTap = _scrolling || _touches > 1;
  }

  void _pointerMove(PointerMoveEvent event) {
    final origin = _origin;
    if (origin == null) return;
    final delta = event.position - origin;
    // A short drag can still qualify as a tap for Flutter's recognizer.
    const tolerance = 8.0;
    if (delta.distanceSquared >= tolerance * tolerance) _rejectTap = true;
    final travel = widget.mode == ReaderMode.continuous ? delta.dy : delta.dx;
    if (travel.abs() >= tolerance) {
      _origin = null;
      widget.onDrag();
    }
  }

  bool _onScroll(ScrollNotification event) {
    if (event.depth != 0) return false;
    if (event is ScrollStartNotification) {
      _scrolling = true;
      if (event.dragDetails != null) {
        _rejectTap = true;
        _origin = null;
        widget.onDrag();
      }
    } else if (event is ScrollEndNotification) {
      // A touch can stop a fling before its down event reaches our Listener.
      // Keep the flag through this dispatch, without delaying the next tap.
      scheduleMicrotask(() => _scrolling = false);
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (widget.mode == ReaderMode.continuous) {
      _itemScrollController = ItemScrollController();
      _scrollOffsetController = ScrollOffsetController();
      _positionsListener = ItemPositionsListener.create();
      _positionsListener.itemPositions.addListener(_reportVerticalPosition);
    } else {
      _pageController = PageController(
        initialPage: widget.initialIndex,
        keepPage: false,
      );
    }
  }

  void seekToPage(int index) {
    if (index < 0 || index >= widget.document.pages.length) return;
    if (widget.mode == ReaderMode.continuous) {
      if (!_itemScrollController.isAttached) return;
      // Several short images may fit on screen. Hold the requested page
      // while their dimensions settle, until the next actual scroll.
      _holdLanding = true;
      _itemScrollController.jumpTo(index: index);
    } else {
      final controller = _pageController;
      if (controller == null || !controller.hasClients) return;
      controller.jumpToPage(_sheets.indexOf((index, false)));
    }
    widget.onPageChanged(index);
  }

  Future<void> turnByVolume({required bool forward}) async {
    if (_volumeAnimating) return;
    _volumeAnimating = true;
    try {
      if (widget.mode != ReaderMode.continuous) {
        final controller = _pageController;
        if (controller == null || !controller.hasClients) return;
        final page = controller.page?.round() ?? widget.initialIndex;
        if (forward && page >= _sheets.length - 1) {
          widget.onAdvance();
        } else if (!forward && page <= 0) {
          widget.onRetreat();
        } else {
          final target = page + (forward ? 1 : -1);
          if (AppMotion.reduced(context)) {
            controller.jumpToPage(target);
            return;
          }
          await controller.animateToPage(
            target,
            duration: AppMotion.selection,
            curve: AppMotion.settle,
          );
        }
        return;
      }

      // A tall first/last image can still have unread content. Only cross
      // chapters when the outer edge of the real image is in the viewport.
      final positions = _positionsListener.itemPositions.value;
      if (positions.isEmpty) return;
      if (forward && positions.any(_atBottom)) {
        widget.onAdvance();
        return;
      }
      if (!forward &&
          positions.any((p) => p.index == 0 && p.itemLeadingEdge >= -.001)) {
        widget.onRetreat();
        return;
      }
      final viewport = MediaQuery.sizeOf(context).height;
      await _scrollOffsetController.animateScroll(
        offset: viewport * .8 * (forward ? 1 : -1),
        // ScrollOffsetController requires a positive duration.
        duration: AppMotion.reduced(context)
            ? const Duration(milliseconds: 1)
            : AppMotion.sheet,
        curve: AppMotion.settle,
      );
    } catch (_) {
      // The scrollable may detach during a route transition.
    } finally {
      _volumeAnimating = false;
    }
  }

  @override
  void dispose() {
    if (widget.mode == ReaderMode.continuous) {
      _positionsListener.itemPositions.removeListener(_reportVerticalPosition);
    }
    _pageController?.dispose();
    super.dispose();
  }

  bool _atBottom(ItemPosition position) =>
      position.index == widget.document.pages.length - 1 &&
      position.itemTrailingEdge <= 1.001;

  void _reportVerticalPosition() {
    // Several short pages can share the viewport while their heights settle.
    // Keep the landing page until the reader actually scrolls away.
    if (_holdLanding) return;
    ItemPosition? first;
    var atEnd = false;
    for (final position in _positionsListener.itemPositions.value) {
      if (position.itemTrailingEdge <= 0 || position.itemLeadingEdge >= 1) {
        continue;
      }
      if (_atBottom(position)) {
        atEnd = true;
      }
      if (first == null || position.itemLeadingEdge < first.itemLeadingEdge) {
        first = position;
      }
    }
    if (first != null) {
      widget.onPageChanged(
        atEnd
            ? widget.document.pages.length - 1
            : first.index.clamp(0, widget.document.pages.length - 1),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Listener(
        onPointerDown: _pointerDown,
        onPointerMove: _pointerMove,
        onPointerUp: (_) => _touches--,
        onPointerCancel: (_) => _touches--,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            if (!_rejectTap && !_scrolling) widget.onTap();
          },
          child: _buildPages(),
        ),
      ),
    );
  }

  Widget _buildPages() {
    final pages = widget.document.pages;
    const physics = ClampingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    );
    return ChapterEdge(
      onAdvance: widget.onAdvance,
      onRetreat: widget.onRetreat,
      continuous: widget.mode == ReaderMode.continuous,
      child: widget.mode != ReaderMode.continuous
          ? PageView.builder(
              controller: _pageController,
              itemCount: _sheets.length,
              physics: physics,
              onPageChanged: (i) => widget.onPageChanged(_sheets[i].$1),
              itemBuilder: (context, i) {
                final (index, second) = _sheets[i];
                return ReaderZoom(
                  key: ValueKey((index, second)),
                  child: ReaderImage(
                    page: pages[index],
                    second: second,
                    onSpread: () => _spread(index),
                    albumId: int.tryParse(widget.document.chapterId) ?? 0,
                    scrambleId: widget.document.scrambleId,
                    fit: BoxFit.contain,
                    expand: true,
                  ),
                );
              },
            )
          : NotificationListener<ScrollUpdateNotification>(
              onNotification: (event) {
                if (event.depth == 0 &&
                    (event.dragDetails != null || _volumeAnimating)) {
                  _holdLanding = false;
                }
                return false;
              },
              child: ScrollablePositionedList.builder(
                padding: EdgeInsets.zero,
                physics: physics,
                itemScrollController: _itemScrollController,
                scrollOffsetController: _scrollOffsetController,
                itemPositionsListener: _positionsListener,
                // Anchor the trailing edge, including for a tall last image.
                initialScrollIndex: _endAnchor
                    ? pages.length
                    : widget.initialIndex,
                initialAlignment: _endAnchor ? 1 : 0,
                itemCount: pages.length + (_endAnchor ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == pages.length) return const SizedBox.shrink();
                  return ReaderImage(
                    page: pages[index],
                    albumId: int.tryParse(widget.document.chapterId) ?? 0,
                    scrambleId: widget.document.scrambleId,
                  );
                },
              ),
            ),
    );
  }
}

class _ChromeVisibility extends StatelessWidget {
  const _ChromeVisibility({
    required this.visible,
    required this.child,
    this.top = false,
  });
  final bool top;

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: visible ? 1.0 : 0.0),
          duration: AppMotion.time(
            context,
            visible ? AppMotion.fade : AppMotion.dismiss,
          ),
          curve: AppMotion.curve,
          child: child,
          builder: (_, t, bar) => Transform.translate(
            offset: Offset(0, (top ? -10 : 10) * (1 - t)),
            child: Opacity(opacity: t, child: bar),
          ),
        ),
      ),
    );
  }
}

class _ReaderTopBar extends StatelessWidget {
  const _ReaderTopBar({
    required this.document,
    required this.clock,
    required this.number,
    required this.onBack,
  });

  final ReaderDocument document;
  final String clock;
  final int? number;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final chapter = chapterDisplayName(
      document.chapterName,
      document.albumTitle,
    );
    final title = number == null
        ? chapter
        : chapter.replaceFirst(RegExp('^第\\s*$number\\s*[话話][\\s·:：—-]*'), '');
    final palette = context.palette;
    return SafeArea(
      bottom: false,
      minimum: const EdgeInsets.fromLTRB(8, 5, 8, 0),
      child: _ReaderBar(
        inset: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            _ReaderIconButton(
              label: '返回',
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: onBack,
              bottomInset: 10,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10, right: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title.isEmpty ? document.albumTitle : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (MediaQuery.textScalerOf(context).scale(14) < 28)
                      Text(
                        number == null ? clock : '第 $number 话 · $clock',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.25,
                          color: palette.textPrimary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Inset only the painted surface. The controls still have 48 dp hit targets.
class _ReaderBar extends StatelessWidget {
  const _ReaderBar({required this.inset, required this.child});
  final EdgeInsets inset;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: Padding(
          padding: inset,
          child: const FloatingSurface(
            borderRadius: 16,
            child: SizedBox.expand(),
          ),
        ),
      ),
      child,
    ],
  );
}

class _ReaderBottomBar extends StatelessWidget {
  const _ReaderBottomBar({
    super.key,
    required this.page,
    required this.total,
    required this.document,
    required this.mode,
    required this.onPrevious,
    required this.onNext,
    required this.onSeek,
    required this.onSettings,
    required this.onBrightness,
    required this.onToggleMode,
    required this.onChapters,
  });

  final int page, total;
  final ReaderDocument document;
  final ReaderMode mode;
  final VoidCallback? onPrevious, onNext;
  final ValueChanged<int> onSeek;
  final VoidCallback onSettings, onToggleMode, onChapters, onBrightness;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(8, 0, 8, 5),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: _ReaderBar(
            inset: EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    _ReaderTextButton(label: '上一话', onTap: onPrevious),
                    Expanded(
                      child: ReaderPageScrubber(
                        page: page,
                        total: total,
                        document: document,
                        onSeek: onSeek,
                      ),
                    ),
                    _ReaderTextButton(label: '下一话', onTap: onNext),
                  ],
                ),
                Row(
                  children: [
                    _ReaderAction(
                      label: '章节',
                      icon: Icons.format_list_bulleted_rounded,
                      onTap: onChapters,
                    ),
                    _ReaderAction(
                      label: '切换至${mode.other.label}',
                      icon: mode == ReaderMode.continuous
                          ? Icons.swap_vert_rounded
                          : Icons.swap_horiz_rounded,
                      onTap: onToggleMode,
                    ),
                    _ReaderAction(
                      label: '亮度',
                      icon: Icons.wb_sunny_outlined,
                      onTap: onBrightness,
                    ),
                    _ReaderAction(
                      label: '阅读设置',
                      icon: Icons.settings_outlined,
                      onTap: onSettings,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReaderAction extends StatelessWidget {
  const _ReaderAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      label: label,
      button: true,
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 48,
          child: Icon(icon, size: 22, color: context.palette.textPrimary),
        ),
      ),
    ),
  );
}

class _ReaderIconButton extends StatelessWidget {
  const _ReaderIconButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.bottomInset = 0,
  });
  final double bottomInset;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    child: Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: SizedBox.square(
        dimension: 48,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Icon(icon, size: 21, color: context.palette.textPrimary),
        ),
      ),
    ),
  );
}

class _ReaderTextButton extends StatelessWidget {
  const _ReaderTextButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        width: 64,
        height: 48,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: onTap == null
                    ? context.palette.textTertiary
                    : context.palette.textPrimary,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ChapterLoading extends StatefulWidget {
  const _ChapterLoading({super.key, required this.args});

  final ReaderArgs args;

  @override
  State<_ChapterLoading> createState() => _ChapterLoadingState();
}

class _ChapterLoadingState extends State<_ChapterLoading>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: AppMotion.sweep,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final chapter = chapterDisplayName(args.chapterName, args.albumTitle);
    final title = args.albumTitle.trim().isEmpty
        ? args.chapterName
        : args.albumTitle;
    return ColoredBox(
      color: context.palette.canvas,
      child: SafeArea(
        top: false,
        child: Stack(
          children: [
            Positioned(
              left: 10,
              top: 6,
              child: SafeArea(
                child: _ReaderIconButton(
                  label: '返回',
                  icon: Icons.arrow_back_ios_new_rounded,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final t = Curves.easeInOut.transform(_controller.value);
                        return _FlippingBook(progress: t);
                      },
                    ),
                    const SizedBox(height: 28),
                    Text(
                      chapter.isEmpty ? title : chapter,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: context.palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FlippingBook extends StatelessWidget {
  const _FlippingBook({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 20,
            child: Transform.rotate(
              angle: -0.06,
              child: _page(context, back: true),
            ),
          ),
          Positioned(
            right: 20,
            child: Transform.rotate(
              angle: 0.05,
              child: _page(context, back: true),
            ),
          ),
          Positioned(
            left: 43,
            child: Transform(
              alignment: Alignment.centerLeft,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.002)
                ..rotateY(-math.pi * 0.92 * progress),
              child: _page(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _page(BuildContext context, {bool back = false}) {
    final palette = context.palette;
    return Container(
      width: 64,
      height: 90,
      decoration: BoxDecoration(
        color: back ? palette.surfaceMuted : palette.surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: palette.border, width: .7),
      ),
      child: CustomPaint(painter: _PageLinesPainter(palette)),
    );
  }
}

class _PageLinesPainter extends CustomPainter {
  const _PageLinesPainter(this.palette);
  final AppPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = palette.accentText
      ..strokeWidth = 1;
    final faint = Paint()
      ..color = palette.border
      ..strokeWidth = 1;
    final x = size.width * 0.18;
    final w = size.width * 0.64;
    for (var i = 0; i < 4; i++) {
      final y = size.height * (0.26 + i * 0.13);
      canvas.drawLine(
        Offset(x, y),
        Offset(x + w * (i == 3 ? 0.55 : 0.9), y),
        i == 0 ? ink : faint,
      );
    }
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.16),
      3,
      Paint()..color = palette.accentText,
    );
  }

  @override
  bool shouldRepaint(_PageLinesPainter oldDelegate) =>
      oldDelegate.palette != palette;
}

class _ReaderError extends StatelessWidget {
  const _ReaderError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 30,
                    color: context.palette.textSecondary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: context.palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(onPressed: onRetry, child: const Text('重试')),
                ],
              ),
            ),
          ),
          Positioned(
            top: 6,
            left: 8,
            child: _ReaderIconButton(
              label: '返回',
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
        ],
      ),
    );
  }
}
