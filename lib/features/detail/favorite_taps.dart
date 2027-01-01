import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/album.dart';
import '../../providers/library_providers.dart';
import '../settings/account_controller.dart';

typedef FavoriteKey = ({String albumId, int? uid});

/// null 时显示持久化状态。离开详情页后仍完成已经点击的操作。
final favoriteTapsProvider = NotifierProvider.autoDispose
    .family<FavoriteTaps, bool?, FavoriteKey>(FavoriteTaps.new);

class FavoriteTaps extends Notifier<bool?> {
  FavoriteTaps(this.key);
  final FavoriteKey key;
  int _revision = 0;
  Future<bool>? _writing;

  @override
  bool? build() => null;

  bool get _active =>
      ref.mounted && ref.read(accountProvider).value?.id == key.uid;

  /// 只有最后一次点击返回提示。合并发生在切换请求发出前，已发出的请求必须先确认。
  Future<bool?> toggle(AlbumSummary album, bool displayed) async {
    final keep = ref.keepAlive();
    final revision = ++_revision;
    final target = !(state ?? displayed);
    state = target;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!_active || revision != _revision) return null;
      final pending = _writing;
      if (pending != null) await pending;
      if (!_active || revision != _revision) return null;
      final stored = await ref.read(isFavoriteProvider(key.albumId).future);
      if (!_active || revision != _revision || stored == target) return null;
      final write = _save(album, target);
      _writing = write;
      try {
        final result = await write;
        return _active && revision == _revision ? result : null;
      } finally {
        _writing = null;
      }
    } catch (_) {
      if (!_active || revision != _revision) return null;
      rethrow;
    } finally {
      if (ref.mounted && revision == _revision) state = null;
      keep.close();
    }
  }

  Future<bool> _save(AlbumSummary album, bool target) async {
    final result = await ref
        .read(favoriteEditorProvider)
        .setFavorite(album, target);
    if (!_active) return result;
    // 等待异步快照完成刷新，避免旧心形短暂闪回或被下一次点击用作起点。
    final uid = key.uid;
    if (uid == null) {
      await ref.read(localFavoritesProvider.future);
    } else {
      await ref.read(cachedCloudProvider(uid).future);
    }
    if (_active) await ref.read(isFavoriteProvider(key.albumId).future);
    return result;
  }
}
