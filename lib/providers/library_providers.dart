import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors/jm_exception.dart';
import '../core/models/album.dart';
import '../data/local/history_entry.dart';
import '../data/repositories/account_repository.dart';
import '../features/settings/account_controller.dart';
import 'album_filter.dart';
import 'repositories.dart';

final albumDetailProvider = FutureProvider.family<AlbumDetail, String>((
  ref,
  albumId,
) async {
  final detail = await ref.watch(albumRepositoryProvider).detail(albumId);
  if (ref.mounted) {
    final summary = detail.summary;
    updateAlbumChecks(ref, summary);
    ref.read(databaseProvider).rememberDetail(summary).ignore();
  }
  return detail;
}, retry: (_, _) => null);

final isFavoriteProvider = FutureProvider.family<bool, String>((
  ref,
  albumId,
) async {
  final items = ref.watch(favoritesProvider).value;
  if (items != null) return items.any((a) => a.id == albumId);
  final uid = ref.watch(historyUidProvider);
  if (uid != null || ref.watch(accountProvider).isLoading) return false;
  return ref.watch(libraryRepositoryProvider).isFavorite(albumId);
});

// A reopened detail must reflect history edits made while it was off screen.
final albumHistoryProvider = FutureProvider.autoDispose
    .family<HistoryEntry?, String>((ref, albumId) async {
      final uid = ref.watch(historyUidProvider);
      if (uid == null && ref.watch(accountProvider).isLoading) return null;
      return ref.watch(libraryRepositoryProvider).historyFor(uid ?? 0, albumId);
    });

final localFavoritesProvider = FutureProvider<List<AlbumSummary>>(
  (ref) => ref.watch(libraryRepositoryProvider).favorites(),
);

final cachedCloudProvider = FutureProvider.family<List<AlbumSummary>?, int>(
  (ref, uid) => ref.watch(libraryRepositoryProvider).cachedCloudFavorites(uid),
);

// 后台同步的加载或错误状态不替换正在展示的磁盘快照。
final cloudSyncProvider = FutureProvider<void>((ref) async {
  final uid = ref.watch(accountProvider.select((a) => a.value?.id));
  if (uid != null) await ref.watch(favoriteEditorProvider).sync(uid);
}, retry: (_, _) => null);

final favoritesProvider = Provider<AsyncValue<List<AlbumSummary>>>((ref) {
  final uid = ref.watch(historyUidProvider);
  if (uid == null) {
    if (ref.watch(accountProvider).isLoading) return const AsyncLoading();
    return ref.watch(localFavoritesProvider);
  }
  final snapshot = ref.watch(cachedCloudProvider(uid));
  final sync = ref.watch(cloudSyncProvider);
  final cloud = snapshot.value;
  if (cloud != null) return AsyncData(cloud);
  if (snapshot.isLoading || sync.isLoading) return const AsyncLoading();
  if (sync.hasError) {
    return AsyncError(sync.error!, sync.stackTrace!);
  }
  if (snapshot.hasError) {
    return AsyncError(snapshot.error!, snapshot.stackTrace!);
  }
  return const AsyncData([]);
});

Future<void> refreshFavorites(WidgetRef ref) async {
  if (ref.read(historyUidProvider) == null) {
    await ref.refresh(localFavoritesProvider.future).then<void>((_) {});
  } else {
    await ref.refresh(cloudSyncProvider.future).catchError((Object _) {});
  }
}

final favoriteEditorProvider = Provider<FavoriteEditor>(FavoriteEditor.new);

class FavoriteEditor {
  FavoriteEditor(this._ref);

  final Ref _ref;
  Future<void> _pending = Future.value();

  final _syncing = <int, Future<void>>{};

  Future<T> _serialize<T>(Future<T> Function() action) {
    final operation = _pending.then((_) => action());
    _pending = operation.then<void>((_) {}, onError: (Object _) {});
    return operation;
  }

  Future<void> sync(int uid) => _syncing.putIfAbsent(
    uid,
    () =>
        _serialize(() async {
          final albums = await _readCloud(uid);
          await _commit(uid, albums);
        }).whenComplete(() {
          _syncing.remove(uid);
        }),
  );

  void _checkAccount(int? uid) {
    if (!_ref.mounted || _ref.read(accountProvider).value?.id != uid) {
      throw const JmException('收藏操作期间账号已切换，请重试');
    }
  }

