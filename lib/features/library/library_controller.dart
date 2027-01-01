import 'package:flutter_riverpod/flutter_riverpod.dart';

final libraryTabSeedProvider = NotifierProvider<LibraryTabSeed, int?>(
  LibraryTabSeed.new,
);

class LibraryTabSeed extends Notifier<int?> {
  @override
  int? build() => null;

  void seed(int? index) => state = index;
}

enum LibraryMode { browse, search, select, selectFromSearch, processing }

final libraryModeProvider =
    NotifierProvider<LibraryModeController, LibraryMode>(
      LibraryModeController.new,
    );

class LibraryModeController extends Notifier<LibraryMode> {
  @override
  LibraryMode build() => LibraryMode.browse;

  void setMode(LibraryMode mode) => state = mode;

  void back() {
    if (state == LibraryMode.processing) return;
    state = state == LibraryMode.selectFromSearch
        ? LibraryMode.search
        : LibraryMode.browse;
  }
}
