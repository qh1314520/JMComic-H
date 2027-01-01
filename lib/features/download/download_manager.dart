import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:synchronized/synchronized.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/models/download_task.dart';
import '../../core/models/reader_document.dart';
import '../../providers/repositories.dart';
import '../settings/account_controller.dart';
import 'offline_tools.dart';

class DownloadState {
  const DownloadState({this.tasks = const []});

  final List<DownloadTask> tasks;

  List<DownloadTask> get active =>
      tasks.where((task) => task.status.isActive).toList(growable: false);

  List<DownloadTask> get completed => tasks
      .where((task) => task.status == DownloadStatus.complete)
      .toList(growable: false);

  DownloadTask? byId(int id) {
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  DownloadTask? byChapter(String albumId, String chapterId) {
    for (final task in tasks) {
      if (task.albumId == albumId && task.chapterId == chapterId) return task;
    }
    return null;
  }
}

// 恢复登录期间不启动游客队列。切换时直接订阅新队列，避免展示旧的 AsyncValue。
final _downloadQueue = AsyncNotifierProvider.autoDispose
    .family<DownloadManager, DownloadState, int>(DownloadManager.new);

final _ownerProvider = Provider<int?>((ref) {
  final account = ref.watch(accountProvider).asData;
  return account == null ? null : account.value?.id ?? 0;
});

final downloadManagerProvider = Provider<AsyncValue<DownloadState>>((ref) {
  final uid = ref.watch(_ownerProvider);
  if (uid == null) {
    final account = ref.watch(accountProvider);
    if (account.hasError) {
      return AsyncError(account.error!, account.stackTrace!);
    }
    return const AsyncLoading();
  }
  return ref.watch(_downloadQueue(uid));
});

final downloadActionsProvider = Provider.autoDispose<DownloadManager>((ref) {
  final uid = ref.watch(_ownerProvider);
  if (uid == null) throw const JmException('正在恢复账号，请稍后重试');
  return ref.watch(_downloadQueue(uid).notifier);
});

class DownloadManager extends AsyncNotifier<DownloadState> {
  DownloadManager(this.uid);
  final int uid;
  final _enqueueLock = Lock();
  bool get _active => ref.mounted && ref.read(_ownerProvider) == uid;
  final Set<int> _paused = {};
  final Set<int> _removed = {};
  final Map<int, Future<void>> _processing = {};
  bool _running = false;
  int? _first;
  bool _wifi = false;
  bool _wifiOnly = false;
  bool _online = true;
  bool _linkOnline = true;
  bool _hasTransport = true;
  int _networkRevision = 0;
  int _transportRevision = 0;
  int _outages = 0;
  Timer? _reconnectDelay;
  Timer? _retryDelay;
  final Map<int, int> _transportRetries = {};
  final _connectivity = Connectivity();
  static const _transportMethods = MethodChannel(
    'app.jmcomic.jmcomic_h/download_network',
  );
  static final _transportChanges = const EventChannel(
    'app.jmcomic.jmcomic_h/download_network_changes',
  ).receiveBroadcastStream().cast<bool>();

