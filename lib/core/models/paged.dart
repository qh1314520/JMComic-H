enum PageProgress { idle, loading, failed }

class PagedAlbums<T> {
  const PagedAlbums({
    required this.items,
    this.total = 0,
    this.page = 1,
    this.hasMore = false,
    this.progress = PageProgress.idle,
  });

  final List<T> items;
  final int total;
  final int page;
  final bool hasMore;
  final PageProgress progress;

  bool get canAutoLoad => hasMore && progress == PageProgress.idle;

  PagedAlbums<T> withProgress(PageProgress progress) => PagedAlbums(
    items: items,
    page: page,
    total: total,
    hasMore: hasMore,
    progress: progress,
  );
}
