import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/reader_document.dart';
import '../../providers/repositories.dart';

final readerProvider = AsyncNotifierProvider.autoDispose
    .family<ReaderController, ReaderDocument, ReaderRequest>(
      ReaderController.new,
    );

class ReaderController extends AsyncNotifier<ReaderDocument> {
  ReaderController(this.request);

  final ReaderRequest request;

  @override
  Future<ReaderDocument> build() {
    return ref.watch(readerRepositoryProvider).load(request);
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(readerRepositoryProvider).load(request),
    );
  }

  void openChapter(ReaderDocument document) {
    state = AsyncData(document);
  }
}