  @override
  Future<DownloadState> build() async {
    _first = ref.read(prefsProvider).getInt('offline.first.$uid');
    _wifiOnly = ref.read(offlineOptions(uid)).contains(OfflineOption.wifi);
    ref.listen(offlineOptions(uid), (_, options) {
      _wifiOnly = options.contains(OfflineOption.wifi);
      _updateOnline();
    });
    final changes = _connectivity.onConnectivityChanged.listen(
      _networkChanged,
      onError: (Object _) {},
    );
    final transportChanges = Platform.isAndroid
        ? _transportChanges.listen(_transportChanged, onError: (Object _) {})
        : null;
    final lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_checkNetwork()),
    );
    ref.onDispose(() {
      unawaited(changes.cancel());
      unawaited(transportChanges?.cancel());
      lifecycle.dispose();
      _reconnectDelay?.cancel();
      _retryDelay?.cancel();
    });
    final database = ref.read(databaseProvider);
    await database.requeueInterruptedDownloads(uid);
    await _checkNetwork();
    _updateOnline();
    final tasks = await database.downloads(uid);
    if (ref.mounted) {
      unawaited(future.then((_) => _pump(), onError: (Object _) {}));
    }
    return DownloadState(tasks: tasks);
  }

  Future<void> _checkNetwork() =>
      Future.wait([_checkLink(), _checkTransport()]);

  Future<void> _checkLink() async {
    final revision = _networkRevision;
    try {
      final results = await _connectivity.checkConnectivity();
      if (ref.mounted && revision == _networkRevision) _networkChanged(results);
    } catch (_) {
      // Keep the last observation if the platform cannot report connectivity.
    }
  }

  Future<void> _checkTransport() async {
    if (!Platform.isAndroid) return;
    final revision = _transportRevision;
    try {
      final connected = await _transportMethods.invokeMethod<bool>(
        'hasTransport',
      );
      if (connected != null && ref.mounted && revision == _transportRevision) {
        _transportChanged(connected);
      }
    } on PlatformException {
      // Keep using the last transport observation.
    } on MissingPluginException {
      // No platform transport monitor is installed.
    }
  }

  void _networkChanged(List<ConnectivityResult> results) {
    _networkRevision++;
    _wifi = results.contains(ConnectivityResult.wifi);
    _linkOnline = results.any((result) => result != ConnectivityResult.none);
    _updateOnline();
  }

  void _transportChanged(bool connected) {
    _transportRevision++;
    _hasTransport = connected;
    _updateOnline();
  }

  void _updateOnline() {
    final online = _linkOnline && _hasTransport && (!_wifiOnly || _wifi);
    if (_online == online) return;
    _online = online;
    _reconnectDelay?.cancel();
    _reconnectDelay = null;
    _retryDelay?.cancel();
    _retryDelay = null;
    if (!online) {
      _outages++;
    } else {
      _transportRetries.clear();
      _reconnectDelay = Timer(const Duration(seconds: 1), () {
        _reconnectDelay = null;
        unawaited(_pump());
      });
    }
  }

  Future<void> reload() async {
    if (!_active) return;
    final tasks = await ref.read(databaseProvider).downloads(uid);
    if (!_active) return;
    state = AsyncData(DownloadState(tasks: tasks));
  }

  Future<void> prioritize(int id) async {
    if (!_active) return;
    _first = id;
    await ref.read(prefsProvider).setInt('offline.first.$uid', id);
    if (_active) unawaited(_pump());
  }

  Future<int> verifyAll() async {
    final list = state.requireValue.completed;
    var broken = 0;
    for (final task in list) {
      if (!_active) break;
      if (await intact(task)) continue;
      if (!_active ||
          _removed.contains(task.id) ||
          state.value?.byId(task.id)?.status != DownloadStatus.complete) {
        continue;
      }
      broken++;
      final queued = task.copyWith(
        status: DownloadStatus.queued,
        donePages: 0,
        error: '',
      );
      await ref.read(databaseProvider).updateDownload(queued);
      _emit(queued);
    }
    if (_active) unawaited(_pump());
    return broken;
  }

  String _autoKey(int id) => 'offline.auto.$uid.$id';
  bool automatic(int id) =>
      ref.read(prefsProvider).getBool(_autoKey(id)) == true;
  void protect(int id) => ref.read(prefsProvider).remove(_autoKey(id)).ignore();
  Future<void> plan(
    AlbumSummary album,
    List<AlbumChapter> chapters,
    int index,
  ) async {
    await future;
    if (!_active || index < 0) return;
    final options = ref.read(offlineOptions(uid));
    if (options.contains(OfflineOption.smart)) {
      final next = chapters
          .skip(index + 1)
          .take(2)
          .where((c) => state.requireValue.byChapter(album.id, c.id) == null)
          .toList();
      await _enqueueLock.synchronized(
        () => _enqueue(album, next, automatic: true),
      );
    }
    if (!_active || !options.contains(OfflineOption.clean)) return;
    final prefs = ref.read(prefsProvider);
    final earlier = chapters.take(index).map((c) => c.id).toSet();
    for (final task in state.requireValue.completed) {
      if (!_active ||
          !ref.read(offlineOptions(uid)).contains(OfflineOption.clean)) {
        return;
      }
      if (task.albumId != album.id ||
          !earlier.contains(task.chapterId) ||
          !automatic(task.id) ||
          prefs.getBool('offline.read.$uid.${album.id}.${task.chapterId}') !=
              true) {
        continue;
      }
      final root = ref.read(appPathsProvider).downloadsDirectory.path;
      if (task.dir != p.join(root, 'uid_$uid', album.id, task.chapterId) ||
          !RegExp(r'^\d+$').hasMatch(album.id) ||
          !RegExp(r'^\d+$').hasMatch(task.chapterId)) {
        continue;
      }
      await remove(task.id);
    }
  }

  Future<void> enqueue(AlbumSummary album, List<AlbumChapter> chapters) =>
      _enqueueLock.synchronized(() => _enqueue(album, chapters));

  Future<void> _enqueue(
    AlbumSummary album,
    List<AlbumChapter> chapters, {
    bool automatic = false,
  }) async {
    if (chapters.isEmpty || !_active) return;
    await future;
    if (!_active) return;
    final database = ref.read(databaseProvider);
    final paths = ref.read(appPathsProvider);

    for (final chapter in chapters) {
      if (!_active) return;
      final existing = state.requireValue.byChapter(album.id, chapter.id);
      if (existing != null) {
        if (automatic) continue;
        protect(existing.id);
      }
      if (existing != null &&
          (existing.status == DownloadStatus.complete ||
              existing.status.isActive ||
              _removed.contains(existing.id))) {
        continue;
      }
      final dir = p.join(
        paths.downloadsDirectory.path,
        'uid_$uid',
        album.id,
        chapter.id,
      );
      if (existing != null) {
        _paused.remove(existing.id);
        final task = existing.copyWith(
          status: DownloadStatus.queued,
          error: '',
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        await database.updateDownload(task);
        _emit(task);
      } else {
        final draft = DownloadTask(
          id: 0,
          uid: uid,
          albumId: album.id,
          chapterId: chapter.id,
          albumTitle: album.title,
          chapterName: chapter.name,
          coverUrl: album.coverUrl,
          totalPages: 0,
          donePages: 0,
          status: DownloadStatus.queued,
          dir: dir,
          createdAt: DateTime.now().millisecondsSinceEpoch,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        final created = await database.createDownload(draft);
        if (_active) {
          if (automatic) {
            await ref.read(prefsProvider).setBool(_autoKey(created.id), true);
          } else {
            protect(created.id);
          }
        }
        _emit(created);
      }
    }
    unawaited(_pump());
  }

  Future<void> pause(int id) async {
    if (!_active) return;
    final task = state.value?.byId(id);
    if (task == null || !task.status.isActive || _removed.contains(id)) return;
    _paused.add(id);
    final paused = task.copyWith(
      status: DownloadStatus.paused,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await ref.read(databaseProvider).updateDownload(paused);
    _emit(paused);
  }

  Future<void> resume(int id) async {
    await _processing[id];
    if (!_active) return;
    final task = state.value?.byId(id);
    if (task == null ||
        _removed.contains(id) ||
        (task.status != DownloadStatus.failed &&
            task.status != DownloadStatus.paused)) {
      return;
    }
    _paused.remove(id);
    _transportRetries.remove(id);
    final queued = task.copyWith(
      status: DownloadStatus.queued,
      error: '',
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await ref.read(databaseProvider).updateDownload(queued);
    _emit(queued);
    unawaited(_pump());
  }

  Future<void> remove(int id) async {
    if (!_active) return;
    final task = state.value?.byId(id);
    if (task == null || task.uid != uid) return;
    final database = ref.read(databaseProvider);
    _paused.add(id);
    _removed.add(id);
    await _processing[id];
    final dir = Directory(task.dir);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await database.deleteDownload(uid, id);
    if (_active) protect(id);
    if (!_active) return;
    final remaining = [...state.value!.tasks]
      ..removeWhere((item) => item.id == id);
    state = AsyncData(DownloadState(tasks: remaining));
  }

  Future<void> retry(int id) => resume(id);

  Future<void> _pump() async {
    if (!_active || _running) return;
    _running = true;
    try {
      while (_active) {
        final current = state.value;
        if (current == null) break;
        DownloadTask? next;
        final preferred = _first == null ? null : current.byId(_first!);
        for (final task in [?preferred, ...current.tasks]) {
          if ((task.status == DownloadStatus.queued ||
                  (task.status == DownloadStatus.waitingForNetwork &&
                      _online &&
                      _reconnectDelay == null &&
                      _retryDelay == null)) &&
              !_paused.contains(task.id) &&
              !_removed.contains(task.id)) {
            next = task;
            break;
          }
        }
        if (next == null) break;
        final work = _process(next);
        _processing[next.id] = work;
        try {
          await work;
        } finally {
          _processing.remove(next.id);
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<void> _process(DownloadTask initial) async {
    final database = ref.read(databaseProvider);
    final cache = ref.read(pageCacheProvider);
    final albums = ref.read(albumRepositoryProvider);

    final startedAtOutage = _outages;
    var task = initial.copyWith(
      status: DownloadStatus.downloading,
      error: '',
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await database.updateDownload(task);
    if (!_paused.contains(task.id)) _emit(task);

    final dir = Directory(task.dir);
    try {
      await dir.create(recursive: true);
      _checkPaused(task.id);
      _requireNetwork();

      final template = await albums.template(task.chapterId);
      final pages = template.imageUrls;
      _checkPaused(task.id);
      final files = template.imageFileNames.map(p.basename).toList();
      var retained = 0;
      while (retained < initial.donePages && retained < files.length) {
        final file = File(p.join(dir.path, files[retained]));
        if (!await validImage(file)) break;
        retained++;
      }
      _checkPaused(task.id);
      task = task.copyWith(totalPages: pages.length, donePages: retained);
      await database.updateDownload(task);
      if (!_paused.contains(task.id)) _emit(task);

      for (var index = retained; index < pages.length; index++) {
        _checkPaused(task.id);
        _requireNetwork();
        final file = File(p.join(dir.path, files[index]));
        if (!await validImage(file)) {
          _requireNetwork();
          final source = ReaderPageSource(index: index, url: pages[index]);
          var bytes = await cache.load(source);
          _checkPaused(task.id);
          _requireNetwork();
          _checkPaused(task.id);
          final path = p.join(dir.path, files[index]);
          final partial = File('$path.part');
          await partial.writeAsBytes(bytes);
          if (!await validImage(partial)) {
            _checkPaused(task.id);
            _requireNetwork();
            bytes = await cache.repair(source, bytes);
            await partial.writeAsBytes(bytes);
            if (!await validImage(partial)) {
              throw const JmFormatException('下载图片校验失败');
            }
          }
          _checkPaused(task.id);
          await partial.rename(path);
        }
        _transportRetries.remove(task.id);

        task = task.copyWith(
          donePages: index + 1,
          totalPages: pages.length,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        await database.updateDownload(task);
        if (!_paused.contains(task.id)) _emit(task);
      }

      _checkPaused(task.id);
      final manifest = DownloadManifest(
        albumId: task.albumId,
        chapterId: task.chapterId,
        albumTitle: task.albumTitle,
        chapterName: task.chapterName,
        coverUrl: task.coverUrl,
        scrambleId: template.scrambleId,
        files: files,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
      final manifestFile = File(p.join(dir.path, 'manifest.json'));
      await manifestFile.writeAsString(jsonEncode(manifest.toJson()));

      task = task.copyWith(
        status: DownloadStatus.complete,
        donePages: pages.length,
        totalPages: pages.length,
        manifestPath: manifestFile.path,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await database.updateDownload(task);
      _emit(task);
    } catch (error) {
      if (!_active) return;
      if (error is JmNetworkException && !_paused.contains(task.id)) {
        await _checkNetwork();
        // An in-flight request can fail before the OS publishes loss of the
        // default network. Give that observation time to catch up.
        if (_online && _outages == startedAtOutage) {
          await Future<void>.delayed(const Duration(seconds: 2));
          if (_active) await _checkNetwork();
        }
      }
      if (!_active) return;
      if (_removed.contains(task.id)) return;
      final paused = error is _DownloadPaused || _paused.contains(task.id);
      final retries = _transportRetries[task.id] ?? 0;
      final retryTransport = error is JmTransportException && retries < 3;
      final waiting =
          error is _DownloadOffline ||
          retryTransport ||
          (error is JmNetworkException &&
              (!_online || _outages != startedAtOutage));
      if (!paused && retryTransport && _online) {
        _transportRetries[task.id] = retries + 1;
        _retryDelay ??= Timer(Duration(seconds: 2 << retries), () {
          _retryDelay = null;
          unawaited(_pump());
        });
      }
      task = task.copyWith(
        status: paused
            ? DownloadStatus.paused
            : waiting
            ? DownloadStatus.waitingForNetwork
            : DownloadStatus.failed,
        error: paused || waiting ? '' : friendlyError(error),
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await database.updateDownload(task);
      if (paused || !_paused.contains(task.id)) _emit(task);
    }
  }

  void _requireNetwork() {
    if (!_online) throw const _DownloadOffline();
  }

  void _checkPaused(int id) {
    if (!_active || _paused.contains(id)) throw const _DownloadPaused();
  }

  void _emit(DownloadTask task) {
    if (!_active || task.uid != uid || _removed.contains(task.id)) return;
    final current = state.value;
    if (current == null) return;
    final tasks = [...current.tasks];
    _replaceInList(tasks, task);
    state = AsyncData(DownloadState(tasks: tasks));
  }

  void _replaceInList(List<DownloadTask> list, DownloadTask task) {
    final index = list.indexWhere((item) => item.id == task.id);
    if (index >= 0) {
      list[index] = task;
    } else {
      list.insert(0, task);
    }
  }
}

class _DownloadPaused implements Exception {
  const _DownloadPaused();
}

class _DownloadOffline implements Exception {
  const _DownloadOffline();
}
