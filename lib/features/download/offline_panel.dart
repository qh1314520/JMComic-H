import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/models/download_task.dart';
import '../../core/services/page_cache.dart';
import '../../providers/repositories.dart';
import '../../ui/widgets/app_surface.dart';
import '../settings/account_controller.dart';
import 'download_manager.dart';
import 'offline_tools.dart';

class OfflinePanel extends ConsumerStatefulWidget {
  const OfflinePanel({super.key});
  @override
  ConsumerState<OfflinePanel> createState() => _OfflinePanelState();
}

class _OfflinePanelState extends ConsumerState<OfflinePanel> {
  late final uid = ref.read(accountStorageUidProvider);
  late Future<String> usage = measure();
  String message = '';
  bool busy = false;
  Future<String> measure() async {
    final paths = ref.read(appPathsProvider);
    final cache = ref.read(pageCacheProvider);
    final covers = Directory(
      p.join(cache.cacheDirectory.path, DefaultCacheManager.key),
    );
    String mb(int bytes) => '${(bytes / 1048576).toStringAsFixed(1)} MB';
    final files = await PageCache.directorySize(
      Directory(p.join(paths.downloadsDirectory.path, 'uid_$uid')),
    );
    return '本账号下载  ${mb(files)}\n阅读缓存  ${mb(await cache.sizeBytes())}\n封面缓存  ${mb(await PageCache.directorySize(covers))}';
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(accountStorageUidProvider);
    if (owner == null || owner != uid) return const SizedBox.shrink();
    final selected = ref.watch(offlineOptions(owner));
    final queue = ref.watch(downloadManagerProvider).value;
    final actions = ref.watch(downloadActionsProvider);
    return ListView(
      shrinkWrap: true,
      children: [
        for (final o in OfflineOption.values)
          Row(
            children: [
              Expanded(child: ExcludeSemantics(child: Text(o.label))),
              Semantics(
                label: o.label,
                child: AppToggle(
                  value: selected.contains(o),
                  onChanged: (v) =>
                      ref.read(offlineOptions(owner).notifier).update(o, v),
                ),
              ),
            ],
          ),
        const Text(
          '自动清理仅在进入后续章节时清理已阅读到末页的自动下载。手动下载始终保留。',
          style: TextStyle(fontSize: 13),
        ),
        const Divider(),
        FutureBuilder(future: usage, builder: (_, s) => Text(s.data ?? '统计中…')),
        OutlinedButton(
          onPressed: busy || queue == null
              ? null
              : () async {
                  setState(() {
                    busy = true;
                    message = '正在逐页校验…';
                  });
                  try {
                    final n = await actions.verifyAll();
                    message = n == 0
                        ? '已校验 ${queue.completed.length} 话，未发现损坏'
                        : '已将 $n 话加入修复队列';
                  } catch (_) {
                    message = '校验未完成，请重试';
                  }
                  if (mounted) {
                    setState(() {
                      busy = false;
                      usage = measure();
                    });
                  }
                },
          child: const Text('检查并修复下载'),
        ),
        if (message.isNotEmpty) Text(message),
        for (final task in queue?.tasks ?? const <DownloadTask>[])
          if (task.status != DownloadStatus.complete ||
              actions.automatic(task.id))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                task.albumTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('${task.chapterName} · ${task.status.label}'),
              trailing: task.status == DownloadStatus.complete
                  ? TextButton(
                      onPressed: () => setState(() => actions.protect(task.id)),
                      child: const Text('永久保留'),
                    )
                  : PopupMenuButton<String>(
                      onSelected: (v) async {
                        switch (v) {
                          case '优先下载':
                            await actions.prioritize(task.id);
                          case '暂停':
                            await actions.pause(task.id);
                          case '继续':
                            await actions.resume(task.id);
                        }
                        if (mounted) {
                          setState(
                            () => message = v == '优先下载' ? '当前任务完成后优先下载此话' : '',
                          );
                        }
                      },
                      itemBuilder: (_) => [
                        for (final name
                            in task.status.isActive ? ['优先下载', '暂停'] : ['继续'])
                          PopupMenuItem(value: name, child: Text(name)),
                      ],
                    ),
            ),
      ],
    );
  }
}
