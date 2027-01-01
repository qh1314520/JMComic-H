import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoColors;
import 'package:material_ui/material_ui.dart';

import '../../ui/icons/app_icons.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/pressable.dart';
import '../browse/category_feed_controller.dart';

class HomeToolbar extends StatelessWidget {
  const HomeToolbar({
    super.key,
    required this.onSearch,
    required this.sort,
    required this.onSort,
    this.below,
    this.sortButtonKey,
  });

  final VoidCallback onSearch;
  final CategorySort sort;
  final ValueChanged<CategorySort> onSort;
  final Widget? below;
  final Key? sortButtonKey;

  static final _blur = ImageFilter.blur(sigmaX: 18, sigmaY: 18);

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    final ink = CupertinoColors.label.resolveFrom(context);
    final hint = contrast
        ? ink
        : CupertinoColors.secondaryLabel.resolveFrom(context);
    final background = CupertinoColors.systemBackground.resolveFrom(context);
    final tint = context.palette.accent;
    final scaler = MediaQuery.textScalerOf(context);
    final rowHeight = scaler.scale(17) * 1.25 + 16;
    final sortHeight = scaler.scale(17) * 1.25 + 16;

    return ClipRect(
      child: BackdropFilter(
        filter: _blur,
        enabled: !contrast,
        child: ColoredBox(
          color: background.withValues(alpha: contrast ? 1 : .86),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 10),
                child: SizedBox(
                  height: rowHeight < 48 ? 48 : rowHeight,
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: '搜索漫画、作者或 JM 号',
                          child: Pressable(
                            scale: false,
                            onTap: onSearch,
                            child: ExcludeSemantics(
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: CupertinoColors.tertiarySystemFill
                                      .resolveFrom(context),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  children: [
                                    AppIcon(
                                      AppIcons.search,
                                      size: 20,
                                      color: hint,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        scaler.scale(17) > 28
                                            ? '搜索'
                                            : '漫画、作者或 JM 号',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyLarge
                                            ?.copyWith(
                                              fontSize: 17,
                                              height: 1.25,
                                              color: hint,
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
                      const SizedBox(width: 4),
                      Semantics(
                        label: '排序，当前${sort.label}',
                        button: true,
                        child: PopupMenuButton<CategorySort>(
                          key: sortButtonKey,
                          tooltip: null,
                          position: PopupMenuPosition.under,
                          elevation: 4,
                          color: CupertinoColors
                              .secondarySystemGroupedBackground
                              .resolveFrom(context),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          onSelected: (value) {
                            if (value != sort) onSort(value);
                          },
                          itemBuilder: (context) => [
                            for (final option in CategorySort.values)
                              PopupMenuItem(
                                value: option,
                                height: sortHeight < 48 ? 48 : sortHeight,
                                child: Semantics(
                                  selected: sort == option,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          option.label,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyLarge
                                              ?.copyWith(color: ink),
                                        ),
                                      ),
                                      if (sort == option)
                                        AppIcon(
                                          AppIcons.check,
                                          color: tint,
                                          size: 18,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                          child: SizedBox(
                            width: 48,
                            height: rowHeight < 48 ? 48 : rowHeight,
                            child: Center(
                              child: AppIcon(
                                AppIcons.filter,
                                size: 25,
                                color: sort == CategorySort.latest ? ink : tint,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ?below,
            ],
          ),
        ),
      ),
    );
  }
}
