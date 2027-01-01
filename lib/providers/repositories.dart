import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_state_store.dart';
import '../core/network/domain_resolver.dart';
import '../core/network/jm_api_client.dart';
import '../core/parsers/chapter_template_parser.dart';
import '../core/services/page_cache.dart';
import '../core/services/cover_cache.dart';
import '../data/local/account_session_store.dart';
import '../data/local/app_database.dart';
import '../data/local/app_paths.dart';
import '../data/repositories/account_repository.dart';
import '../data/repositories/album_repository.dart';
import '../data/repositories/browse_repository.dart';
import '../data/repositories/discovery_repository.dart';
import '../data/repositories/library_repository.dart';
import '../data/repositories/reader_repository.dart';
import '../features/settings/account_controller.dart';

/// 在 `main()` 里用真实实例覆盖。
final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('prefsProvider 必须在 ProviderScope 中覆盖'),
);

final appPathsProvider = Provider<AppPaths>(
  (ref) => throw UnimplementedError('appPathsProvider 必须在 ProviderScope 中覆盖'),
);

final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider 必须在 ProviderScope 中覆盖'),
);

final apiStateStoreProvider = Provider<ApiStateStore>(
  (ref) => ApiStateStore(ref.watch(prefsProvider)),
);

Dio _buildDio({
  Duration connectTimeout = const Duration(seconds: 8),
  Duration receiveTimeout = const Duration(seconds: 25),
}) {
  return Dio(
    BaseOptions(
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
      sendTimeout: const Duration(seconds: 15),
      followRedirects: true,
      maxRedirects: 5,
    ),
  );
}

// 选线成功后，首页可以复用 /setting 已经建立的 HTTPS 连接。
final apiDioProvider = Provider<Dio>((ref) => _buildDio());

final imageDioProvider = Provider<Dio>(
  (ref) => _buildDio(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 40),
  ),
);

final domainResolverProvider = Provider<DomainResolver>(
  (ref) => DomainResolver(
    dio: ref.watch(apiDioProvider),
    store: ref.watch(apiStateStoreProvider),
  ),
);

final apiClientProvider = Provider<JmApiClient>(
  (ref) => JmApiClient(
    dio: ref.watch(apiDioProvider),
    resolver: ref.watch(domainResolverProvider),
    store: ref.watch(apiStateStoreProvider),
  ),
);

final accountSessionStoreProvider = Provider<AccountSessionStore>(
  (ref) => const PlatformAccountSessionStore(),
);

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(
    ref.watch(apiClientProvider),
    ref.watch(accountSessionStoreProvider),
  ),
);

final coverCacheProvider = Provider<CoverCache>(
  (ref) => CoverCache(ref.watch(imageDioProvider), DefaultCacheManager()),
);

/// 仅加载失败的封面订阅。重连或手动重试时无需清空缓存、重建网格。
final coverRetryProvider = NotifierProvider<CoverRetry, int>(CoverRetry.new);

class CoverRetry extends Notifier<int> {
  @override
  int build() => 0;

  void retry() => state++;
}

final pageCacheProvider = Provider<PageCache>(
  (ref) => PageCache(
    uid: ref.watch(accountProvider.select((account) => account.value?.id ?? 0)),
    dio: ref.watch(imageDioProvider),
    cacheDirectory: ref.watch(appPathsProvider).cacheDirectory,
    recentHost: () => ref.read(coverCacheProvider).lastSuccessfulHost,
  ),
);

final albumRepositoryProvider = Provider<AlbumRepository>(
  (ref) => AlbumRepository(
    ref.watch(apiClientProvider),
    const ChapterTemplateParser(),
  ),
);

final discoveryRepositoryProvider = Provider<DiscoveryRepository>(
  (ref) => DiscoveryRepository(ref.watch(apiClientProvider)),
);

final browseRepositoryProvider = Provider<BrowseRepository>(
  (ref) => BrowseRepository(ref.watch(apiClientProvider)),
);

final libraryRepositoryProvider = Provider<LibraryRepository>(
  (ref) => LibraryRepository(ref.watch(databaseProvider)),
);

final readerRepositoryProvider = Provider<ReaderRepository>(
  (ref) => ReaderRepository(
    owner: ref.watch(accountProvider.selectAsync((user) => user?.id ?? 0)),
    albums: ref.watch(albumRepositoryProvider),
    database: ref.watch(databaseProvider),
  ),
);

/// 设置页展示用：当前接口线路。
final apiHostProvider = FutureProvider<String>(
  (ref) => ref.watch(apiClientProvider).resolver.ensureBase(),
);

final imageHostProvider = Provider<String>(
  (ref) => ref.watch(apiStateStoreProvider).imageHost,
);
