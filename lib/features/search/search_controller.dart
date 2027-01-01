import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/album.dart';
import '../../core/models/paged.dart';
import '../../data/repositories/browse_repository.dart';
import '../../providers/repositories.dart';
import 'search_filters.dart';
import 'search_query_builder.dart';

final searchProvider = AsyncNotifierProvider.autoDispose
    .family<SearchController, PagedAlbums<AlbumSummary>, SearchRequest>(
      SearchController.new,
      retry: (_, _) => null,
    );

class SearchController extends AsyncNotifier<PagedAlbums<AlbumSummary>> {
  SearchController(this.request);
  final SearchRequest request;
  late _SearchSession _session;

  @override
  Future<PagedAlbums<AlbumSummary>> build() async {
    final session = _session = _SearchSession(
      ref.watch(browseRepositoryProvider),
      request.sort,
    );
    final queries = await SearchQueryBuilder.build(request);
    session.sources = queries.map(_Source.new).toList();
    return session.next(null);
  }

  Future<void> loadMore() async {
    final current = state.value;
    final session = _session;
    if (current == null ||
        state.isLoading ||
        session.loading ||
        !current.hasMore) {
      return;
    }
    session.loading = true;
    state = AsyncData(current.withProgress(PageProgress.loading));
    try {
      final next = await session.next(current);
      if (ref.mounted && session == _session) state = AsyncData(next);
    } catch (_) {
      if (ref.mounted && session == _session) {
        state = AsyncData(current.withProgress(PageProgress.failed));
      }
    } finally {
      session.loading = false;
    }
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

/// 分支独立维护服务端页码、已消费名次及尚未展示的页尾。
class _Source {
  _Source(this.term);
  final String term;
  int page = 0;
  int rank = 0;
  int index = 0;
  bool more = true;
  List<AlbumSummary> items = const [];
  bool get needsPage => more && index == items.length;
  bool get active => more || index < items.length;
  AlbumSummary get head => items[index];

  _Source copy() => _Source(term)
    ..page = page
    ..rank = rank
    ..index = index
    ..more = more
    ..items = items;
}

class _SearchSession {
  _SearchSession(this.repository, this.sort);
  final BrowseRepository repository;
  final SearchSort sort;
  late List<_Source> sources;
  bool loading = false;

  Future<void> _fill(_Source source) async {
    final result = await repository.search(
      source.term,
      source.page + 1,
      order: sort.value,
    );
    source.page++;
    source.items = result.items;
    source.index = 0;
    source.more = result.hasMore;
  }

  bool _before(_Source a, _Source b) {
    if (sort == SearchSort.latest && a.head.updatedAt != b.head.updatedAt) {
      return a.head.updatedAt > b.head.updatedAt;
    }
    return a.rank < b.rank;
  }

  Future<PagedAlbums<AlbumSummary>> next(
    PagedAlbums<AlbumSummary>? current,
  ) async {
    // 只在整批成功后提交游标，任一分支失败都不会跳页。
    final draft = sources.map((s) => s.copy()).toList();
    final items = [...?current?.items];
    final start = items.length;
    for (var round = 0; round < 3; round++) {
      await Future.wait(draft.where((s) => s.needsPage).map(_fill));
      final batch = <AlbumSummary>[];
      // 任一分支需要下一页时停止归并，避免另一分支较早的作品抢排。
      while (!draft.any((s) => s.needsPage)) {
        _Source? best;
        for (final source in draft) {
          if (source.active && (best == null || _before(source, best))) {
            best = source;
          }
        }
        if (best == null) break;
        final album = best.head;
        best.index++;
        best.rank++;
        batch.add(album);
      }
      AlbumSummary.appendUnique(items, batch);
      if (items.length - start >= 15 || !draft.any((s) => s.active)) break;
    }
    sources = draft;
    final more = draft.any((s) => s.active);
    return PagedAlbums(
      items: items,
      page: (current?.page ?? 0) + 1,
      total: more ? 0 : items.length,
      hasMore: more,
    );
  }
}
