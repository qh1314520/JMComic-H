part of 'account_repository.dart';

typedef CloudPage = ({
  PagedAlbums<AlbumSummary> albums,
  Map<String, String> folders,
});

extension AccountActions on AccountRepository {
  Future<Object?> _request(
    String path, {
    int? expectedUid,
    Map<String, Object?> query = const {},
    Map<String, String>? form,
  }) async {
    final session = await _readSession();
    if (session == null ||
        (expectedUid != null && session.profile.id != expectedUid)) {
      throw const JmApiException('请先登录 JMComic 账号', code: 401);
    }
    try {
      final result = await _api.accountRequest(
        path,
        origin: session.origin,
        avs: session.avs,
        bearer: session.bearer,
        query: query,
        form: form,
      );
      return result.data;
    } on JmApiException catch (e) {
      if (e.code == 401) throw const JmApiException('会话已失效，请重新登录', code: 401);
      rethrow;
    } on JmException {
      if (form != null) throw const JmException('未能确认提交结果，请刷新后核对');
      rethrow;
    }
  }

  // JM updates watch_list on an authenticated chapter read. Do not use this
  // request for prefetching, downloads or merely visiting an album detail.
  Future<void> recordReading(int uid, String chapterId) async {
    final data = await _request(
      '/chapter',
      expectedUid: uid,
      query: {'id': chapterId},
    );
    if (data is! Map || jString(data['id']) != chapterId) {
      throw const JmFormatException('章节记录未确认');
    }
  }

  Future<CloudPage> cloudPage({
    required int page,
    bool history = false,
    int? expectedUid,
    String folder = '0',
    String order = 'mr',
  }) async {
    final data = await _request(
      history ? '/watch_list' : '/favorite',
      expectedUid: expectedUid,
      query: {
        'page': page,
        if (!history) ...{'folder_id': folder, 'o': order},
      },
    );
    final folders = <String, String>{};
    final rows = data is Map ? data['folder_list'] : null;
    if (rows is List) {
      for (final row in rows.whereType<Map>()) {
        final id = jStringOrNull(row['FID'] ?? row['id']);
        final name = jStringOrNull(row['name']);
        if (id != null && id != '0' && name != null) folders[id] = name;
      }
    }
    return (
      albums: parseAlbumPage(
        data,
        imageHost: _api.state.imageHost,
        page: page,
        pageSize: 20,
        requireComplete: !history,
      ),
      folders: folders,
    );
  }

  Future<Map<String, dynamic>> _submit(
    String path,
    Map<String, String> form, {
    int? expectedUid,
  }) async {
    final data = _object(
      await _request(path, form: form, expectedUid: expectedUid),
      '未能确认提交结果，请刷新后核对',
    );
    final status = jString(data['status']).trim().toLowerCase();
    final code = jIntOrNull(data['code']);
    if ((code != null && code != 200) ||
        (status.isNotEmpty &&
            !const {'ok', 'success', 'true', '1', '200'}.contains(status)) ||
        (data.containsKey('success') && !jBool(data['success']))) {
      throw const JmApiException('站点未接受本次操作');
    }
    if (status.isEmpty &&
        code != 200 &&
        !jBool(data['success']) &&
        !const {
          'add',
          'remove',
          'del',
          'edit',
          'move',
        }.contains(data['type']) &&
        data['CID'] == null &&
        data['comment_id'] == null) {
      throw const JmFormatException('未能确认提交结果，请刷新后核对');
    }
    return data;
  }

  Future<void> comment(String albumId, String content, {String? parent}) async {
    if (content.trim().isEmpty) throw const JmException('请输入评论');
    await _submit('/comment', {
      'aid': albumId,
      'comment': content.trim(),
      'status': '0',
      'comment_id': ?parent,
    });
  }

  Future<void> likeAlbum(String albumId) async {
    await _submit('/like', {'id': albumId});
  }

  Future<bool> toggleCloudFavorite(
    String albumId, {
    required int expectedUid,
  }) async {
    final result = await _submit('/favorite', {
      'aid': albumId,
    }, expectedUid: expectedUid);
    return switch (result['type']) {
      'add' => true,
      'remove' || 'del' => false,
      _ => throw const JmFormatException('未能确认收藏状态，请刷新云端书架'),
    };
  }

  Future<void> saveFolder(String name, {String? id}) async {
    if (name.trim().isEmpty) throw const JmException('请输入收藏夹名称');
    await _submit('/favorite_folder', {
      'type': id == null ? 'add' : 'edit',
      'folder_name': name.trim(),
      'folder_id': ?id,
    });
  }

  Future<void> deleteFolder(String id) async {
    if (id.isEmpty || id == '0') throw const JmException('不能删除默认收藏夹');
    await _submit('/favorite_folder', {'type': 'del', 'folder_id': id});
  }

  Future<void> moveFavorite(String albumId, String folder) async {
    await _submit('/favorite_folder', {
      'type': 'move',
      'folder_id': folder,
      'aid': albumId,
    });
  }
}
