import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/repositories.dart';
import '../settings/account_controller.dart';

final searchHistoryProvider =
    NotifierProvider<SearchHistoryController, List<String>>(
      SearchHistoryController.new,
    );

class SearchHistoryController extends Notifier<List<String>> {
  static const _max = 10;
  Set<String> _pins = {};
  bool pinned(String text) => _pins.contains(text);
  Future<void> toggle(int owner, String term) async {
    if (ref.read(accountStorageUidProvider) != owner || !state.contains(term)) {
      return;
    }
    if (!_pins.remove(term)) _pins.add(term);
    await _save(owner, state);
  }

  // 旧版 search.history 无归属，原样保留，不能作为任一账号的默认值。
  String _key(int uid) => 'search.history.$uid';

  @override
  List<String> build() {
    final uid = ref.watch(accountStorageUidProvider);
    if (uid == null) return const [];
    _pins = (ref.watch(prefsProvider).getStringList('search.pins.$uid') ?? [])
        .toSet();
    final raw = ref.watch(prefsProvider).get(_key(uid));
    if (raw is! String || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .take(_max + _pins.length)
            .toList(growable: false);
      }
    } catch (_) {
      // 损坏的历史不应影响搜索。
    }
    return const [];
  }

  Future<void> add(String query) async {
    final uid = ref.read(accountStorageUidProvider);
    final text = query.trim();
    if (uid == null || text.isEmpty) return;
    final next = [text, ...state.where((item) => item != text)];
    return _save(uid, next);
  }

  Future<void> remove(int owner, String term) async {
    if (ref.read(accountStorageUidProvider) != owner || !state.contains(term)) {
      return;
    }
    final next = state.where((value) => value != term).toList();
    if (next.isEmpty) return clear(owner);
    return _save(owner, next);
  }

  Future<void> _save(int uid, List<String> next) async {
    // 同步更新内存，落盘回调不能把旧账号的列表写回当前界面。
    _pins.retainAll(next);
    next = [...next.where(pinned), ...next.where((e) => !pinned(e)).take(_max)];
    ref
        .read(prefsProvider)
        .setStringList('search.pins.$uid', _pins.toList())
        .ignore();
    final write = ref
        .read(prefsProvider)
        .setString(_key(uid), jsonEncode(next));
    state = next;
    await write;
  }

  Future<void> clear(int owner) async {
    if (ref.read(accountStorageUidProvider) != owner) return;
    _pins.clear();
    ref.read(prefsProvider).remove('search.pins.$owner').ignore();
    final write = ref.read(prefsProvider).remove(_key(owner));
    state = const [];
    await write;
  }
}
