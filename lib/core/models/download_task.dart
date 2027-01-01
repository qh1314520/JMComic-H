import '../../core/utils/json_utils.dart';

enum DownloadStatus {
  queued,
  downloading,
  waitingForNetwork,
  paused,
  complete,
  failed,
}

extension DownloadStatusX on DownloadStatus {
  bool get isActive =>
      this == DownloadStatus.queued ||
      this == DownloadStatus.downloading ||
      this == DownloadStatus.waitingForNetwork;

  String get label => switch (this) {
    DownloadStatus.queued => '等待中',
    DownloadStatus.downloading => '下载中',
    DownloadStatus.waitingForNetwork => '等待网络',
    DownloadStatus.paused => '已暂停',
    DownloadStatus.complete => '已下载',
    DownloadStatus.failed => '失败',
  };
}

class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.uid,
    required this.albumId,
    required this.chapterId,
    required this.albumTitle,
    required this.chapterName,
    required this.coverUrl,
    required this.totalPages,
    required this.donePages,
    required this.status,
    required this.dir,
    this.manifestPath = '',
    this.error = '',
    this.createdAt = 0,
    this.updatedAt = 0,
  });

  final int id;
  final int uid;
  final String albumId;
  final String chapterId;
  final String albumTitle;
  final String chapterName;
  final String coverUrl;
  final int totalPages;
  final int donePages;
  final DownloadStatus status;
  final String dir;
  final String manifestPath;
  final String error;
  final int createdAt;
  final int updatedAt;

  double get progress =>
      totalPages <= 0 ? 0 : (donePages / totalPages).clamp(0.0, 1.0);

  DownloadTask copyWith({
    int? id,
    int? totalPages,
    int? donePages,
    DownloadStatus? status,
    String? manifestPath,
    String? error,
    int? updatedAt,
  }) {
    return DownloadTask(
      id: id ?? this.id,
      uid: uid,
      albumId: albumId,
      chapterId: chapterId,
      albumTitle: albumTitle,
      chapterName: chapterName,
      coverUrl: coverUrl,
      totalPages: totalPages ?? this.totalPages,
      donePages: donePages ?? this.donePages,
      status: status ?? this.status,
      dir: dir,
      manifestPath: manifestPath ?? this.manifestPath,
      error: error ?? this.error,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory DownloadTask.fromRow(Map<String, Object?> row) {
    return DownloadTask(
      id: jInt(row['id']),
      uid: jInt(row['uid']),
      albumId: jString(row['album_id']),
      chapterId: jString(row['chapter_id']),
      albumTitle: jString(row['album_title']),
      chapterName: jString(row['chapter_name']),
      coverUrl: jString(row['cover_url']),
      totalPages: jInt(row['total_pages']),
      donePages: jInt(row['done_pages']),
      status: DownloadStatus.values.firstWhere(
        (item) => item.name == jString(row['status']),
        orElse: () => DownloadStatus.paused,
      ),
      dir: jString(row['dir']),
      manifestPath: jString(row['manifest_path']),
      error: jString(row['error']),
      createdAt: jInt(row['created_at']),
      updatedAt: jInt(row['updated_at']),
    );
  }

  Map<String, Object?> toRow() {
    return {
      'id': id == 0 ? null : id,
      'uid': uid,
      'album_id': albumId,
      'chapter_id': chapterId,
      'album_title': albumTitle,
      'chapter_name': chapterName,
      'cover_url': coverUrl,
      'total_pages': totalPages,
      'done_pages': donePages,
      'status': status.name,
      'dir': dir,
      'manifest_path': manifestPath,
      'error': error,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}

/// 离线章节清单，写入章节目录下的 manifest.json。
class DownloadManifest {
  const DownloadManifest({
    required this.albumId,
    required this.chapterId,
    required this.albumTitle,
    required this.chapterName,
    required this.coverUrl,
    required this.scrambleId,
    required this.files,
    required this.createdAt,
  });

  final String albumId;
  final String chapterId;
  final String albumTitle;
  final String chapterName;
  final String coverUrl;
  final int scrambleId;
  final List<String> files;
  final int createdAt;

  Map<String, Object?> toJson() => {
    'albumId': albumId,
    'chapterId': chapterId,
    'albumTitle': albumTitle,
    'chapterName': chapterName,
    'coverUrl': coverUrl,
    'scrambleId': scrambleId,
    'files': files,
    'createdAt': createdAt,
  };

  factory DownloadManifest.fromJson(Map<String, dynamic> json) {
    return DownloadManifest(
      albumId: jString(json['albumId']),
      chapterId: jString(json['chapterId']),
      albumTitle: jString(json['albumTitle']),
      chapterName: jString(json['chapterName']),
      coverUrl: jString(json['coverUrl']),
      scrambleId: jInt(json['scrambleId'], 220980),
      files: (json['files'] as List? ?? const [])
          .map((item) => jString(item))
          .where((item) => item.isNotEmpty)
          .toList(growable: false),
      createdAt: jInt(json['createdAt']),
    );
  }
}
