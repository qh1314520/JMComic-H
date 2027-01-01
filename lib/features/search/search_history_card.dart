import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/pressable.dart';

class SearchHistoryCard extends StatefulWidget {
  const SearchHistoryCard({
    super.key,
    required this.history,
    required this.onSelect,
    required this.onRemove,
    required this.onClear,
    this.onPin,
    this.pinned,
  });

  final List<String> history;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onRemove;
  final VoidCallback onClear;
  final ValueChanged<String>? onPin;
  final bool Function(String)? pinned;

  @override
  State<SearchHistoryCard> createState() => _SearchHistoryCardState();
}

class _SearchHistoryCardState extends State<SearchHistoryCard> {
  bool _removing = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final title = Semantics(
      header: true,
      child: Text(
        '搜索历史',
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: p.textPrimary,
        ),
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_removing)
          IconButton(
            onPressed: () => setState(() => _removing = true),
            icon: Icon(
              Icons.edit_outlined,
              semanticLabel: '编辑搜索历史',
              color: p.textSecondary,
              size: 19,
            ),
          ),
        TextButton(
          onPressed: _removing
              ? () => setState(() => _removing = false)
              : widget.onClear,
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            foregroundColor: p.accent,
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          child: Text(_removing ? '完成' : '清空'),
        ),
      ],
    );
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [title, actions],
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Wrap(
                spacing: 10,
                runSpacing: 2,
                children: [for (final term in widget.history) _chip(term)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String term) {
    final p = context.palette;
    final ink = _removing ? Theme.of(context).colorScheme.error : p.textPrimary;
    final contrast = MediaQuery.highContrastOf(context);
    return Semantics(
      button: true,
      label: _removing ? '删除 $term' : term,
      excludeSemantics: true,
      onTap: () => _activate(term),
      child: Pressable(
        key: ValueKey(term),
        onLongPress: () => widget.onPin?.call(term),
        onTap: () => _activate(term),
        borderRadius: BorderRadius.circular(32),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            constraints: const BoxConstraints(minHeight: 36, minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: ShapeDecoration(
              shape: StadiumBorder(
                side: contrast ? BorderSide(color: ink) : BorderSide.none,
              ),
              color: context.isDark ? p.surfaceMuted : p.surface,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.pinned?.call(term) == true)
                  Icon(Icons.push_pin_rounded, size: 14, color: p.accentText),
                Flexible(
                  child: Text(
                    term,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.3,
                      color: ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (_removing) ...[
                  const SizedBox(width: 5),
                  Icon(Icons.close_rounded, size: 15, color: ink),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _activate(String term) {
    if (_removing) {
      widget.onRemove(term);
    } else {
      widget.onSelect(term);
    }
  }
}
