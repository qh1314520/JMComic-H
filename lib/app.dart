import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'features/download/download_manager.dart';
import 'features/settings/settings_controller.dart';
import 'router.dart';
import 'ui/theme/app_palette.dart';
import 'ui/theme/app_theme.dart';
import 'ui/widgets/launch_reveal.dart';

class JmComicApp extends ConsumerStatefulWidget {
  const JmComicApp({super.key});

  @override
  ConsumerState<JmComicApp> createState() => _JmComicAppState();
}

class _JmComicAppState extends ConsumerState<JmComicApp> {
  static const _info = MethodChannel('app.jmcomic.jmcomic_h/app_info');
  late final AppLifecycleListener _lifecycle;
  String? _family;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshFont);
    PaintingBinding.instance.systemFonts.addListener(_refreshFont);
    _refreshFont();
  }

  Future<void> _refreshFont() async {
    // iOS uses Flutter's native system typography. Android exposes the
    // effective family name from API 34, without opening any font files.
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final request = ++_request;
    String? family;
    try {
      family = await _info.invokeMethod<String>('systemFontFamily');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (mounted && request == _request && _family != family) {
      setState(() => _family = family);
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_refreshFont);
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Start the queue at launch without rebuilding the app for page progress.
    ref.listen(downloadManagerProvider, (_, _) {});
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'JMComic-H',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: AppTheme.light(family: _family),
      darkTheme: AppTheme.dark(family: _family),
      themeMode: settings.themeMode,
      routerConfig: router,
      scrollBehavior: const AppScrollBehavior(),
      builder: (context, child) {
        final palette = context.palette;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.systemBars(Theme.of(context).brightness),
          child: ColoredBox(
            color: palette.canvas,
            child: LaunchReveal(
              themeMode: settings.themeMode,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}

/// 统一使用带回弹的滚动；Android 上也保持类 Apple 的手感，
/// 但 InkWell / 语义 / 返回手势仍按 Material 3 处理。
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}