  Future<List<AlbumSummary>> _readCloud(
    int uid, {
    Set<String> verifying = const {},
  }) async {
    final account = _ref.read(accountRepositoryProvider);
    final albums = <String, AlbumSummary>{};
    int? total;
    for (var page = 1; ; page++) {
      _checkAccount(uid);
      final result = (await account.cloudPage(
        page: page,
        expectedUid: uid,
      )).albums;
      _checkAccount(uid);
      total ??= result.total;
      if (result.total != total) throw const JmFormatException('云端收藏数量已变化');
      final before = albums.length;
      for (final item in result.items) {
        albums[item.id] = item;
      }
      if (albums.length - before != result.items.length ||
          (total > 0 && albums.length > total)) {
        throw const JmFormatException('云端收藏分页重复');
      }
      if (total > 0 && albums.length == total) break;
      if (!result.hasMore) {
        if (total > 0) throw const JmFormatException('云端收藏不完整');
        break;
      }
      if (albums.length == before) throw const JmFormatException('云端收藏分页异常');
    }
    // 全部分页校验后再保护最近的编辑。当前正在核实的条目只认原始云端结果。
    final recent = await _ref
        .read(libraryRepositoryProvider)
        .recentCloudEdits(uid);
    _checkAccount(uid);
    final missing = <AlbumSummary>[];
    for (final entry in recent.entries) {
      if (verifying.contains(entry.key)) continue;
      final item = entry.value;
      if (item == null) {
        albums.remove(entry.key);
      } else if (!albums.containsKey(entry.key)) {
        missing.add(item);
      }
    }
    return [...missing, ...albums.values];
  }

  Future<void> _commit(
    int uid,
    List<AlbumSummary> albums, {
    Set<String> confirmed = const {},
  }) async {
    _checkAccount(uid);
    final changed = await _ref
        .read(libraryRepositoryProvider)
        .applyCloudSnapshot(uid, albums, confirmed: confirmed);
    if (_ref.mounted && (changed || albums.isEmpty)) {
      _ref.invalidate(cachedCloudProvider(uid));
    }
  }

  Future<bool> setFavorite(AlbumSummary album, bool desired) async {
    final failures = await _enqueue([album], desired, singleEdit: true);
    final error = failures[album.id];
    if (error != null) throw error;
    return desired;
  }

  Future<Map<String, Object>> removeFavorites(List<AlbumSummary> albums) =>
      _enqueue(albums, false);

  Future<Map<String, Object>> _enqueue(
    List<AlbumSummary> albums,
    bool desired, {
    bool singleEdit = false,
  }) {
    final account = _ref.read(accountProvider.future);
    return _serialize(
      () async => _edit(albums, desired, (await account)?.id, singleEdit),
    );
  }

  Future<Map<String, Object>> _edit(
    List<AlbumSummary> albums,
    bool desired,
    int? uid,
    bool singleEdit,
  ) async {
    if (albums.isEmpty) return {};
    _checkAccount(uid);
    final local = _ref.read(libraryRepositoryProvider);
    final failures = <String, Object>{};
    final unique = {for (final album in albums) album.id: album};
    Set<String>? cloudIds;
    if (uid != null) {
      final account = _ref.read(accountRepositoryProvider);
      var cloud = await _readCloud(uid);
      cloudIds = cloud.map((a) => a.id).toSet();
      final attempted = <String>{};
      final opposite = <String>{};
      AlbumSummary? acknowledged;
      for (final id in unique.keys) {
        if (cloudIds.contains(id) == desired) continue;
        _checkAccount(uid);
        attempted.add(id);
        try {
          final added = await account.toggleCloudFavorite(id, expectedUid: uid);
          if (added != desired) {
            opposite.add(id);
          } else if (singleEdit) {
            acknowledged = unique[id];
          }
        } catch (error) {
          failures[id] = error;
        }
      }
      final confirmed = <String>{};
      if (attempted.isNotEmpty) {
        // 详情页收到明确的 add/remove 回执即持久化，避免读回超时或旧列表丢掉刚完成的操作。
        final saved = acknowledged;
        if (saved != null) {
          cloud = _withEdit(cloud, saved, desired);
          await _commit(uid, cloud, confirmed: {saved.id});
        }
        Future<Set<String>> verify() async {
          try {
            cloud = await _readCloud(uid, verifying: attempted);
          } on JmException {
            _checkAccount(uid);
            if (saved == null) rethrow;
            cloud = _withEdit(cloud, saved, desired);
          }
          return cloud.map((a) => a.id).toSet();
        }

        var ids = await verify();
        final mismatch = attempted
            .where((id) => ids.contains(id) != desired)
            .toSet();
        if (mismatch.isNotEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          ids = await verify();
        }
        // 仅明确的反向回执且两次读回均确认反向时纠正一次。超时或未知回执不重发。
        final corrections = opposite
            .intersection(mismatch)
            .where((id) => ids.contains(id) != desired)
            .toList();
        for (final id in corrections) {
          _checkAccount(uid);
          try {
            await account.toggleCloudFavorite(id, expectedUid: uid);
          } catch (error) {
            failures[id] = error;
          }
        }
        if (corrections.isNotEmpty) ids = await verify();
        if (saved != null && ids.contains(saved.id) != desired) {
          cloud = _withEdit(cloud, saved, desired);
          ids = cloud.map((a) => a.id).toSet();
        }
        cloudIds = ids;
        confirmed.addAll(attempted.where((id) => ids.contains(id) == desired));
      }
      await _commit(uid, cloud, confirmed: confirmed);
    }
    for (final album in unique.values) {
      _checkAccount(uid);
      if (cloudIds != null && cloudIds.contains(album.id) != desired) {
        failures.putIfAbsent(album.id, () => const JmException('云端收藏尚未同步，请重试'));
        continue;
      }
      try {
        if (uid == null) {
          if (desired) {
            await local.addFavorite(album);
          } else {
            await local.removeFavorite(album.id);
          }
        }
        failures.remove(album.id);
      } catch (error) {
        failures[album.id] = error;
      }
    }
    if (_ref.mounted && uid == null) _ref.invalidate(localFavoritesProvider);
    return failures;
  }

