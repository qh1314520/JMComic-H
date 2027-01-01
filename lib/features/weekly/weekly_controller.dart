import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/album.dart';
import '../../core/models/paged.dart';
import '../../data/repositories/browse_repository.dart';
import '../browse/album_feed_controller.dart';

final weeklyProvider =
    AsyncNotifierProvider.autoDispose<
      WeeklyController,
      PagedAlbums<AlbumSummary>
    >(WeeklyController.new);

class WeeklyController extends AlbumFeedController {
  WeekIndex? index;
  String? issue;

  // Weekly issues end on a repeated page; category feeds can skip gaps.
  @override
  bool get stopOnDuplicatePage => true;

  @override
  Future<PagedAlbums<AlbumSummary>> fetchPage(
    BrowseRepository repo,
    int page,
  ) async {
    final catalog = index ??= await repo.weekIndex();
    issue ??= catalog.issues.keys.first;
    return repo.weekly(page, issue: issue!, type: catalog.types.keys.first);
  }

  @override
  Future<bool> refresh({String? issueId}) {
    if (issueId != null || !state.hasValue) {
      issue = issueId ?? issue;
      state = const AsyncLoading();
    }
    return super.refresh();
  }
}
