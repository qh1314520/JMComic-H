import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/jm_constants.dart';
import '../../core/models/album.dart';
import '../../core/models/paged.dart';
import '../../data/repositories/browse_repository.dart';
import 'album_feed_controller.dart';

enum CategorySort {
  latest('最新', JmConstants.orderLatest, JmConstants.timeAll),
  likes('最多喜欢', 'tf', JmConstants.timeAll),
  top('总排名', 'mv', JmConstants.timeAll),
  month('月排名', 'mv', JmConstants.timeMonth),
  week('周排名', 'mv', JmConstants.timeWeek);

  const CategorySort(this.label, this.order, this.time);

  final String label;
  final String order;
  final String time;

  String get searchOrder =>
      time == JmConstants.timeAll ? order : '${order}_$time';
}

class CategoryTarget {
  const CategoryTarget({
    required this.label,
    this.category,
    this.query,
    this.key,
  });

  final String label;
  final String? category;
  final String? query;
  final String? key;

  bool get isSearch => query != null;

  String get id => key ?? category ?? query ?? label;

  @override
  bool operator ==(Object other) =>
      other is CategoryTarget &&
      other.label == label &&
      other.category == category &&
      other.query == query &&
      other.key == key;

  @override
  int get hashCode => Object.hash(label, category, query, key);
}

class CategoryFeedQuery {
  const CategoryFeedQuery({required this.target, required this.sort});

  final CategoryTarget target;
  final CategorySort sort;

  @override
  bool operator ==(Object other) =>
      other is CategoryFeedQuery &&
      other.target == target &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(target, sort);
}

const latestFeedQuery = CategoryFeedQuery(
  target: CategoryTarget(label: '全部', category: '0', key: 'cat:all'),
  sort: CategorySort.latest,
);

final categoryFeedProvider =
    AsyncNotifierProvider.family<
      CategoryFeedController,
      PagedAlbums<AlbumSummary>,
      CategoryFeedQuery
    >(CategoryFeedController.new);

class CategoryFeedController extends AlbumFeedController {
  CategoryFeedController(this.query);

  final CategoryFeedQuery query;

  @override
  bool get sortByUpdateTime => query == latestFeedQuery;

  @override
  Future<PagedAlbums<AlbumSummary>> fetchPage(BrowseRepository repo, int page) {
    if (query.target.query != null) {
      return repo.search(
        query.target.query!,
        page,
        order: query.sort.searchOrder,
      );
    }
    return repo.browse(
      BrowseQuery(
        category: query.target.category ?? '0',
        order: query.sort.order,
        time: query.sort.time,
      ),
      page,
    );
  }
}
