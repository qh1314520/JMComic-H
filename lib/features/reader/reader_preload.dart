import 'dart:async';

import '../../core/models/reader_document.dart';

/// Estimate the window from recent uncached fetches and page turns.
/// The user's configured count remains a hard upper bound.
class ReadingPace {
  int? _lastTurn;
  double _turnMs = 1800;
  double _fetchMs = 700;
  int _pressureUntil = 0;

  void turn(int now) {
    final previous = _lastTurn;
    _lastTurn = now;
    if (previous == null) return;
    final delta = now - previous;
    if (delta >= 120 && delta < 15000) _turnMs = .5 * (_turnMs + delta);
  }

  void fetched(int ms) {
    if (ms > 60) _fetchMs = .5 * (_fetchMs + ms.clamp(60, 8000));
  }

  void pressure(int now) => _pressureUntil = now + 30000;

  int window(int max, int now, {required bool full}) {
    if (full || now < _pressureUntil) return 1;
    return (1 + (2 * _fetchMs / _turnMs).ceil()).clamp(1, max);
  }
}

typedef PageLoader = Future<void> Function(ReaderDocument, int, bool);

/// Only the latest reading window is queued. In-flight work shares the
/// same two slots across page turns, direction changes and chapter switches.
class ReaderPreload {
  ReaderPreload(this._load);
  final PageLoader _load;
  final _busy = <(String, int), bool>{};
  final _pending = <(ReaderDocument, int, bool)>[];
  int _generation = 0;

  void clear() {
    _generation++;
    _pending.clear();
  }

  void update(
    ReaderDocument document,
    int index,
    int count, {
    Future<ReaderDocument> Function()? next,
  }) {
    clear();
    final generation = _generation;
    final limit = count.clamp(1, 10);
    var distance = 0;
    void append(ReaderDocument source, int start) {
      for (var i = start; i < source.pages.length && distance < limit; i++) {
        final decode = ++distance <= 2;
        if (decode || !source.offline) _pending.add((source, i, decode));
      }
      _pump();
    }

    append(document, index + 1);
    if (distance < limit && next != null) {
      unawaited(
        next().then<void>(
          (following) {
            if (generation == _generation) append(following, 0);
          },
          onError: (Object _) {
            // Explicit navigation retries and reports a failed chapter request.
          },
        ),
      );
    }
  }

  void _pump() {
    while (_busy.length < 2 && _pending.isNotEmpty) {
      final (document, index, decode) = _pending.first;
      final key = (document.chapterId, index);
      // A disk fetch already in progress must still be promoted to a decode
      // when the reader moves closer. Keep it at the front until bytes arrive.
      if (decode && _busy[key] == false) return;
      _pending.removeAt(0);
      if (_busy.containsKey(key)) continue;
      _busy[key] = decode;
      unawaited(
        Future.sync(() => _load(document, index, decode))
            .catchError((Object _) {})
            .whenComplete(() {
              _busy.remove(key);
              _pump();
            }),
      );
    }
  }
}
