import '../../core/errors/jm_exception.dart';
import '../../core/models/album.dart';
import '../../core/models/album_comment.dart';
import '../../core/models/reader_document.dart';
import '../../core/network/jm_api_client.dart';
import '../../core/parsers/chapter_template_parser.dart';
import '../../core/utils/json_utils.dart';

class AlbumRepository {
  AlbumRepository(this._api, this._parser);

  final JmApiClient _api;
  final ChapterTemplateParser _parser;

  String get imageHost => _api.state.imageHost;

  Future<AlbumCommentPage> comments(String albumId, {int page = 1}) async {
    final data = await _api.getJson(
      '/forum',
      query: {'aid': albumId, 'mode': 'manhua', 'page': page},
    );
    return AlbumCommentPage.fromJson(data);
  }

  Future<AlbumDetail> detail(String albumId) async {
    final data = await _api.getJson('/album', query: {'id': albumId});
    if (data is! Map) {
      throw const JmApiException('漫画不存在或已下架', code: 404);
    }
    final detail = AlbumDetail.fromJson(
      Map<String, dynamic>.from(data),
      imageHost: imageHost,
    );
    if (detail.id.isEmpty || detail.title.isEmpty) {
      throw const JmApiException('漫画不存在或已下架', code: 404);
    }
    return detail;
  }

  Future<ChapterTemplate> template(String chapterId) async {
    final html = await _api.getText(
      '/chapter_view_template',
      query: {
        'id': chapterId,
        'app_img_shunt': '1',
        'mode': 'vertical',
        'page': 0,
        'express': 'off',
        'v': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      },
      chapterToken: true,
    );
    try {
      return _parser.parse(html, expectedId: chapterId);
    } on JmFormatException {
      // 精简模板可能只给出还原参数；文件列表以同章元数据为准。
      final files = await chapterFiles(chapterId);
      return _parser.parse(
        html,
        expectedId: chapterId,
        files: files,
        fallbackHost: imageHost,
      );
    }
  }

  Future<List<String>> chapterFiles(String chapterId) async {
    final data = await _api.getJsonMap('/chapter', query: {'id': chapterId});
    final images = data['images'];
    if (jString(data['id']) != chapterId ||
        images is! List ||
        images.isEmpty ||
        images.any((v) => v is! String)) {
      throw const JmFormatException('章节图片列表异常');
    }
    return images.cast<String>();
  }

  Future<List<ReaderPageSource>> pagesFor(ChapterTemplate template) async {
    final urls = template.imageUrls;
    return List<ReaderPageSource>.generate(
      template.imageFileNames.length,
      (index) => ReaderPageSource(index: index, url: urls[index]),
    );
  }

  Future<AlbumSummary> summaryFor(String albumId) async {
    final detail = await this.detail(albumId);
    return detail.summary;
  }
}
