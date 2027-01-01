import '../../core/constants/jm_constants.dart';
import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/utils/json_utils.dart';
import '../../core/models/paged.dart';
import '../../core/network/jm_api_client.dart';
import 'parse_helpers.dart';

typedef WeekIndex = ({Map<String, String> issues, Map<String, String> types});

class BrowseQuery {
  const BrowseQuery({
    required this.category,
    this.order = JmConstants.orderLatest,
    this.time = JmConstants.timeAll,
  });

  final String category;
  final String order;
  final String time;

  @override
  bool operator ==(Object other) {
    return other is BrowseQuery &&
        other.category == category &&
        other.order == order &&
        other.time == time;
  }

  @override
  int get hashCode => Object.hash(category, order, time);

  String get orderParam =>
      time == JmConstants.timeAll ? order : '${order}_$time';
}

class BrowseRepository {
  BrowseRepository(this._api);

  final JmApiClient _api;

  Future<PagedAlbums<AlbumSummary>> browse(BrowseQuery query, int page) async {
    final data = await _api.getJsonMap(
      '/categories/filter',
      query: {
        'page': page,
        'order': '',
        'c': query.category,
        'o': query.orderParam,
      },
    );
    return parseAlbumPage(data, imageHost: _api.state.imageHost, page: page);
  }

  Future<PagedAlbums<AlbumSummary>> latest(int page) =>
      browse(const BrowseQuery(category: '0'), page);

  Future<WeekIndex> weekIndex() async {
    final data = await _api.getJsonMap('/week');
    Map<String, String> options(String key) {
      final rows = data[key];
      if (rows is! List) throw const JmFormatException('周刊目录格式异常');
      final options = <String, String>{};
      for (final row in rows.whereType<Map>()) {
        final id = jString(row['id']).trim();
        if (id.isEmpty) continue;
        options[id] =
            jStringOrNull(row['title']) ??
            jStringOrNull(row['time']) ??
            (id == 'hanman' ? '韩漫' : id);
      }
      if (options.isEmpty) throw const JmFormatException('暂无周刊目录');
      return options;
    }

    final issues = options('categories').entries.toList();
    final issuePattern = RegExp(r'第\s*(\d+)\s*期');
    int? issueNumber(MapEntry<String, String> entry) =>
        int.tryParse(issuePattern.firstMatch(entry.value)?.group(1) ?? '') ??
        int.tryParse(entry.key);
    if (issues.every((entry) => issueNumber(entry) != null)) {
      issues.sort((a, b) => issueNumber(b)!.compareTo(issueNumber(a)!));
    }
    return (
      issues: {
        for (final entry in issues)
          entry.key: switch (issuePattern.firstMatch(entry.value)?.group(1)) {
            final number? => '第$number期',
            null => entry.value,
          },
      },
      types: options('type'),
    );
  }

  Future<PagedAlbums<AlbumSummary>> weekly(
    int page, {
    required String issue,
    required String type,
  }) async {
    final data = await _api.getJson(
      '/week/filter',
      query: {'id': issue, 'type': type, 'page': page - 1},
    );
    return parseAlbumPage(
      data,
      imageHost: _api.state.imageHost,
      page: page,
      pageSize: 20,
    );
  }

  Future<PagedAlbums<AlbumSummary>> search(
    String text,
    int page, {
    String order = JmConstants.orderLatest,
  }) async {
    final data = await _api.getJsonMap(
      '/search',
      query: {
        'search_query': text,
        'page': page,
        'o': order,
        'main_tag': 0,
        't': JmConstants.timeAll,
      },
    );
    final redirectId = jStringOrNull(
      jFirst(data, ['redirect_aid', 'redirectAid', 'redirect_album_id']),
    );
    if (page == 1 &&
        redirectId != null &&
        RegExp(r'^[1-9][0-9]*$').hasMatch(redirectId)) {
      final album = await albumSummary(redirectId);
      return PagedAlbums<AlbumSummary>(
        items: [?album],
        total: album == null ? 0 : 1,
      );
    }
    return parseAlbumPage(data, imageHost: _api.state.imageHost, page: page);
  }

  Future<AlbumSummary?> albumSummary(String albumId) async {
    final data = await _api.getJsonMap('/album', query: {'id': albumId});
    final detail = AlbumDetail.fromJson(data, imageHost: _api.state.imageHost);
    if (detail.id.isEmpty || detail.title.isEmpty) return null;
    return detail.summary;
  }
}
