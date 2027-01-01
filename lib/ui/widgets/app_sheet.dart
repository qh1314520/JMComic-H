import 'package:material_ui/material_ui.dart';

import '../theme/app_palette.dart';
import 'app_surface.dart';
import 'modal_visibility.dart';

Future<bool> confirmRemoval(
  BuildContext context, {
  required String title,
  required String action,
  String? detail,
}) async {
  final answer = await showAppSheet<bool>(
    context,
    title: title,
    child: Builder(
      builder: (sheet) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (detail != null)
              Text(
                detail,
                style: Theme.of(sheet).textTheme.bodyMedium
                    ?.copyWith(color: sheet.palette.textSecondary),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => Navigator.pop(sheet, false),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      backgroundColor: Theme.of(sheet).colorScheme.error,
                      foregroundColor: Theme.of(sheet).colorScheme.onError,
                    ),
                    onPressed: () => Navigator.pop(sheet, true),
                    child: Text(action, textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return answer == true;
}

class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    this.title,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 20),
    this.maxHeightFactor = 0.82,
  });

  final String? title;
  final Widget child;
  final EdgeInsets padding;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final content = ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title!,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
            Flexible(
              child: Material(
                type: MaterialType.transparency,
                child: Padding(padding: padding, child: child),
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, bottomInset + 8),
      child: FloatingSurface(borderRadius: 24, child: content),
    );
  }
}

Future<T?> showAppSheet<T>(
  BuildContext context, {
  String? title,
  required Widget child,
  bool isDismissible = true,
  Color? barrierColor,
}) async {
  return showAppModal<T>(
    context: context,
    isDismissible: isDismissible,
    barrierColor: barrierColor,
    builder: (context) => AppSheet(title: title, child: child),
  );
}
