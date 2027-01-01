import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/repositories.dart';
import '../../ui/widgets/app_sheet.dart';
import 'account_controller.dart';
import 'blocking_controller.dart';

enum SearchField {
  title('标题'),
  author('作者'),
  description('简介'),
  tags('标签');

  const SearchField(this.label);
  final String label;
}

class FieldRule {
  const FieldRule({
    this.exact = false,
    this.allowed = false,
    this.fields = SearchField.values,
  });
  final bool exact, allowed;
  final List<SearchField> fields;
  factory FieldRule.from(Map map) => FieldRule(
    exact: map['exact'] == true,
    allowed: map['allowed'] == true,
    fields: SearchField.values
        .where((f) => (map['fields'] as List).contains(f.name))
        .toList(),
  );
  Map<String, dynamic> toJson() => {
    'exact': exact,
    'allowed': allowed,
    'fields': [for (final f in fields) f.name],
  };
}

final ruleBook = NotifierProvider<RuleBook, Map<String, FieldRule>>(
  RuleBook.new,
);

class RuleBook extends Notifier<Map<String, FieldRule>> {
  @override
  Map<String, FieldRule> build() {
    final uid = ref.watch(accountStorageUidProvider);
    final raw = ref.watch(prefsProvider).getString('rules.$uid');
    if (raw == null || uid == null) return {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, FieldRule.from(v)),
      );
    } catch (_) {
      return {};
    }
  }

  void set(int owner, String term, FieldRule? rule) {
    if (ref.read(accountStorageUidProvider) != owner) return;
    final entries = {...state};
    if (rule == null) {
      entries.remove(term);
    } else {
      entries[term] = rule;
    }
    state = entries;
    ref
        .read(prefsProvider)
        .setString('rules.$owner', jsonEncode(state))
        .ignore();
  }
}

Future<void> editRule(
  BuildContext context,
  WidgetRef ref,
  int owner,
  String word,
) async {
  final current = ref.read(ruleBook)[word] ?? const FieldRule();
  var allowed = current.allowed, exact = current.exact;
  final fields = current.fields.toSet();
  final saved = await showAppSheet<bool>(
    context,
    title: word,
    child: StatefulBuilder(
      builder: (ctx, update) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final f in SearchField.values)
                  FilterChip(
                    label: Text(f.label),
                    selected: fields.contains(f),
                    onSelected: (v) => update(() {
                      if (v) {
                        fields.add(f);
                      } else {
                        fields.remove(f);
                      }
                    }),
                  ),
              ],
            ),
            SwitchListTile(
              title: const Text('精确匹配'),
              subtitle: const Text('匹配完整字段、单个作者或单个标签'),
              value: exact,
              onChanged: (v) => update(() => exact = v),
            ),
            SwitchListTile(
              title: const Text('白名单'),
              subtitle: const Text('命中时优先显示这部作品'),
              value: allowed,
              onChanged: (v) => update(() => allowed = v),
            ),
            FilledButton(
              onPressed: fields.isEmpty ? null : () => Navigator.pop(ctx, true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    ),
  );
  if (saved == true && context.mounted) {
    ref
        .read(ruleBook.notifier)
        .set(
          owner,
          word,
          FieldRule(exact: exact, allowed: allowed, fields: fields.toList()),
        );
  }
}

void blockField(WidgetRef ref, int uid, String word, SearchField field) {
  final key =
      ref
          .read(blockingProvider)
          .words
          .where((e) => e.toLowerCase() == word.toLowerCase())
          .firstOrNull ??
      word;
  ref
      .read(ruleBook.notifier)
      .set(uid, key, FieldRule(exact: true, fields: [field]));
  ref.read(blockingProvider.notifier).add(uid, key);
}
