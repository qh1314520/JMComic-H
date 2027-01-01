import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/album.dart';
import '../../core/errors/jm_exception.dart';
import '../../data/local/history_entry.dart';
import '../../providers/repositories.dart';
import '../../providers/library_providers.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/theme/app_palette.dart';

enum ShelfView {
  all('全部'),
  unread('未阅读'),
  active('阅读中'),
  done('已读完'),
  changed('有更新'),
  gone('已失效');

  const ShelfView(this.label);
  final String label;
}

enum ShelfOrder {
  original('默认顺序'),
  recent('最近阅读'),
  updated('作品更新'),
  progress('阅读进度'),
  title('作品名称'),
  timeline('阅读时间轴');

  const ShelfOrder(this.label);
  final String label;
}

String readingDay(int ms, DateTime now) {
  if (ms <= 0) return '云端历史';
  final date = DateTime.fromMillisecondsSinceEpoch(ms);
  final local = DateTime(date.year, date.month, date.day);
  if (local == DateTime(now.year, now.month, now.day)) return '今天';
  if (local == DateTime(now.year, now.month, now.day - 1)) return '昨天';
  return local.toString().substring(0, 10);
}

int shelfDate(int n) => n < 100000000000 ? n * 1000 : n;
typedef ShelfData = Map<String, Map<String, dynamic>>;

class ShelfNotes extends Notifier<ShelfData> {
  late int uid;
  bool running = false;
  int _token = 0;
  String get key => 'shelf.notes.$uid';
  @override
  ShelfData build() {
    uid = ref.watch(historyUidProvider) ?? 0;
    running = false;
    _token++;
    final raw = ref.watch(prefsProvider).getString(key);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> save(ShelfData changed) async {
    state = {
      ...state,
      for (final e in changed.entries) e.key: {...?state[e.key], ...e.value},
    };
    await ref.read(prefsProvider).setString(key, jsonEncode(state));
  }

  Future<void> mark(Iterable<String> ids, bool done) {
    final at = DateTime.now().millisecondsSinceEpoch;
    return save({
      for (final id in ids)
        id: {...?state[id], 'mark': done ? at : 0, if (done) 'new': 0},
    });
  }

  Future<(int, int)> check(List<AlbumSummary> albums) async {
    if (running) return (0, 0);
    final generation = _token;
    bool active() =>
        ref.mounted &&
        generation == _token &&
        (ref.read(historyUidProvider) ?? 0) == uid;
    running = true;
    final stop = Completer<void>();
    Timer? wait;
    final release = ref.onDispose(() {
      wait?.cancel();
      stop.complete();
    });
    int failures = 0, checked = 0;
    final changed = <String, Map<String, dynamic>>{};
    try {
      for (final album in albums) {
        if (!active()) break;
        final old = state[album.id] ?? {};
        try {
          final detail = await ref
              .read(albumRepositoryProvider)
              .detail(album.id);
          if (!active()) break;
          final ids = detail.chapters.map((e) => e.id).toList();
          final prior = old['ids'] as List?;
          final count = prior == null
              ? 0
              : ids.where((id) => !prior.contains(id)).length;
          changed[album.id] = {
            'ids': ids,
            'gone': false,
            'date': shelfDate(detail.updatedAt),
            'last': ids.lastOrNull ?? album.id,
            if (count > 0 ||
                (old['photos'] != null && detail.totalPhotos > old['photos']))
              'new': DateTime.now().millisecondsSinceEpoch,
            'photos': detail.totalPhotos,
          };
          checked++;
        } on JmApiException catch (e) {
          if (e.code == 404 || e.code == 410) {
            changed[album.id] = {'gone': true};
            checked++;
          } else {
            failures++;
          }
        } catch (_) {
          failures++;
        }
        if (!active()) break;
        if (changed.length >= 10) {
          await save(changed);
          changed.clear();
        }
        if (failures >= 3 && checked == 0) {
          failures = albums.length;
          break;
        }
        if (album != albums.last) {
          final tick = Completer<void>();
          wait = Timer(const Duration(milliseconds: 180), tick.complete);
          await Future.any([tick.future, stop.future]);
        }
      }
      if (active() && changed.isNotEmpty) await save(changed);
      if (active() && failures == 0) {
        await ref
            .read(prefsProvider)
            .setInt('$key.checked', DateTime.now().millisecondsSinceEpoch);
      }
      return (checked, failures);
    } finally {
      release();
      if (active()) running = false;
    }
  }
}

final shelfNotes = NotifierProvider<ShelfNotes, ShelfData>(ShelfNotes.new);

ShelfView statusOf(Map<String, dynamic>? info, HistoryEntry? entry) {
  if (info?['gone'] == true) return ShelfView.gone;
  final read = entry?.updatedAt ?? 0;
  final manual = info?['mark'] as int? ?? 0;
  if ((info?['new'] ?? 0) > read && (info?['new'] ?? 0) > manual) {
    return ShelfView.changed;
  }
  if (manual > 0 && manual >= read) return ShelfView.done;
  if (entry == null) return ShelfView.unread;
  if ((info?['date'] ?? 0) > read && read > 0) return ShelfView.changed;
  if (entry.progress == 1 &&
      (info?['last'] ?? entry.album.id) == entry.chapterId) {
    return ShelfView.done;
  }
  return ShelfView.active;
}

Future<void> showShelfOptions(
  BuildContext context, {
  required bool history,
  required ShelfView view,
  required ShelfOrder order,
  required void Function(ShelfView, ShelfOrder) apply,
  required VoidCallback scan,
}) => showAppSheet<void>(
  context,
  title: '筛选与排序',
  child: Builder(
    builder: (sheet) {
      Widget choice(String name, bool selected, VoidCallback action) =>
          ListTile(
            title: Text(name),
            trailing: selected
                ? Icon(Icons.check_rounded, color: context.palette.accentText)
                : null,
            onTap: () {
              Navigator.pop(sheet);
              action();
            },
          );
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!history)
              ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('检测更新与失效'),
                onTap: () {
                  Navigator.pop(sheet);
                  scan();
                },
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final v in ShelfView.values)
                  if (!history || v != ShelfView.gone)
                    ChoiceChip(
                      label: Text(v.label),
                      selected: view == v,
                      onSelected: (_) {
                        Navigator.pop(sheet);
                        apply(v, order);
                      },
                    ),
              ],
            ),
            const Divider(),
            for (final s in ShelfOrder.values)
              if (history || s != ShelfOrder.timeline)
                choice(s.label, order == s, () => apply(view, s)),
          ],
        ),
      );
    },
  ),
);
