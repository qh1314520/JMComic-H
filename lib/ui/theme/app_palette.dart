import 'package:material_ui/material_ui.dart';

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.onAccent,
    required this.ink,
    required this.onInk,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;

  /// The only chromatic accent. Tints follow the current theme during transitions.
  final Color accent;
  Color get accentSoft => Color.alphaBlend(
    accent.withValues(alpha: surface.computeLuminance() < .5 ? .17 : .09),
    surface,
  );
  final Color onAccent;
  Color get accentText => accent;
  final Color ink;
  final Color onInk;

  static const light = AppPalette(
    canvas: Color(0xFFF6F6F8),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFEFEFF2),
    border: Color(0xFFE5E7EB),
    textPrimary: Color(0xFF17181B),
    textSecondary: Color(0xFF5D626D),
    textTertiary: Color(0xFF6B707B),
    accent: Color(0xFF007AFF),
    onAccent: Colors.white,
    ink: Color(0xFF17181B),
    onInk: Color(0xFFF9FAFB),
  );

  static const dark = AppPalette(
    canvas: Color(0xFF0D0E11),
    surface: Color(0xFF16181D),
    surfaceMuted: Color(0xFF21242C),
    border: Color(0xFF262932),
    textPrimary: Color(0xFFF2F3F5),
    textSecondary: Color(0xFFA6A8AE),
    textTertiary: Color(0xFF959CA9),
    accent: Color(0xFF0A84FF),
    onAccent: Colors.white,
    ink: Color(0xFFF2F3F5),
    onInk: Color(0xFF17181B),
  );

  @override
  AppPalette copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? onAccent,
    Color? ink,
    Color? onInk,
  }) {
    return AppPalette(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      ink: ink ?? this.ink,
      onInk: onInk ?? this.onInk,
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      onInk: Color.lerp(onInk, other.onInk, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  Color get accentText => palette.accentText;
}