  List<AlbumSummary> _withEdit(
    List<AlbumSummary> albums,
    AlbumSummary album,
    bool desired,
  ) => [
    if (desired) album,
    for (final item in albums)
      if (item.id != album.id) item,
  ];
}

final historyProvider = FutureProvider.autoDispose
    .family<List<HistoryEntry>, int?>(
      (ref, uid) => ref.watch(libraryRepositoryProvider).history(uid ?? 0),
    );

final historyUidProvider = Provider<int?>(
  (ref) => ref.watch(accountProvider.select((a) => a.value?.id)),
);
// Keep the current account's pull active without building the shelf or
// rebuilding navigation whenever a chapter is reported.
final automaticHistoryProvider = Provider.autoDispose<void>((ref) {
  final uid = ref.watch(accountStorageUidProvider);
  if (uid != null && uid > 0) ref.watch(cloudHistoryProvider(uid).future);
});

final historySyncProvider = Provider<HistorySync>(HistorySync.new);

typedef _PendingRead = ({String chapter, bool reported});

class HistorySync {
  HistorySync(this._ref);
  final Ref _ref;
  Future<void> _pending = Future.value();
  Future<void> get pending => _pending;
  final _reported = <(int, String)>{};

  // Keep writes ordered without making a failed request block later reads.
  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  bool _active(int uid) =>
      uid > 0 && _ref.mounted && _ref.read(historyUidProvider) == uid;

  String _key(int uid) => 'history.pending.$uid';
  Map<String, _PendingRead> _queue(int uid) {
    final result = <String, _PendingRead>{};
    final stored = _ref.read(prefsProvider).getStringList(_key(uid));
    for (final pair in stored ?? const <String>[]) {
      final parts = pair.split(':');
      // 旧版仅存作品和章节，缺少成功回执时按待提交处理。
      if (parts.length != 2 && !(parts.length == 3 && parts.last == 'sent')) {
        continue;
      }
      if (_valid(parts[0]) && _valid(parts[1])) {
        result[parts[0]] = (chapter: parts[1], reported: parts.length == 3);
      }
    }
    return result;
  }

  Future<void> _save(int uid, Map<String, _PendingRead> queue) async {
    if (!await _ref.read(prefsProvider).setStringList(_key(uid), [
      for (final e in queue.entries)
        '${e.key}:${e.value.chapter}${e.value.reported ? ':sent' : ''}',
    ])) {
      throw const JmException('历史同步队列保存失败');
    }
  }

  bool _valid(String id) => (int.tryParse(id) ?? 0) > 0;

