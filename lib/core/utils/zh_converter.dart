import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 首次中文检索时在后台解析随包的 OpenCC 字词表，之后共用只读映射。
class ZhConverter {
  ZhConverter._(this._traditional, this._simplified);
  final _Dictionary _traditional;
  final _Dictionary _simplified;

  static final Future<ZhConverter> instance = _load();
  static Future<ZhConverter> _load() async {
    final data = await Future.wait([
      for (final direction in ['ST', 'TS'])
        for (final kind in ['Characters', 'Phrases'])
          rootBundle.loadString(
            'assets/opencc/$direction$kind.txt',
            cache: false,
          ),
    ]);
    return compute(_parse, data);
  }

  static ZhConverter _parse(List<String> data) => ZhConverter._(
    _Dictionary(data[0], data[1]),
    _Dictionary(data[2], data[3]),
  );

  String toTraditional(String text) => _traditional.convert(text);
  String toSimplified(String text) => _simplified.convert(text);
}

class _Dictionary {
  final _words = <String, String>{};
  final _lengths = <int, int>{};
  _Dictionary(String characters, String phrases) {
    for (final text in [characters, phrases]) {
      for (final line in text.split('\n')) {
        final tab = line.indexOf('\t');
        if (tab <= 0 || line.startsWith('#')) continue;
        final key = line.substring(0, tab);
        _words[key] = line.substring(tab + 1).trim().split(' ').first;
        final start = key.codeUnitAt(0);
        if (key.length > (_lengths[start] ?? 0)) _lengths[start] = key.length;
      }
    }
  }

  // Authors and tags recur across albums. Bound both the cache size and
  // key length so descriptions cannot accumulate over a long session.
  final _short = <String, String>{};

  String convert(String text) {
    if (text.length > 48) return _convert(text);
    final hit = _short[text];
    if (hit != null) return hit;
    if (_short.length >= 512) _short.remove(_short.keys.first);
    return _short[text] = _convert(text);
  }

  String _convert(String text) {
    final out = StringBuffer();
    for (var i = 0; i < text.length;) {
      final unit = text.codeUnitAt(i);
      final maxLength = _lengths[unit];
      if (maxLength != null) {
        var end = (i + maxLength).clamp(0, text.length);
        String? match;
        while (end > i) {
          match = _words[text.substring(i, end)];
          if (match != null) break;
          end--;
        }
        if (match != null) {
          out.write(match);
          i = end;
          continue;
        }
      }
      out.writeCharCode(unit);
      i++;
    }
    return out.toString();
  }
}
