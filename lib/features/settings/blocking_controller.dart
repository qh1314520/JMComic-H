import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/repositories.dart';
import 'account_controller.dart';

typedef BlockingSettings = ({bool enabled, List<String> words});

final blockingProvider = NotifierProvider<BlockingController, BlockingSettings>(
  BlockingController.new,
);

class BlockingController extends Notifier<BlockingSettings> {
  // 旧版的全局词表和开关没有账号归属，保留原值但不作为默认值。
  String _words(int uid) => 'settings.blockedTags.$uid';
  String _enabled(int uid) => 'settings.blockingEnabled.$uid';

  @override
  BlockingSettings build() {
    final uid = ref.watch(accountStorageUidProvider);
    if (uid == null) return (enabled: true, words: const <String>[]);
    final prefs = ref.watch(prefsProvider);
    return (
      enabled: prefs.getBool(_enabled(uid)) ?? true,
      words: prefs.getStringList(_words(uid)) ?? const <String>[],
    );
  }

  Future<void> setEnabled(int owner, bool enabled) async {
    if (ref.read(accountStorageUidProvider) != owner) return;
    final write = ref.read(prefsProvider).setBool(_enabled(owner), enabled);
    state = (enabled: enabled, words: state.words);
    await write;
  }

  Future<void> add(int owner, String word) async {
    final value = word.trim();
    if (value.isEmpty || ref.read(accountStorageUidProvider) != owner) return;
    final words = state.words;
    if (words.any((item) => item.toLowerCase() == value.toLowerCase())) return;
    await _save(owner, [...words, value]);
  }

  Future<void> remove(int owner, String word) async {
    if (ref.read(accountStorageUidProvider) != owner) return;
    await _save(owner, [
      for (final item in state.words)
        if (item.toLowerCase() != word.toLowerCase()) item,
    ]);
  }

  Future<void> clear(int owner) async {
    if (ref.read(accountStorageUidProvider) != owner) return;
    await _save(owner, const []);
  }

  Future<void> _save(int owner, List<String> words) async {
    final prefs = ref.read(prefsProvider);
    final write = words.isEmpty
        ? prefs.remove(_words(owner))
        : prefs.setStringList(_words(owner), words);
    state = (enabled: state.enabled, words: words);
    await write;
  }
}
