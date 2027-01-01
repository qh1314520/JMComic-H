import '../../core/utils/zh_converter.dart';
import 'search_filters.dart';

/// 原词优先。所有分支复用同一组站点标签，避免排除条件随字形变化失效。
class SearchQueryBuilder {
  const SearchQueryBuilder._();

  static Future<List<String>> build(SearchRequest request) async {
    final words = <String>[];
    final tags = <TagFilter>[];
    for (final word in request.text.trim().split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      if (word.length > 1 && (word.startsWith('+') || word.startsWith('-'))) {
        tags.add(
          TagFilter(
            word.substring(1),
            word[0] == '+' ? TagFilterMode.include : TagFilterMode.exclude,
          ),
        );
      } else {
        words.add(word);
      }
    }
    tags.addAll(request.filters);
    final original = words.join(' ');
    final converter =
        request.convertTraditional &&
            (original.runes.any((r) => r > 127) ||
                tags.any((t) => t.label.runes.any((r) => r > 127)))
        ? await ZhConverter.instance
        : null;
    // 站点使用「全彩」，通用词典会转换为「全綵」。
    String tagName(String label) =>
        label == '全彩' ? label : converter?.toTraditional(label) ?? label;
    final conditions = <String>{
      for (final mode in TagFilterMode.values)
        for (final tag in tags.where((tag) => tag.mode == mode))
          '${mode == TagFilterMode.include ? '+' : '-'}${tagName(tag.label)}',
    };
    final variants = <String>{
      original,
      if (converter != null) ...[
        converter.toTraditional(original),
        converter.toSimplified(original),
      ],
    };
    return [
      for (final term in variants)
        if (term.isNotEmpty || conditions.isNotEmpty)
          [if (term.isNotEmpty) term, ...conditions].join(' '),
    ];
  }
}
