import '../../core/constants/jm_constants.dart';
import '../../core/models/album.dart';
import '../../core/models/home_section.dart';
import '../../core/models/paged.dart';
import '../../core/network/jm_api_client.dart';
import '../../core/utils/format.dart';
import 'parse_helpers.dart';

class DiscoveryRepository {
  DiscoveryRepository(this._api);

  final JmApiClient _api;

  Future<List<HomeSection>> homeSections({int page = 1}) async {
    final data = await _api.getJson('/promote', query: {'page': page});
    final list = data is List
        ? data
        : (data is Map ? <dynamic>[data] : const <dynamic>[]);
    final host = _api.state.imageHost;
    return list
        .whereType<Map>()
        .map(
          (item) => HomeSection.fromJson(
            Map<String, dynamic>.from(item),
            imageHost: host,
          ),
        )
        .where(
          (section) => section.type != 'novels' && section.albums.isNotEmpty,
        )
        .toList(growable: false);
  }

  Future<PagedAlbums<AlbumSummary>> sectionPage(
    HomeSection section,
    int page,
  ) async {
    final type = section.type.trim().toLowerCase();
    if (type == 'promote') {
      try {
        final data = await _api.getJsonMap(
          '/promote_list',
          query: {
            'id': section.id.isNotEmpty ? section.id : section.filterValue,
            'page': page,
          },
        );
        return parseAlbumPage(
          data,
          imageHost: _api.state.imageHost,
          page: page,
        );
      } catch (_) {
        // /promote_list 偶尔不可用；用分组标题回退到搜索，避免“查看全部”直接失败。
        final fallback = await _api.getJsonMap(
          '/search',
          query: {
            'search_query': cleanSectionTitle(section.title),
            'page': page,
            'o': JmConstants.orderLatest,
            'main_tag': 0,
            't': JmConstants.timeAll,
          },
        );
        return parseAlbumPage(
          fallback,
          imageHost: _api.state.imageHost,
          page: page,
        );
      }
    }
    if (type == 'category_id' && section.slug.isNotEmpty) {
      final data = await _api.getJsonMap(
        '/categories/filter',
        query: {
          'page': page,
          'order': '',
          'c': section.slug,
          'o': JmConstants.orderLatest,
        },
      );
      return parseAlbumPage(data, imageHost: _api.state.imageHost, page: page);
    }
    final text = section.slug.isNotEmpty ? section.slug : section.title;
    final data = await _api.getJsonMap(
      '/search',
      query: {
        'search_query': text,
        'page': page,
        'o': JmConstants.orderLatest,
        'main_tag': 0,
        't': JmConstants.timeAll,
      },
    );
    return parseAlbumPage(data, imageHost: _api.state.imageHost, page: page);
  }
}
