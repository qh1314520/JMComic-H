import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/category_taxonomy.dart';
import '../../core/network/jm_api_client.dart';
import '../../providers/repositories.dart';

class CategoryTaxonomyRepository {
  CategoryTaxonomyRepository(this._api, this._prefs);

  final JmApiClient _api;
  final SharedPreferences _prefs;

  static const _cacheKey = 'taxonomy.categories.v1';
  static const _assetPath = 'assets/data/categories.json';

  Future<JmTaxonomy> loadLocal() async {
    final cached = _prefs.getString(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        return JmTaxonomy.fromJson(
          (jsonDecode(cached) as Map).cast<String, dynamic>(),
        );
      } catch (_) {
        // 损坏缓存回退内置快照。
      }
    }
    final raw = await rootBundle.loadString(_assetPath);
    return JmTaxonomy.fromJson(
      (jsonDecode(raw) as Map).cast<String, dynamic>(),
    );
  }

  Future<JmTaxonomy> fetchRemote() async {
    final data = await _api.getJsonMap('/categories');
    final taxonomy = JmTaxonomy.fromJson(data);
    if (taxonomy.categories.isNotEmpty) {
      await _prefs.setString(_cacheKey, jsonEncode(data));
    }
    return taxonomy;
  }
}

final categoryTaxonomyRepositoryProvider = Provider<CategoryTaxonomyRepository>(
  (ref) => CategoryTaxonomyRepository(
    ref.watch(apiClientProvider),
    ref.watch(prefsProvider),
  ),
);

final categoryTaxonomyProvider =
    AsyncNotifierProvider<CategoryTaxonomyController, JmTaxonomy>(
      CategoryTaxonomyController.new,
    );

class CategoryTaxonomyController extends AsyncNotifier<JmTaxonomy> {
  @override
  Future<JmTaxonomy> build() async {
    final repo = ref.watch(categoryTaxonomyRepositoryProvider);
    final local = await repo.loadLocal();
    // 首屏立即使用内置/缓存快照，再后台刷新官方完整分类。
    Future<void>(() async {
      try {
        final remote = await repo.fetchRemote();
        if (remote.categories.isNotEmpty) state = AsyncData(remote);
      } catch (_) {
        // 网络不可用时继续使用快照。
      }
    });
    return local;
  }

  Future<void> refresh() async {
    final repo = ref.read(categoryTaxonomyRepositoryProvider);
    try {
      final remote = await repo.fetchRemote();
      if (remote.categories.isNotEmpty) state = AsyncData(remote);
    } catch (_) {
      state = AsyncData(await repo.loadLocal());
    }
  }
}
