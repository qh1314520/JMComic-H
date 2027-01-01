import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/repositories.dart';

enum ReaderOption {
  adaptive('智能预加载', true),
  awake('阅读时屏幕常亮', false),
  trim('智能裁剪白边', false),
  split('竖屏拆分双页', false),
  rtl('先读右半页', false);

  const ReaderOption(this.label, this.initial);
  final String label;
  final bool initial;
  String get key => 'settings.reader.$name';
}

class ReaderOptions extends Notifier<Set<ReaderOption>> {
  @override
  Set<ReaderOption> build() {
    final prefs = ref.watch(prefsProvider);
    return {
      for (final o in ReaderOption.values)
        if (prefs.getBool(o.key) ?? o.initial) o,
    };
  }

  void set(ReaderOption option, bool enabled) {
    final next = {...state};
    if (enabled) {
      next.add(option);
    } else {
      next.remove(option);
    }
    state = next;
    ref.read(prefsProvider).setBool(option.key, enabled).ignore();
  }
}

final readerOptions = NotifierProvider<ReaderOptions, Set<ReaderOption>>(
  ReaderOptions.new,
);