  // Only a displayed chapter is reported, never a preloaded document.
  void opened(Future<int> owner, String albumId, String chapterId) {
    if (!_valid(albumId) || !_valid(chapterId)) return;
    _serial(() async {
      final uid = await owner;
      if (!_active(uid)) return;
      final removed = hidden(uid);
      if (removed.remove(albumId)) {
        await _ref
            .read(prefsProvider)
            .setStringList(_hiddenKey(uid), removed.toList());
      }
      if (!_active(uid)) return;
      final queue = _queue(uid)..remove(albumId);
      _reported.remove((uid, albumId));
      queue[albumId] = (chapter: chapterId, reported: false);
      await _save(uid, queue);
      if (!_active(uid) || hidden(uid).contains(albumId)) return;
      await _ref.read(accountRepositoryProvider).recordReading(uid, chapterId);
      // A chapter response alone doesn't prove that it reached watch_list.
      if (_active(uid)) {
        queue[albumId] = (chapter: chapterId, reported: true);
        await _save(uid, queue);
        if (!_active(uid)) return;
        _reported.add((uid, albumId));
        _ref.invalidate(cloudHistoryProvider(uid));
      }
    }).ignore();
  }

  // 本地按旧到新排，JM 按新到旧排。连续提交时即使每部都在列表中，
  // 相对顺序仍可能不对。从首个逆序位置重放，不能把后续新读的挤下去。
  Set<String> _outOfOrder(Map<String, _PendingRead> queue, Set<String> remote) {
    final ranks = <String, int>{};
    var index = 0;
    for (final id in remote) {
      ranks[id] = index++;
    }
    final retry = <String>{};
    var previous = ranks.length;
    for (final entry in queue.entries) {
      final rank = ranks[entry.key];
      if (!entry.value.reported || rank == null) continue;
      if (rank > previous || retry.isNotEmpty) retry.add(entry.key);
      previous = rank;
    }
    return retry;
  }

  // The first successful pull seeds missing account-owned history once.
  // Never re-import a book just because it was later deleted on another device.
  Future<bool> reconcile(
    int uid,
    Set<String> remote,
    bool Function() current,
  ) => _serial(() async {
    if (!current() || !_active(uid)) return false;
    final prefs = _ref.read(prefsProvider);
    final marker = 'history.seeded.$uid';
    final first = prefs.getBool(marker) != true;
    final pending = _queue(uid);
    if (!first && pending.isEmpty) return false;
    final queue = <String, _PendingRead>{};
    if (first) {
      final entries = await _ref.read(libraryRepositoryProvider).history(uid);
      if (!current() || !_active(uid)) return false;
      for (final entry in entries.reversed) {
        final id = entry.album.id;
        // 首次导入只补官方列表中没有的旧记录；已在队列中的待补传记录
        // 代表设备后来离线读过，必须优先保留并重新提交。
        if (entry.canResume &&
            _valid(id) &&
            _valid(entry.chapterId) &&
            !pending.containsKey(id) &&
            !remote.contains(id)) {
          queue[id] = (chapter: entry.chapterId, reported: false);
        }
      }
    }
    queue.addAll(pending);
    final excluded = hidden(uid);
    queue.removeWhere((id, _) => excluded.contains(id));
    final retry = _outOfOrder(queue, remote);
    // 顺序未确认时保留对照项，下一次回读仍能识别相同的错序。
    if (retry.isEmpty && queue.values.every((read) => read.reported)) {
      queue.removeWhere((id, read) => read.reported && remote.contains(id));
    }
    await _save(uid, queue);
    if (first) await prefs.setBool(marker, true);
    // A read just reported by this session may take a moment to appear.
    // Wait for a subsequent refresh instead of sending it twice in a row.
    final justReported = _reported.where((key) => key.$1 == uid).toSet();
    _reported.removeAll(justReported);
    final sent = <String, _PendingRead>{};
    for (final e in queue.entries) {
      if (!current() || !_active(uid)) break;
      if (retry.contains(e.key)) {
        // 仅纠序时错开写入，正常阅读和首次补传不额外等待。
        await Future<void>.delayed(const Duration(milliseconds: 1100));
        if (!current() || !_active(uid)) break;
      } else if (justReported.contains((uid, e.key)) ||
          (e.value.reported && remote.contains(e.key))) {
        continue;
      }
      if (hidden(uid).contains(e.key)) continue;
      try {
        await _ref
            .read(accountRepositoryProvider)
            .recordReading(uid, e.value.chapter);
        sent[e.key] = (chapter: e.value.chapter, reported: true);
      } on JmException catch (error) {
        if (error is JmNetworkException || error.code == 401) break;
      }
    }
    if (sent.isEmpty || !_active(uid)) return false;
    await _save(uid, queue..addAll(sent));
    return true;
  });

