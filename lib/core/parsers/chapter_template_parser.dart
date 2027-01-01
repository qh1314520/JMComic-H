import '../errors/jm_exception.dart';
import '../utils/image_scramble.dart';
import '../utils/image_urls.dart';

/// `/chapter_view_template` 返回的 HTML 中解析出的阅读参数。
class ChapterTemplate {
  const ChapterTemplate({
    required this.albumId,
    required this.chapterId,
    required this.scrambleId,
    required this.imageHost,
    required this.cacheSuffix,
    required this.imageFileNames,
    required this.speed,
  });

  final int albumId;
  final String chapterId;
  final int scrambleId;
  final String imageHost;
  final String cacheSuffix;
  final List<String> imageFileNames;
  final String speed;

  List<String> get imageUrls => imageFileNames
      .map(
        (name) => pageUrlForHost(
          host: imageHost,
          chapterId: chapterId,
          fileName: name,
          cacheSuffix: cacheSuffix,
        ),
      )
      .toList(growable: false);

  int segmentCountFor(String url) => imageSegmentCount(
    albumId: int.parse(chapterId),
    scrambleId: scrambleId,
    filename: imageFilename(url),
  );
}

/// 解析章节阅读模板。模板不是标准 JSON：`var result = {...}` / `var config = {...}`，
/// 内部使用单引号，因此用括号配对 + 针对性正则提取，避免依赖宽松 JSON 解析器。
class ChapterTemplateParser {
  const ChapterTemplateParser();

  ChapterTemplate parse(
    String html, {
    String? expectedId,
    List<String>? files,
    String? fallbackHost,
  }) {
    if (html.trim().isEmpty) {
      throw const JmFormatException('章节模板为空');
    }
    final resultObject = _extractAssignedObject(html, 'result');
    final configObject = _extractAssignedObject(html, 'config') ?? '';
    final images = files ?? _extractImageNames(resultObject ?? '');
    final imageHost = _configValue(configObject, 'imghost') ?? fallbackHost;
    final chapterId =
        _configValue(configObject, 'jmid') ??
        (files == null ? null : expectedId);
    final cache = _configValue(configObject, 'cache') ?? '';

    final aid = _assignedInt(html, 'aid');
    final scrambleId = _assignedInt(html, 'scramble_id');
    if (scrambleId == null || scrambleId <= 0) {
      throw const JmFormatException('章节缺少图片还原参数');
    }
    if (expectedId != null && chapterId != expectedId) {
      throw const JmFormatException('章节编号不一致');
    }
    final speed = _assignedString(html, 'speed') ?? '';

    if (images.isEmpty ||
        imageHost == null ||
        imageHost.isEmpty ||
        chapterId == null ||
        int.tryParse(chapterId) == null ||
        images.any(
          (f) => !RegExp(r'^[a-zA-Z0-9_-]+\.[a-zA-Z0-9]+$').hasMatch(f),
        ) ||
        (aid == null && files == null)) {
      throw const JmFormatException('章节图片信息不完整，请切换线路重试');
    }

    return ChapterTemplate(
      albumId: aid ?? int.parse(chapterId),
      chapterId: chapterId,
      scrambleId: scrambleId,
      imageHost: imageHost,
      cacheSuffix: cache,
      imageFileNames: images,
      speed: speed,
    );
  }

  String? _extractAssignedObject(String html, String name) {
    final assignment = RegExp(
      r'(?:^|[^\w$])(?:const|let|var)\s+' + RegExp.escape(name) + r'\b\s*=',
    ).firstMatch(html);
    if (assignment == null) return null;
    final start = html.indexOf('{', assignment.end);
    if (start < 0) return null;

    var depth = 0;
    String? quote;
    var escaping = false;
    for (var index = start; index < html.length; index++) {
      final char = html[index];
      if (quote != null) {
        if (escaping) {
          escaping = false;
        } else if (char == '\\') {
          escaping = true;
        } else if (char == quote) {
          quote = null;
        }
        continue;
      }
      if (char == "'" || char == '"') {
        quote = char;
      } else if (char == '{') {
        depth++;
      } else if (char == '}') {
        depth--;
        if (depth == 0) return html.substring(start, index + 1);
      }
    }
    return null;
  }

  List<String> _extractImageNames(String resultObject) {
    final array = RegExp(r'''['"]?images['"]?\s*:\s*\[([\s\S]*?)\]''')
        .firstMatch(resultObject);
    if (array == null) return const [];
    return RegExp(r"""['"]([^'"]*)['"]""")
        .allMatches(array.group(1) ?? '')
        .map((match) => match.group(1)?.trim() ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
  }

  String? _configValue(String configObject, String key) {
    final match = RegExp(
      r'''["']?''' + RegExp.escape(key) + r'''["']?\s*:\s*['"]([^'"]*)['"]''',
    ).firstMatch(configObject);
    return match?.group(1);
  }

  int? _assignedInt(String html, String name) {
    final match = RegExp(
      r'(?:^|[^\w$])(?:const|let|var)\s+' +
          RegExp.escape(name) +
          r'\b\s*=\s*(\d+)\s*;?',
    ).firstMatch(html);
    return int.tryParse(match?.group(1) ?? '');
  }

  String? _assignedString(String html, String name) {
    final match = RegExp(
      r"""(?:^|[^\w$])(?:const|let|var)\s+""" +
          RegExp.escape(name) +
          r"""\b\s*=\s*['"]([^'"]*)['"]\s*;?""",
    ).firstMatch(html);
    return match?.group(1);
  }
}
