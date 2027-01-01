import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../providers/repositories.dart';

const _repo = 'qh1314520/JMComic-H';
const projectUrl = 'https://github.com/$_repo';
const _channel = MethodChannel('app.jmcomic.jmcomic_h/app_info');

final installedVersionProvider = FutureProvider<String>((ref) async {
  final version = await _channel.invokeMethod<String>('version');
  if (version == null || version.isEmpty) throw const FormatException();
  return version;
});

Future<void> openGitHub(String url) => _channel.invokeMethod('openGitHub', url);

class UpdateError implements Exception {
  const UpdateError(this.message);
  final String message;
}

class AppRelease {
  const AppRelease(this.version, this.notes, this.page, this.asset);
  final String version;
  final String notes;
  final String page;
  final ReleaseAsset? asset;

  static final _version = RegExp(r'^[vV]?(\d+\.\d+\.\d+)(?:\+\d+)?$');

  static AppRelease? newerThan(
    Map<String, dynamic> data,
    String installed, {
    required bool android,
  }) {
    if (data['draft'] == true || data['prerelease'] == true) return null;
    final tag = data['tag_name'] as String;
    final version = _version.firstMatch(tag)?.group(1);
    final current = _version.firstMatch(installed)?.group(1);
    if (version == null || current == null) {
      throw const UpdateError('无法识别版本号，请查看 GitHub 发布页');
    }
    final local = current.split('.').map(int.parse).toList();
    final remote = version.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      if (remote[i] > local[i]) break;
      if (remote[i] < local[i] || i == 2) return null;
    }
    final files = (data['assets'] as List).whereType<Map<String, dynamic>>();
    final candidates = <ReleaseAsset>[];
    for (final file in files) {
      final name = file['name'] as String;
      final size = file['size'] as int;
      if (file['state'] != 'uploaded' ||
          size <= 0 ||
          !name.toLowerCase().endsWith(android ? '.apk' : '.ipa') ||
          name.toLowerCase().contains('debug')) {
        continue;
      }
      // Only accept the exact artifact of this repository and release.
      final url =
          '$projectUrl/releases/download/$tag/${Uri.encodeComponent(name)}';
      if (file['browser_download_url'] != url) continue;
      candidates.add(ReleaseAsset(name, url, size, file['digest'] as String?));
    }
    final preferred = candidates.where(
      (file) =>
          file.name == 'JMComic-H-$version.apk' ||
          file.name.toLowerCase().contains('universal'),
    );
    return AppRelease(
      version,
      (data['body'] as String? ?? '').trim(),
      '$projectUrl/releases/tag/$tag',
      preferred.firstOrNull ?? candidates.singleOrNull,
    );
  }
}

class ReleaseAsset {
  const ReleaseAsset(this.name, this.url, this.size, this.digest);
  final String name;
  final String url;
  final int size;
  final String? digest;

  Future<bool> matches(File file) async {
    if (!await file.exists() || await file.length() != size) return false;
    if (digest == null) return true;
    final hash = await sha256.bind(file.openRead()).first;
    return 'sha256:$hash' == digest;
  }
}

final updateProvider = NotifierProvider<UpdateController, AppRelease?>(
  UpdateController.new,
);

class UpdateController extends Notifier<AppRelease?> {
  UpdateController({Dio? client})
    : _client =
          client ??
          Dio(
            BaseOptions(
              headers: {'User-Agent': 'JMComic-H'},
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 25),
            ),
          );

  static const _nextCheck = 'update.nextCheck';
  Future<AppRelease?>? _pending;
  final Dio _client;
  bool _downloading = false;

  @override
  AppRelease? build() {
    ref.onDispose(() => _client.close(force: true));
    return null;
  }

  Future<AppRelease?> check({bool automatic = false}) async {
    final prefs = ref.read(prefsProvider);
    if (automatic) {
      final next = prefs.getInt(_nextCheck) ?? 0;
      if (_pending != null || DateTime.now().millisecondsSinceEpoch < next) {
        return null;
      }
    }
    return _pending ??= _fetch().whenComplete(() => _pending = null);
  }

  Future<AppRelease?> _fetch() async {
    final prefs = ref.read(prefsProvider);
    var retry = const Duration(hours: 1);
    try {
      final installed = await ref.read(installedVersionProvider.future);
      final result = await _client.get<Map<String, dynamic>>(
        'https://api.github.com/repos/$_repo/releases/latest',
      );
      final release = AppRelease.newerThan(
        result.data!,
        installed,
        android: defaultTargetPlatform == TargetPlatform.android,
      );
      retry = const Duration(days: 1);
      if (ref.mounted) state = release;
      return release;
    } on DioException catch (error) {
      throw UpdateError(switch (error.response?.statusCode) {
        404 => '未找到公开的 GitHub 正式版',
        403 || 429 => 'GitHub 暂时限制访问，请稍后重试',
        _ => '无法连接 GitHub，请检查网络后重试',
      });
    } finally {
      prefs
          .setInt(_nextCheck, DateTime.now().add(retry).millisecondsSinceEpoch)
          .ignore();
    }
  }

  Future<void> downloadAndInstall(
    AppRelease release,
    CancelToken token,
    void Function(double) progress,
  ) async {
    if (_downloading) throw const UpdateError('已有更新任务，请稍后重试');
    _downloading = true;
    try {
      await _download(release.asset!, token, progress);
      if (token.isCancelled) return;
      progress(1);
      await _channel.invokeMethod<void>('installUpdate', release.version);
    } finally {
      _downloading = false;
    }
  }

  Future<void> _download(
    ReleaseAsset asset,
    CancelToken token,
    void Function(double) progress,
  ) async {
    final cache = ref.read(appPathsProvider).cacheDirectory;
    final directory = Directory(p.join(cache.path, 'updates'));
    await directory.create(recursive: true);
    final apk = File(p.join(directory.path, 'update.apk'));
    // Reuse a verified download after returning from Android's permission UI.
    if (asset.digest == null || !await asset.matches(apk)) {
      final temp = File(p.join(directory.path, 'update.part'));
      // Dio closes and deletes partial downloads asynchronously on cancellation.
      await _client.download(
        asset.url,
        temp.path,
        cancelToken: token,
        onReceiveProgress: (received, _) {
          if (received > asset.size) {
            token.cancel('size');
          } else {
            progress(received / asset.size);
          }
        },
      );
      try {
        if (token.isCancelled) return;
        if (!await asset.matches(temp)) {
          throw const UpdateError('安装包校验失败，请重新下载');
        }
        await temp.rename(apk.path);
      } finally {
        if (await temp.exists()) await temp.delete();
      }
    }
  }
}
