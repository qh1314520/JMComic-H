import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/pressable.dart';
import 'search_filters.dart';

typedef FilterSelection = ({
  Map<String, TagFilterMode> filters,
  List<String> custom,
});

class SearchFilterSheet extends StatefulWidget {
  const SearchFilterSheet({
    super.key,
    required this.filters,
    required this.custom,
  });

  final Map<String, TagFilterMode> filters;
  final List<String> custom;

  @override
  State<SearchFilterSheet> createState() => _SearchFilterSheetState();
}

class _SearchFilterSheetState extends State<SearchFilterSheet> {
  static const _presets = ['同人', '單本', '短篇', 'NTR', '純愛', '全彩', '漢化'];
  late final _draft = Map.of(widget.filters);
  late final _custom = widget.custom.toSet();
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _cycle(String label) => setState(() {
    switch (_draft[label]) {
      case null:
        _draft[label] = TagFilterMode.include;
      case TagFilterMode.include:
        _draft[label] = TagFilterMode.exclude;
      case TagFilterMode.exclude:
        _draft.remove(label);
    }
  });

  void _add() {
    final tag = _input.text.trim().replaceFirst(RegExp(r'^[+\-−]+'), '').trim();
    if (tag.isEmpty) return;
    setState(() {
      if (!_presets.contains(tag)) _custom.add(tag);
      _draft[tag] = TagFilterMode.include;
    });
    _input.clear();
  }

  Widget _chip(String label, {bool remove = false, bool custom = false}) {
    final palette = context.palette;
    final mode = _draft[label];
    final color = switch (mode) {
      TagFilterMode.include => palette.onAccent,
      TagFilterMode.exclude =>
        context.isDark ? const Color(0xFFFDA4AF) : const Color(0xFF991B1B),
      null => palette.textPrimary,
    };
    final excludeFill = context.isDark
        ? const Color(0xFF421E27)
        : const Color(0xFFFFE4E6);
    final sign = switch (mode) {
      TagFilterMode.include => '+ 包含 · ',
      TagFilterMode.exclude => '− 排除 · ',
      null => '',
    };
    void activate() =>
        remove ? setState(() => _draft.remove(label)) : _cycle(label);
    void delete() => setState(() {
      _custom.remove(label);
      _draft.remove(label);
    });
    final chip = Semantics(
      button: true,
      label: remove
          ? '移除 $label'
          : '$label${switch (mode) {
              TagFilterMode.include => '，包含',
              TagFilterMode.exclude => '，排除',
              null => '，未选择',
            }}',
      excludeSemantics: true,
      onTap: activate,
      onLongPress: custom ? delete : null,
      child: Pressable(
        onTap: activate,
        onLongPress: custom ? delete : null,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: switch (mode) {
                TagFilterMode.include => palette.accent,
                TagFilterMode.exclude => excludeFill,
                null => palette.surfaceMuted,
              },
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              '${remove
                  ? sign
                  : mode == null
                  ? ''
                  : sign[0]}$label${remove ? ' ×' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontWeight: mode == null ? FontWeight.w500 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
    if (!custom) return chip;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: chip),
        IconButton(
          tooltip: '删除 $label',
          onPressed: delete,
          icon: const Icon(Icons.close_rounded, size: 16),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Text(
                '点击标签切换包含、排除或取消',
                style: TextStyle(color: palette.textSecondary, fontSize: 13),
              ),
              if (_draft.isNotEmpty) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 0,
                  children: [
                    for (final label in _draft.keys) _chip(label, remove: true),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AppSurface(
                      borderRadius: 18,
                      color: palette.surface,
                      child: TextField(
                        textInputAction: TextInputAction.done,
                        controller: _input,
                        maxLength: 24,
                        decoration: InputDecoration(
                          hintText: '自定义标签',
                          hintStyle: TextStyle(color: palette.textTertiary),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          counterText: '',
                          isDense: true,
                        ),
                        onSubmitted: (_) => _add(),
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: context.accentText,
                    ),
                    onPressed: _add,
                    child: const Text('添加'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 0,
                children: [
                  for (final label in _presets) _chip(label),
                  for (final label in _custom)
                    if (!_presets.contains(label)) _chip(label, custom: true),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _draft.isEmpty ? null : () => setState(_draft.clear),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: palette.textPrimary,
                  side: BorderSide(color: palette.border),
                  shape: const StadiumBorder(),
                ),
                child: const Text('清除'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => Navigator.pop(context, (
                  filters: Map<String, TagFilterMode>.of(_draft),
                  custom: _custom.toList(),
                )),
                child: const Text('应用'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
