import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/repositories.dart';
import '../settings/account_controller.dart';
import '../settings/rule_book.dart';
import 'search_filters.dart';
import 'search_controller.dart';
import '../../core/models/album.dart';
import '../../core/utils/zh_converter.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_sheet.dart';

class SavedSearch {
  const SavedSearch(
    this.query,
    this.field, {
    this.seen = const [],
    this.fresh = 0,
  });
  final String query;
  final SearchField? field;
  final List<String> seen;
  final int fresh;
  String get label => field == null ? query : '${field!.label} · $query';
  Map toJson() => {
    'q': query,
    'field': field?.name,
    'seen': seen,
    'fresh': fresh,
  };
  factory SavedSearch.from(Map v) => SavedSearch(
    v['q'],
    SearchField.values.where((f) => f.name == v['field']).firstOrNull,
    seen: List<String>.from(v['seen'] ?? []),
    fresh: v['fresh'] ?? 0,
  );
  bool matches(AlbumSummary a, ZhConverter? converter) {
    if (field == null) return true;
    String norm(String t) => (converter?.toSimplified(t) ?? t).toLowerCase();
    final parts = switch (field) {
      SearchField.title => [a.title],
      SearchField.author => [a.author],
      SearchField.description => [a.description],
      SearchField.tags => a.tags,
      _ => <String>[],
    };
    return query
        .split(RegExp(r'\s+'))
        .where((w) => !w.startsWith('+') && !w.startsWith('-'))
        .every((w) => parts.any((t) => norm(t).contains(norm(w))));
  }
}

final savedSearches = NotifierProvider<Subscriptions, List<SavedSearch>>(
  Subscriptions.new,
);

class Subscriptions extends Notifier<List<SavedSearch>> {
  @override
  List<SavedSearch> build() {
    final uid = ref.watch(accountStorageUidProvider);
    if (uid == null) return [];
    try {
      return [
        for (final m in jsonDecode(
          ref.watch(prefsProvider).getString('subscriptions.$uid') ?? '[]',
        ))
          SavedSearch.from(m),
      ];
    } catch (_) {
      return [];
    }
  }

  void set(int owner, SavedSearch item, {bool remove = false}) {
    if (owner != ref.read(accountStorageUidProvider)) return;
    state = [if (!remove) item, ...state.where((s) => s.label != item.label)];
    ref
        .read(prefsProvider)
        .setString('subscriptions.$owner', jsonEncode(state))
        .ignore();
  }

  Future<int> refresh(int uid) async {
    int failed = 0;
    final converter = await ZhConverter.instance;
    for (final s in state.toList()) {
      if (!ref.mounted || uid != ref.read(accountStorageUidProvider)) break;
      try {
        final req = SearchRequest(text: s.query, sort: SearchSort.latest);
        ref.invalidate(searchProvider(req));
        final sub = ref.listen(searchProvider(req), (_, _) {});
        final results = await ref
            .read(searchProvider(req).future)
            .whenComplete(sub.close);
        if (!ref.mounted || !state.contains(s)) continue;
        final ids = results.items
            .where((e) => s.matches(e, converter))
            .map((e) => e.id)
            .toList();
        final count = s.seen.isEmpty
            ? 0
            : ids.takeWhile((id) => !s.seen.contains(id)).length;
        set(
          uid,
          SavedSearch(s.query, s.field, seen: ids, fresh: s.fresh + count),
        );
      } catch (_) {
        failed++;
      }
    }
    return failed;
  }
}

class SubscriptionList extends ConsumerStatefulWidget {
  const SubscriptionList({super.key, required this.open});
  final ValueChanged<SavedSearch> open;
  @override
  ConsumerState<SubscriptionList> createState() => _SubscriptionListState();
}

class _SubscriptionListState extends ConsumerState<SubscriptionList> {
  bool busy = false;
  int failed = 0;
  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(accountStorageUidProvider);
    final list = ref.watch(savedSearches);
    if (uid == null || list.isEmpty) return const SizedBox.shrink();
    final edit = ref.read(savedSearches.notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '订阅与关注',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        setState(() => busy = true);
                        try {
                          failed = await edit.refresh(uid);
                        } finally {
                          if (mounted) setState(() => busy = false);
                        }
                      },
                child: Text(
                  busy
                      ? '检查中…'
                      : failed > 0
                      ? '重试 $failed 项'
                      : '检查更新',
                ),
              ),
            ],
          ),
          for (final item in list)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                item.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: item.fresh == 0
                  ? null
                  : Text(
                      '新增 ${item.fresh} 部',
                      style: TextStyle(color: context.palette.accentText),
                    ),
              onTap: () {
                edit.set(
                  uid,
                  SavedSearch(item.query, item.field, seen: item.seen),
                );
                widget.open(item);
              },
              trailing: IconButton(
                icon: const Icon(
                  Icons.remove_circle_outline,
                  semanticLabel: '取消订阅',
                ),
                onPressed: () => edit.set(uid, item, remove: true),
              ),
            ),
        ],
      ),
    );
  }
}

class SearchTools extends ConsumerWidget {
  const SearchTools({
    super.key,
    required this.saved,
    required this.choose,
    required this.skip,
    required this.toggle,
    required this.ids,
  });
  final SavedSearch saved;
  final ValueChanged<SearchField?> choose;
  final bool skip;
  final VoidCallback toggle;
  final List<String> ids;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(accountStorageUidProvider);
    final subscribed = ref
        .watch(savedSearches)
        .any((s) => s.label == saved.label);
    return SizedBox(
      height: 54,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          TextButton.icon(
            icon: const Icon(Icons.tune_rounded, size: 17),
            label: Text(saved.field?.label ?? '全部字段'),
            onPressed: () async {
              final result = await showAppSheet<int>(
                context,
                title: '搜索范围',
                child: Builder(
                  builder: (ctx) => SingleChildScrollView(
                    child: Column(
                      children: [
                        const Text('空格组合多个关键词，+标签 包含，-标签 排除'),
                        for (final f in [null, ...SearchField.values])
                          ListTile(
                            title: Text(f?.label ?? '全部字段'),
                            trailing: saved.field == f
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () => Navigator.pop(ctx, f?.index ?? -1),
                          ),
                      ],
                    ),
                  ),
                ),
              );
              if (context.mounted && result != null) {
                choose(result == -1 ? null : SearchField.values[result]);
              }
            },
          ),
          if (uid != null)
            TextButton(
              onPressed: () => ref
                  .read(savedSearches.notifier)
                  .set(
                    uid,
                    SavedSearch(saved.query, saved.field, seen: ids),
                    remove: subscribed,
                  ),
              child: Text(subscribed ? '取消订阅' : '订阅搜索'),
            ),
          TextButton(onPressed: toggle, child: Text(skip ? '恢复屏蔽' : '临时取消屏蔽')),
        ],
      ),
    );
  }
}

final searchDictionary = FutureProvider((ref) => ZhConverter.instance);
