import '../../core/utils/json_utils.dart';

class TaxonomySubCategory {
  const TaxonomySubCategory({
    required this.cid,
    required this.name,
    required this.slug,
  });

  final String cid;
  final String name;
  final String slug;

  factory TaxonomySubCategory.fromJson(Map<String, dynamic> json) {
    return TaxonomySubCategory(
      cid: jString(jFirst(json, ['CID', 'cid'])),
      name: jString(json['name']),
      slug: jString(json['slug']),
    );
  }
}

class TaxonomyCategory {
  const TaxonomyCategory({
    required this.id,
    required this.name,
    required this.slug,
    required this.type,
    required this.subCategories,
  });

  final String id;
  final String name;
  final String slug;
  final String type;
  final List<TaxonomySubCategory> subCategories;

  bool get isAll => id == '0' || name.contains('最新');

  factory TaxonomyCategory.fromJson(Map<String, dynamic> json) {
    final rawSubs = json['sub_categories'];
    return TaxonomyCategory(
      id: jString(json['id']),
      name: jString(json['name']),
      slug: jString(json['slug']),
      type: jString(json['type']),
      subCategories: rawSubs is List
          ? rawSubs
                .whereType<Map>()
                .map(
                  (e) =>
                      TaxonomySubCategory.fromJson(e.cast<String, dynamic>()),
                )
                .toList(growable: false)
          : const [],
    );
  }
}

class TaxonomyBlock {
  const TaxonomyBlock({required this.title, required this.tags});

  final String title;
  final List<String> tags;

  factory TaxonomyBlock.fromJson(Map<String, dynamic> json) {
    final content = json['content'];
    return TaxonomyBlock(
      title: jString(json['title']),
      tags: content is List
          ? content.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
    );
  }
}

class JmTaxonomy {
  const JmTaxonomy({required this.categories, required this.blocks});

  final List<TaxonomyCategory> categories;
  final List<TaxonomyBlock> blocks;

  factory JmTaxonomy.fromJson(Map<String, dynamic> json) {
    final cats = json['categories'];
    final blocks = json['blocks'];
    return JmTaxonomy(
      categories: cats is List
          ? cats
                .whereType<Map>()
                .map(
                  (e) => TaxonomyCategory.fromJson(e.cast<String, dynamic>()),
                )
                .toList(growable: false)
          : const [],
      blocks: blocks is List
          ? blocks
                .whereType<Map>()
                .map((e) => TaxonomyBlock.fromJson(e.cast<String, dynamic>()))
                .toList(growable: false)
          : const [],
    );
  }
}
