import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/models/download_task.dart';
import '../../providers/repositories.dart';

enum OfflineOption {
  wifi('仅 Wi-Fi 下载'),
  smart('自动离线后续两话'),
  clean('清理已读的自动下载');

  const OfflineOption(this.label);
  final String label;
}

final offlineOptions =
    NotifierProvider.family<OfflineOptions, Set<OfflineOption>, int>(
      OfflineOptions.new,
    );

class OfflineOptions extends Notifier<Set<OfflineOption>> {
  OfflineOptions(this.uid);
  final int uid;
  @override
  Set<OfflineOption> build() {
    final saved =
        ref.watch(prefsProvider).getStringList('offline.options.$uid') ?? [];
    return OfflineOption.values.where((o) => saved.contains(o.name)).toSet();
  }

  void update(OfflineOption o, bool on) {
    state = on ? {...state, o} : ({...state}..remove(o));
    ref
        .read(prefsProvider)
        .setStringList(
          'offline.options.$uid',
          state.map((o) => o.name).toList(),
        )
        .ignore();
  }
}

Future<bool> validImage(File file) async {
  try {
    if (!await file.exists()) return false;
    final codec = await ui.instantiateImageCodec(
      await file.readAsBytes(),
      targetWidth: 64,
    );
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
      return true;
    } finally {
      codec.dispose();
    }
  } catch (_) {
    return false;
  }
}

Future<bool> intact(DownloadTask task) async {
  try {
    final manifest = DownloadManifest.fromJson(
      jsonDecode(await File(task.manifestPath).readAsString()),
    );
    if (manifest.files.isEmpty ||
        manifest.files.toSet().length != manifest.files.length ||
        manifest.files.length != task.totalPages ||
        manifest.albumId != task.albumId ||
        manifest.chapterId != task.chapterId) {
      return false;
    }
    for (final name in manifest.files) {
      if (p.basename(name) != name ||
          !await validImage(File(p.join(task.dir, name)))) {
        return false;
      }
    }
    return true;
  } catch (_) {
    return false;
  }
}
