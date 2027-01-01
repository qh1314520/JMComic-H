import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/album.dart';
import '../core/utils/zh_converter.dart';
import '../features/settings/blocking_controller.dart';
import 'repositories.dart';
import '../features/settings/rule_book.dart';

/// Match fields independently so a keyword cannot span two different tags.
class AlbumKeywords {
  AlbumKeywords(
    Iterable<String> words, [
    this._converter,
    Map<String, FieldRule> options = const {},
  ]) {
    for (final word in words) {
      final text = word.trim().toLowerCase();
      if (text.isEmpty) continue;
      final rule = options[word];
      if (rule == null) {
        _words.addAll(_variants(text));
      } else {
        _rules.add((rule, _variants(text).toSet()));
      }
    }
  }

  final ZhConverter? _converter;
  final _words = <String>{};
  final _rules = <(FieldRule, Set<String>)>[];
  bool get hasExceptions => _rules.any((r) => r.$1.allowed);
  final _matches = Expando<bool>();

  Iterable<String> _variants(String text) sync* {
    yield text;
    final converter = _converter;
    if (converter != null) {
      final simplified = converter.toSimplified(text);
      if (simplified != text) yield simplified;
      final traditional = converter.toTraditional(text);
      if (traditional != text && traditional != simplified) yield traditional;
    }
  }

  bool _contains(String field) =>
      field.isNotEmpty &&
      _variants(field.toLowerCase()).any((text) => _words.any(text.contains));

  bool matchesRule(AlbumSummary album, bool allowed) {
    for (final (rule, words) in _rules) {
      if (rule.allowed != allowed) continue;
      for (final field in rule.fields) {
        final parts = switch (field) {
          SearchField.title => [album.title],
          SearchField.author => album.author.split(RegExp(r'[/,，、]')),
          SearchField.tags => album.tags,
          SearchField.description => [album.description],
        };
        for (final part in parts) {
          for (final variant in _variants(part.trim().toLowerCase())) {
            if (rule.exact
                ? words.contains(variant)
                : words.any(variant.contains)) {
              return true;
            }
          }
        }
      }
    }
    return false;
  }

  bool blocks(AlbumSummary album) => _matches[album] ??=
      !matchesRule(album, true) &&
      (matchesRule(album, false) ||
          _contains(album.title) ||
          _contains(album.author) ||
          _contains(album.description) ||
          album.tags.any(_contains));
}

final _dictionary = FutureProvider(
  (ref) => ZhConverter.instance,
  retry: (_, _) => null,
);
final _activeWords = Provider<List<String>>((ref) {
  final words = ref.watch(
    blockingProvider.select((s) => s.enabled ? s.words : const <String>[]),
  );
  return words.where((w) => w.trim().isNotEmpty).toList(growable: false);
});
final _keywords = Provider<AlbumKeywords?>((ref) {
  final words = ref.watch(_activeWords);
  final rules = ref.watch(ruleBook);
  if (!words.any((w) => w.runes.any((r) => r > 127))) {
    return AlbumKeywords(words, null, rules);
  }
  final dictionary = ref.watch(_dictionary);
  if (dictionary.isLoading) return null;
  return AlbumKeywords(words, dictionary.value, rules);
});

enum AlbumVisibility { visible, pending, blocked }

class AlbumFilter {
  AlbumFilter._(this._keywords, this._checks);
  final AlbumKeywords? _keywords;
  final _MetadataChecks? _checks;
  static final _id = RegExp(r'^[1-9]\d*$');

  // No list copy when filtering is off or the dictionary is still loading.
  List<AlbumSummary> visibleAlbums(List<AlbumSummary> albums) =>
      _keywords == null
      ? albums
      : [
          for (final album in albums)
            if (check(album) != AlbumVisibility.blocked) album,
        ];

  AlbumVisibility check(AlbumSummary album) {
    final keywords = _keywords;
    if (keywords == null) {
      return _checks == null
          ? AlbumVisibility.visible
          : AlbumVisibility.pending;
    }
    if (!keywords.hasExceptions && keywords.blocks(album)) {
      return AlbumVisibility.blocked;
    }
    final checks = _checks!;
    final extra = checks.results[album.id];
    if (keywords.matchesRule(album, true) ||
        (extra != null && keywords.matchesRule(extra, true))) {
      return AlbumVisibility.visible;
    }
    if (extra != null && keywords.blocks(extra)) return AlbumVisibility.blocked;
    if (extra == null &&
        !checks.results.containsKey(album.id) &&
        (album.author.isEmpty ||
            album.description.isEmpty ||
            album.tags.isEmpty) &&
        _id.hasMatch(album.id)) {
      return AlbumVisibility.pending;
    }
    return keywords.blocks(album)
        ? AlbumVisibility.blocked
        : AlbumVisibility.visible;
  }

  // Only request missing metadata when a discovery grid builds the tile.
  void request(AlbumSummary album) {
    if (_keywords != null) _checks?.request(album.id);
  }
}

final albumFilterProvider = Provider<AlbumFilter>((ref) {
  if (ref.watch(_activeWords).isEmpty) {
    return AlbumFilter._(null, null);
  }
  ref.watch(_checksProvider);
  return AlbumFilter._(
    ref.watch(_keywords),
    ref.watch(_checksProvider.notifier),
  );
});

final searchDetailsProvider = Provider.autoDispose((ref) {
  ref.watch(_checksProvider);
  final checks = ref.watch(_checksProvider.notifier);
  return (results: checks.results, load: checks.request);
});
final _checksProvider = NotifierProvider.autoDispose<_MetadataChecks, int>(
  _MetadataChecks.new,
);

void updateAlbumChecks(Ref ref, AlbumSummary album) {
  if (ref.read(_checksProvider.exists)) {
    ref.read(_checksProvider.notifier).remember(album);
  }
}

class _MetadataChecks extends Notifier<int> {
  final results = <String, AlbumSummary?>{};
  final _pending = <String>{};
  final _active = <String>{};
  final _failed = <String>{};

  @override
  int build() {
    ref.listen(coverRetryProvider, (_, _) {
      if (_failed.isEmpty) return;
      for (final id in _failed) {
        results.remove(id);
      }
      _failed.clear();
      state++;
    });
    return 0;
  }

  void remember(AlbumSummary album) {
    _pending.remove(album.id);
    _failed.remove(album.id);
    results[album.id] = album;
    state++;
  }

  void request(String id) {
    if (!ref.mounted || results.containsKey(id) || _active.contains(id)) return;
    _pending.add(id);
    _pump();
  }

  void _pump() {
    while (_active.length < 3 && _pending.isNotEmpty) {
      final id = _pending.first;
      _pending.remove(id);
      _active.add(id);
      unawaited(_load(id));
    }
  }

  Future<void> _load(String id) async {
    await Future<void>.value();
    if (!ref.mounted) return;
    AlbumSummary? metadata;
    try {
      final db = ref.read(databaseProvider);
      final cached = await db.metadataFor(id);
      metadata = cached?.album;
      if (ref.mounted && !results.containsKey(id) && cached?.detailed != true) {
        final album = await ref.read(albumRepositoryProvider).summaryFor(id);
        if (album.id == id && !results.containsKey(id)) {
          metadata = album;
          db.rememberDetail(album).ignore();
        }
      }
    } catch (_) {
      // Offline: the original list fields and any cached data still apply.
      if (!results.containsKey(id)) _failed.add(id);
    } finally {
      _active.remove(id);
      if (ref.mounted) {
        results.putIfAbsent(id, () => metadata);
        state++;
        _pump();
      }
    }
  }
}