  Future<bool> confirm(int uid, Set<String> remote) => _serial(() async {
    if (!_active(uid)) return false;
    final queue = _queue(uid);
    if (queue.isEmpty) return false;
    final excluded = hidden(uid);
    queue.removeWhere((id, _) => excluded.contains(id));
    if (_outOfOrder(queue, remote).isNotEmpty) return true;
    queue.removeWhere((id, read) => read.reported && remote.contains(id));
    await _save(uid, queue);
    return false;
  });

  int waiting(int uid) => _queue(uid).length;

  String _hiddenKey(int uid) => 'history.hidden.$uid';
  Set<String> hidden(int uid) =>
      _ref.read(prefsProvider).getStringList(_hiddenKey(uid))?.toSet() ?? {};
  Future<void> hide(int uid, Set<String> ids) async {
    final values = hidden(uid)..addAll(ids);
    await _ref
        .read(prefsProvider)
        .setStringList(_hiddenKey(uid), values.toList());
    if (_ref.mounted) _ref.invalidate(shelfHistoryProvider);
  }
}

// Use a separate provider per account so a late response cannot show another
// user's history. The server provides album metadata, never a resume position.
final cloudHistoryProvider = FutureProvider.autoDispose
    .family<List<AlbumSummary>, int>((ref, uid) async {
      final repo = ref.watch(accountRepositoryProvider);
      final sync = ref.watch(historySyncProvider);
      bool current() => ref.mounted && ref.read(historyUidProvider) == uid;
      Future<Map<String, AlbumSummary>> fetch() async {
        final result = <String, AlbumSummary>{};
        for (var page = 1; ; page++) {
          if (!current()) break;
          final batch = (await repo.cloudPage(
            page: page,
            history: true,
            expectedUid: uid,
          )).albums;
          final before = result.length;
          for (final album in batch.items) {
            result.putIfAbsent(album.id, () => album);
          }
          if (!batch.hasMore ||
              before == result.length ||
              (batch.total > 0 && result.length >= batch.total)) {
            break;
          }
        }
        return result;
      }

      var result = await fetch();
      // 每次联网最多追加一轮纠序，若官方列表仍旧乱序则保留队列。
      for (var pass = 0; pass < 2 && current(); pass++) {
        if (!await sync.reconcile(uid, result.keys.toSet(), current) ||
            !current()) {
          break;
        }
        result = await fetch();
        if (!current() || !await sync.confirm(uid, result.keys.toSet())) break;
      }
      return result.values.toList(growable: false);
    }, retry: (_, _) => null);

List<HistoryEntry> mergeHistory(
  List<HistoryEntry> local,
  List<AlbumSummary> cloud,
  Set<String> hidden,
) {
  final remaining = {for (final entry in local) entry.album.id: entry};
  final ordered = <HistoryEntry>[];
  for (final album in cloud) {
    final entry = remaining.remove(album.id);
    if (entry != null) {
      ordered.add(entry);
    } else if (!hidden.contains(album.id)) {
      ordered.add(
        HistoryEntry(
          album: album,
          chapterId: '',
          chapterName: '',
          page: 0,
          totalPages: 0,
          updatedAt: 0,
        ),
      );
    }
  }
  // Offline reads have no comparable cloud timestamp. Keep them accessible.
  return [...ordered, ...remaining.values];
}

final shelfHistoryProvider = Provider<AsyncValue<List<HistoryEntry>>>((ref) {
  final uid = ref.watch(historyUidProvider);
  if (uid == null && ref.watch(accountProvider).isLoading) {
    return const AsyncLoading();
  }
  final local = ref.watch(historyProvider(uid));
  if (uid == null) return local;
  final remote = ref.watch(cloudHistoryProvider(uid));
  if (!local.hasValue) return local;
  if (remote.value == null) {
    if (local.requireValue.isNotEmpty) return local;
    if (remote.hasError) return AsyncError(remote.error!, remote.stackTrace!);
    return const AsyncLoading();
  }
  return AsyncData(
    mergeHistory(
      local.requireValue,
      remote.requireValue,
      ref.watch(historySyncProvider).hidden(uid),
    ),
  );
});

Future<void> refreshHistory(WidgetRef ref) async {
  final uid = ref.read(historyUidProvider);
  await Future.wait<void>([
    ref.refresh(historyProvider(uid).future).then((_) {}),
    if (uid != null)
      ref
          .refresh(cloudHistoryProvider(uid).future)
          .then((_) {})
          .catchError((Object _) {}),
  ]);
}
