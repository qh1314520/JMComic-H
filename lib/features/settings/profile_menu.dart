import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/pressable.dart';
import 'settings_group.dart';

class LibraryShortcuts extends StatelessWidget {
  const LibraryShortcuts({
    super.key,
    required this.onOpen,
    required this.action,
    required this.onAction,
  });
  final ValueChanged<int> onOpen;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('漫画收藏', Icons.favorite_border_rounded, () => onOpen(0)),
      ('离线下载', Icons.file_download_outlined, () => onOpen(2)),
      ('观看历史', Icons.history_rounded, () => onOpen(1)),
      (
        action,
        action == '已签到'
            ? Icons.check_circle_outline_rounded
            : Icons.event_available_outlined,
        onAction,
      ),
    ];
    return SettingsGroup(
      children: [
        LayoutBuilder(
          builder: (context, bounds) {
            final itemWidth =
                MediaQuery.textScalerOf(context).scale(14) *
                    (action.length > 4 ? action.length : 4) +
                8;
            final columns = bounds.maxWidth >= itemWidth * 4
                ? 4
                : bounds.maxWidth >= itemWidth * 2
                ? 2
                : 1;
            return Wrap(
              children: [
                for (final (label, icon, onTap) in items)
                  SizedBox(
                    width: bounds.maxWidth / columns,
                    child: Semantics(
                      button: onTap != null,
                      child: Pressable(
                        onTap: onTap,
                        scale: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 13,
                            horizontal: 4,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                icon,
                                size: 24,
                                color: label == action
                                    ? context.palette.accentText
                                    : context.palette.textPrimary,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: context.palette.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
