import 'package:flutter/foundation.dart';

enum SearchSort {
  latest('最新', 'mr'),
  likes('最多喜欢', 'tf'),
  ranking('总排名', 'mv');

  const SearchSort(this.label, this.value);

  final String label;
  final String value;
}

enum TagFilterMode { include, exclude }

class TagFilter {
  const TagFilter(this.label, this.mode);

  final String label;
  final TagFilterMode mode;

  @override
  bool operator ==(Object other) {
    return other is TagFilter && other.label == label && other.mode == mode;
  }

  @override
  int get hashCode => Object.hash(label, mode);
}

class SearchRequest {
  const SearchRequest({
    required this.text,
    required this.sort,
    this.filters = const [],
    this.convertTraditional = true,
  });

  final String text;
  final SearchSort sort;
  final List<TagFilter> filters;
  final bool convertTraditional;

  bool get hasFilters => filters.isNotEmpty;

  @override
  bool operator ==(Object other) {
    return other is SearchRequest &&
        other.text == text &&
        other.sort == sort &&
        other.convertTraditional == convertTraditional &&
        listEquals(other.filters, filters);
  }

  @override
  int get hashCode =>
      Object.hash(text, sort, convertTraditional, Object.hashAll(filters));
}
