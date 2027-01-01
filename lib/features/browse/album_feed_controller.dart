import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/album.dart';
import '../../core/models/paged.dart';
import '../../data/repositories/browse_repository.dart';
import '../../providers/repositories.dart';

abstract class AlbumFeedController
    extends AsyncNotifier<PagedAlbums<AlbumSummary>> {
  Future<PagedAlbums<AlbumSummary>> fetchPage(
    BrowseRepository repository,
    int page,
  );

  bool get sortByUpdateTime => false;
  bool get stopOnDuplicatePage => false;

  bool _loadingMore = false;
  bool _refreshing = false;
  int _generation = 0;

  @override
  Future<PagedAlbums<AlbumSummary>> build() async {
    _loadingMore = false;
    _refreshing = false;
    return _fetch(ref.watch(browseRepositoryProvider), ++_generation);
  }

  Future<PagedAlbums<AlbumSummary>> _fetch(
    BrowseRepository repository,
    int generation, [
    PagedAlbums<AlbumSummary>? current,
  ]) async {
    final items = [...?current?.items];
    var page = current?.page ?? 0;
    var total = current?.total ?? 0;
    // 页码以服务端原始页为准。遇到整页重复或占位项时继续查找，
    // 单次最多取三页；仍无新增时保留下一次上拉的入口。
    const maxPages = 3;
    for (var attempt = 1; ; attempt++) {
      final next = await fetchPage(repository, ++page);
      if (!ref.mounted || generation != _generation) return next;
      if (stopOnDuplicatePage && current == null) return next;
      if (next.total > 0) total = next.total;
      final previousCount = items.length;
      AlbumSummary.appendUnique(items, next.items);
      final added = items.length > previousCount;
      if (added ||
          stopOnDuplicatePage ||
          !next.hasMore ||
          attempt == maxPages) {
        // mr can interleave updates and newly published albums. Sort the
        // merged snapshot, retaining server order for ties and missing dates.
        if (sortByUpdateTime && added) {
          mergeSort(
            items,
            compare: (a, b) => b.updatedAt.compareTo(a.updatedAt),
          );
        }
        return PagedAlbums(
          items: items,
          total: total,
          page: next.page,
          hasMore: next.hasMore && (added || !stopOnDuplicatePage),
        );
      }
    }
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        state.isLoading ||
        _refreshing ||
        _loadingMore ||
        !current.hasMore) {
      return;
    }
    final generation = _generation;
    _loadingMore = true;
    state = AsyncData(current.withProgress(PageProgress.loading));
    try {
      final next = await _fetch(
        ref.read(browseRepositoryProvider),
        generation,
        current,
      );
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(next);
    } catch (_) {
      if (ref.mounted && generation == _generation) {
        state = AsyncData(current.withProgress(PageProgress.failed));
      }
    } finally {
      if (generation == _generation) _loadingMore = false;
    }
  }

  Future<bool> refresh() async {
    final generation = ++_generation;
    _loadingMore = false;
    _refreshing = true;
    final previous = state.value;
    if (previous != null) {
      state = AsyncData(previous.withProgress(PageProgress.idle));
    }
    final result = await AsyncValue.guard(
      () => _fetch(ref.read(browseRepositoryProvider), generation),
    );
    if (!ref.mounted || generation != _generation) return true;
    _refreshing = false;
    if (result.hasError && previous != null) return false;
    state = result;
    return true;
  }
}
