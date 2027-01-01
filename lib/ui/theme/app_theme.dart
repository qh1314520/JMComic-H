import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_motion.dart';
import 'app_palette.dart';

class AppTheme {
  const AppTheme._();

  static SystemUiOverlayStyle systemBars(Brightness brightness) {
    final icons = brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: brightness,
      statusBarIconBrightness: icons,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static ThemeData light({String? family}) =>
      _build(Brightness.light, AppPalette.light, family);
  static ThemeData dark({String? family}) =>
      _build(Brightness.dark, AppPalette.dark, family);

  static ThemeData _build(
    Brightness brightness,
    AppPalette palette,
    String? family,
  ) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: palette.accent,
          brightness: brightness,
        ).copyWith(
          primary: palette.accent,
          onPrimary: palette.onAccent,
          secondary: palette.ink,
          onSecondary: palette.onInk,
          primaryContainer: palette.accentSoft,
          onPrimaryContainer: palette.textPrimary,
          inversePrimary: palette.accent,
          tertiary: palette.accent,
          onTertiary: palette.onAccent,
          tertiaryContainer: palette.accentSoft,
          onTertiaryContainer: palette.textPrimary,
          secondaryContainer: palette.accent,
          onSecondaryContainer: palette.onAccent,
          surface: palette.surface,
          surfaceDim: palette.surfaceMuted,
          surfaceBright: palette.surface,
          surfaceContainerLowest: palette.canvas,
          surfaceContainerLow: palette.surface,
          surfaceContainer: palette.surface,
          surfaceContainerHigh: palette.surface,
          surfaceTint: Colors.transparent,
          onSurface: palette.textPrimary,
          surfaceContainerHighest: palette.surfaceMuted,
          onSurfaceVariant: palette.textSecondary,
          outline: palette.textTertiary,
          outlineVariant: palette.border,
        );

    final textTheme = _textTheme(palette).apply(fontFamily: family);
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: family,
      brightness: brightness,
      colorScheme: scheme,
      primaryColor: palette.accent,
      primaryColorLight: palette.accent,
      primaryColorDark: palette.accent,
      scaffoldBackgroundColor: palette.canvas,
      canvasColor: palette.canvas,
      cardColor: palette.surface,
      dividerColor: palette.border,
      hintColor: palette.textTertiary,
      focusColor: palette.accentSoft,
      splashFactory: NoSplash.splashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[palette],
    );

    return base.copyWith(
      cardTheme: CardThemeData(
        color: palette.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.border, width: 0.6),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accent,
        selectionHandleColor: palette.accent,
        selectionColor: palette.accent.withValues(alpha: .35),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.accentText,
          side: BorderSide(color: palette.textTertiary),
        ),
      ),
      appBarTheme: AppBarTheme(
        systemOverlayStyle: systemBars(brightness),
        backgroundColor: palette.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: palette.textPrimary, size: 22),
        titleTextStyle: textTheme.titleMedium,
      ),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 0.6,
        space: 0.6,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: palette.onAccent,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: const StadiumBorder(),
          textStyle: TextStyle(
            fontFamily: family,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.accentText,
          textStyle: TextStyle(
            fontFamily: family,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: palette.textPrimary),
      ),
      tooltipTheme: const TooltipThemeData(
        // Preserve Tooltip semantics for screen readers while disabling the
        // redundant automatic bubbles in this touch-first mobile app.
        triggerMode: TooltipTriggerMode.manual,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: palette.ink,
        contentTextStyle: TextStyle(
          fontFamily: family,
          color: palette.onInk,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        elevation: 0,
        modalElevation: 0,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: palette.surface,
        modalBarrierColor: Colors.black.withValues(alpha: 0.38),
        shape: const RoundedRectangleBorder(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.accent,
        linearTrackColor: palette.surfaceMuted,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(
          palette.textTertiary.withValues(alpha: 0.35),
        ),
        radius: const Radius.circular(8),
        thickness: const WidgetStatePropertyAll(3),
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.iOS: const AppPageTransitions(),
          TargetPlatform.macOS: const AppPageTransitions(),
          TargetPlatform.android: const AppPageTransitions(),
          TargetPlatform.windows: const FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: const FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }

  static TextTheme _textTheme(AppPalette p) {
    Color c = p.textPrimary;
    Color s = p.textSecondary;
    return TextTheme(
      displayLarge: TextStyle(
        fontSize: 34,
        height: 1.12,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.2,
        color: c,
      ),
      displayMedium: TextStyle(
        fontSize: 30,
        height: 1.14,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.0,
        color: c,
      ),
      displaySmall: TextStyle(
        fontSize: 32,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.1,
        color: c,
      ),
      headlineMedium: TextStyle(
        fontSize: 26,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.7,
        color: c,
      ),
      headlineSmall: TextStyle(
        fontSize: 21,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        color: c,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.35,
        color: c,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        height: 1.35,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: c,
      ),
      titleSmall: TextStyle(
        fontSize: 15,
        height: 1.35,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: c,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        height: 1.5,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.1,
        color: c,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.5,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.05,
        color: c,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        height: 1.45,
        fontWeight: FontWeight.w400,
        color: s,
      ),
      labelLarge: TextStyle(
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: c,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 1.25,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.1,
        color: s,
      ),
      labelSmall: TextStyle(
        fontSize: 10.5,
        height: 1.2,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: s,
      ),
    );
  }
}
