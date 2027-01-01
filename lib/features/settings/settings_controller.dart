import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/repositories.dart';

enum ReaderMode {
  continuous('流式阅读'),
  singlePage('逐页阅读');

  const ReaderMode(this.label);
  final String label;

  ReaderMode get other => this == continuous ? singlePage : continuous;

  // Persist enum names, not the wording displayed by a particular release.
  static ReaderMode? fromPreference(Object? value) {
    if (value is! String) return null;
    return switch (value.trim()) {
      'continuous' || 'vertical' || '条漫连续' || '流式阅读' => continuous,
      'singlePage' ||
      'horizontal' ||
      'leftToRight' ||
      'rightToLeft' ||
      'doublePage' ||
      '单页 · 从左到右' ||
      '单页 · 从右到左' ||
      '单页翻阅模式' ||
      '逐页阅读' => singlePage,
      _ => null,
    };
  }
}

class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.readerMode = ReaderMode.continuous,
    this.preloadPages = 3,
    this.volumePageTurn = false,
    this.autoTraditionalSearch = true,
    this.autoCheckIn = true,
    this.autoCheckUpdates = true,
  });

  final ThemeMode themeMode;
  final ReaderMode readerMode;
  final int preloadPages;
  final bool volumePageTurn;
  final bool autoTraditionalSearch;
  final bool autoCheckIn;
  final bool autoCheckUpdates;

  AppSettings copyWith({
    ThemeMode? themeMode,
    ReaderMode? readerMode,
    int? preloadPages,
    bool? volumePageTurn,
    bool? autoTraditionalSearch,
    bool? autoCheckIn,
    bool? autoCheckUpdates,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      readerMode: readerMode ?? this.readerMode,
      preloadPages: preloadPages ?? this.preloadPages,
      volumePageTurn: volumePageTurn ?? this.volumePageTurn,
      autoTraditionalSearch:
          autoTraditionalSearch ?? this.autoTraditionalSearch,
      autoCheckIn: autoCheckIn ?? this.autoCheckIn,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
    );
  }
}

class SettingsController extends Notifier<AppSettings> {
  SharedPreferences get _prefs => ref.read(prefsProvider);

  static const _kTheme = 'settings.themeMode';
  // Keep the existing key so an in-place upgrade can migrate either direction.
  static const _kReaderMode = 'settings.readerDirection';
  static const _kPreload = 'settings.preloadPages';
  static const _kVolumePageTurn = 'settings.volumePageTurn';
  static const _kAutoTraditional = 'settings.autoTraditionalSearch';
  static const _kAutoCheckIn = 'settings.autoCheckIn';
  static const _kAutoCheckUpdates = 'settings.autoCheckUpdates';

  @override
  AppSettings build() {
    final theme = _prefs.getString(_kTheme);
    final stored = _prefs.get(_kReaderMode);
    final mode = ReaderMode.fromPreference(stored);
    if (mode != null && stored != mode.name) {
      // SharedPreferences updates its in-memory cache synchronously. A failed
      // disk write is retried from the legacy value on the next launch.
      _prefs.setString(_kReaderMode, mode.name).ignore();
    }
    final autoTraditional = _prefs.getBool(_kAutoTraditional) ?? true;
    return AppSettings(
      themeMode: switch (theme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      readerMode: mode ?? ReaderMode.continuous,
      autoTraditionalSearch: autoTraditional,
      preloadPages: (_prefs.getInt(_kPreload) ?? 3).clamp(1, 10),
      volumePageTurn: _prefs.getBool(_kVolumePageTurn) ?? false,
      autoCheckIn: _prefs.getBool(_kAutoCheckIn) ?? true,
      autoCheckUpdates: _prefs.getBool(_kAutoCheckUpdates) ?? true,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _prefs.setString(_kTheme, mode.name);
  }

  Future<void> setReaderMode(ReaderMode mode) async {
    state = state.copyWith(readerMode: mode);
    await _prefs.setString(_kReaderMode, mode.name);
  }

  Future<void> setPreloadPages(int count) async {
    final pages = count.clamp(1, 10);
    state = state.copyWith(preloadPages: pages);
    await _prefs.setInt(_kPreload, pages);
  }

  Future<void> setVolumePageTurn(bool enabled) async {
    state = state.copyWith(volumePageTurn: enabled);
    await _prefs.setBool(_kVolumePageTurn, enabled);
  }

  Future<void> setAutoTraditionalSearch(bool enabled) async {
    state = state.copyWith(autoTraditionalSearch: enabled);
    await _prefs.setBool(_kAutoTraditional, enabled);
  }

  Future<void> setAutoCheckIn(bool enabled) async {
    state = state.copyWith(autoCheckIn: enabled);
    await _prefs.setBool(_kAutoCheckIn, enabled);
  }

  Future<void> setAutoCheckUpdates(bool enabled) async {
    state = state.copyWith(autoCheckUpdates: enabled);
    await _prefs.setBool(_kAutoCheckUpdates, enabled);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);
