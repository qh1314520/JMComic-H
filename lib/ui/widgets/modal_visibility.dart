import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// Tracks whether a modal sheet/dialog owned by the app is open.
/// The shell dock listens to this so it never paints behind modal sheets.
final ValueNotifier<bool> appModalVisible = ValueNotifier<bool>(false);

int _modalDepth = 0;

Future<T?> showAppModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool isScrollControlled = true,
  Color? backgroundColor,
  Color? barrierColor,
  bool useRootNavigator = true,
}) async {
  _modalDepth++;
  appModalVisible.value = true;
  try {
    return await showModalBottomSheet<T>(
      context: context,
      sheetAnimationStyle: AppMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: AppMotion.sheet,
              reverseDuration: AppMotion.sheetExit,
              curve: AppMotion.curve,
              reverseCurve: AppMotion.curve,
            ),
      isScrollControlled: isScrollControlled,
      isDismissible: isDismissible,
      enableDrag: isDismissible,
      useSafeArea: true,
      useRootNavigator: useRootNavigator,
      backgroundColor: backgroundColor ?? Colors.transparent,
      barrierColor:
          barrierColor ??
          Colors.black.withValues(
            alpha: Theme.of(context).brightness == Brightness.dark ? .42 : .26,
          ),
      builder: builder,
    );
  } finally {
    appModalVisible.value = --_modalDepth > 0;
  }
}
