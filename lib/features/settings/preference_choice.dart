import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/anchored_menu.dart';
import 'settings_group.dart';

/// Short, single-choice preferences anchored to the end of the tapped row.
class PreferenceChoice<T extends Object> extends StatelessWidget {
  const PreferenceChoice({
    super.key,
    required this.title,
    required this.value,
    required this.choices,
    required this.onChanged,
  });
  final String title;
  final T value;
  final List<(T, String)> choices;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SettingsLink(
    title: title,
    choice: true,
    value: choices.firstWhere((entry) => entry.$1 == value).$2,
    onTap: () => _open(context),
  );

  Future<void> _open(BuildContext context) async {
    final p = context.palette;
    Widget option((T, String) entry) {
      final selected = entry.$1 == value;
      return Semantics(
        selected: selected,
        child: Row(
          children: [
            Expanded(
              child: Text(
                entry.$2,
                style: TextStyle(
                  fontSize: 16,
                  color: selected ? p.accentText : p.textPrimary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 22,
              child: selected
                  ? Icon(Icons.check_rounded, color: p.accent, size: 22)
                  : null,
            ),
          ],
        ),
      );
    }

    final media = MediaQuery.of(context);
    final T? result;
    if (media.textScaler.scale(16) > 24 || media.size.shortestSide < 300) {
      result = await showAppSheet<T>(
        context,
        title: title,
        barrierColor: Colors.transparent,
        child: Builder(
          builder: (sheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in choices)
                  InkWell(
                    onTap: () => Navigator.pop(sheet, entry.$1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: option(entry),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    } else {
      final anchor = context.findRenderObject()! as RenderBox;
      final overlay =
          Navigator.of(context).overlay!.context.findRenderObject()!
              as RenderBox;
      result = await Navigator.of(context).push(
        AnchoredMenu<T>(
          context: context,
          pageBuilder: (dialog, animation, _) {
            final window = MediaQuery.of(dialog);
            return LayoutBuilder(
              builder: (context, bounds) {
                if (!anchor.attached || !anchor.hasSize) {
                  return const SizedBox.shrink();
                }
                final row =
                    anchor.localToGlobal(Offset.zero, ancestor: overlay) &
                    anchor.size;
                final safe = EdgeInsets.fromLTRB(
                  window.padding.left + 12,
                  window.padding.top + 8,
                  window.padding.right + 12,
                  math.max(window.viewInsets.bottom, window.padding.bottom) + 8,
                ).deflateRect(Offset.zero & bounds.biggest);
                if (safe.isEmpty) return const SizedBox.shrink();
                const gap = 6.0;
                final below = safe.bottom - row.bottom - gap;
                final above = row.top - gap - safe.top;
                final desired = choices.length * _ChoiceList.extent;
                final up = below < desired && above > below;
                final height = math.min(
                  desired,
                  math.max(0.0, up ? above : below),
                );
                final width = math.min(safe.width, 212.0);
                final right = math.min(
                  safe.right,
                  math.max(row.right - 8, safe.left + width),
                );
                final top = up ? row.top - gap - height : row.bottom + gap;
                return Stack(
                  children: [
                    Positioned(
                      top: top,
                      left: right - width,
                      width: width,
                      height: height,
                      child: MenuReveal(
                        alignment: up
                            ? Alignment.bottomRight
                            : Alignment.topRight,
                        animation: animation,
                        child: Semantics(
                          namesRoute: true,
                          label: title,
                          child: FloatingSurface(
                            borderRadius: 18,
                            child: Material(
                              color: p.surface,
                              child: _ChoiceList(
                                key: ValueKey(height),
                                height: height,
                                selected: choices.indexWhere(
                                  (entry) => entry.$1 == value,
                                ),
                                children: [
                                  for (final entry in choices)
                                    InkWell(
                                      onTap: () {
                                        if (ModalRoute.of(dialog)?.isCurrent ==
                                            true) {
                                          Navigator.pop(dialog, entry.$1);
                                        }
                                      },
                                      child: Ink(
                                        color: entry.$1 == value
                                            ? p.accentSoft
                                            : null,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: option(entry),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      );
    }
    if (context.mounted && result != null && result != value) onChanged(result);
  }
}

/// Keep the current choice visible when a long list reopens near a screen edge.
class _ChoiceList extends StatefulWidget {
  const _ChoiceList({
    super.key,
    required this.height,
    required this.selected,
    required this.children,
  });
  static const extent = 48.0;
  final double height;
  final int selected;
  final List<Widget> children;

  @override
  State<_ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<_ChoiceList> {
  late final _controller = ScrollController(
    initialScrollOffset:
        ((widget.selected + .5) * _ChoiceList.extent - widget.height / 2).clamp(
          0.0,
          math.max(
            0.0,
            widget.children.length * _ChoiceList.extent - widget.height,
          ),
        ),
    keepScrollOffset: false,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: EdgeInsets.zero,
      controller: _controller,
      itemExtent: _ChoiceList.extent,
      children: widget.children,
    );
    if (widget.children.length * _ChoiceList.extent <= widget.height) {
      return list;
    }
    return Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      thickness: 3,
      child: list,
    );
  }
}
