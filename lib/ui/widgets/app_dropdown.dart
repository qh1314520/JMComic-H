import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_palette.dart';
import 'app_surface.dart';
import 'app_top_bar.dart';
import 'anchored_menu.dart';

/// A top bar menu that dismisses on an outside tap or system Back.
Future<T?> showAppDropdown<T>(
  BuildContext context, {
  required Map<T, String> options,
  required T? selected,
  String? title,
  double? width,
  int? visibleRows,
}) {
  final selectedIndex = options.keys.toList().indexWhere(
    (key) => key == selected,
  );
  return Navigator.of(context, rootNavigator: true).push(
    AnchoredMenu<T>(
      context: context,
      pageBuilder: (context, animation, _) {
        final size = MediaQuery.sizeOf(context);
        final safe = MediaQuery.paddingOf(context);
        final top = safe.top + AppHeader.extent + 2;
        final maxHeight = math.min(
          size.height * 0.4,
          size.height - top - safe.bottom - 8,
        );
        if (maxHeight < 48) return const SizedBox.shrink();
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 16 + safe.right,
              width: math.min(
                width ?? size.width,
                size.width - 32 - safe.horizontal,
              ),
              child: MenuReveal(
                animation: animation,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: FloatingSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 6,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (title != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                              child: Text(
                                title,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: context.palette.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          Flexible(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: visibleRows == null
                                    ? double.infinity
                                    : visibleRows * _MenuItems.rowHeight,
                              ),
                              child: _MenuItems(
                                selectedIndex: selectedIndex,

                                children: [
                                  for (final entry in options.entries)
                                    Semantics(
                                      selected: entry.key == selected,
                                      child: TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, entry.key),
                                        style: TextButton.styleFrom(
                                          foregroundColor:
                                              context.palette.textPrimary,
                                          backgroundColor: entry.key == selected
                                              ? context.palette.accentSoft
                                              : Colors.transparent,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          minimumSize: const Size(0, 48),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          shape: const StadiumBorder(),
                                        ),
                                        child: Row(
                                          children: [
                                            if (selected != null)
                                              SizedBox(
                                                width: 22,
                                                child: entry.key == selected
                                                    ? Icon(
                                                        Icons.check_rounded,
                                                        size: 18,
                                                        color: context
                                                            .palette
                                                            .accentText,
                                                      )
                                                    : null,
                                              ),
                                            if (selected != null)
                                              const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                entry.value,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: entry.key == selected
                                                      ? context.accentText
                                                      : context
                                                            .palette
                                                            .textPrimary,
                                                  fontWeight:
                                                      entry.key == selected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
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
    ),
  );
}

// Jump to the selected issue before the opening animation becomes visible.
class _MenuItems extends StatefulWidget {
  static const rowHeight = 48.0;
  const _MenuItems({required this.selectedIndex, required this.children});
  final int selectedIndex;
  final List<Widget> children;
  @override
  State<_MenuItems> createState() => _MenuItemsState();
}

class _MenuItemsState extends State<_MenuItems> {
  final _scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || widget.selectedIndex < 1) return;
      final pos = _scroll.position;
      final center =
          (widget.selectedIndex + .5) * _MenuItems.rowHeight -
          pos.viewportDimension / 2;
      _scroll.jumpTo(center.clamp(0.0, pos.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    controller: _scroll,
    itemExtent: _MenuItems.rowHeight,
    padding: EdgeInsets.zero,
    children: widget.children,
  );
}
