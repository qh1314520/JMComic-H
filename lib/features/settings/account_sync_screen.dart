import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/library_providers.dart';
import '../../providers/repositories.dart';
import '../../ui/theme/app_palette.dart';
import 'account_controller.dart';
import 'settings_group.dart';

class AccountSyncScreen extends ConsumerWidget {
  const AccountSyncScreen({super.key});

  String _status(AsyncValue<dynamic> value) => value.isLoading
      ? '同步中'
      : value.hasError
      ? '同步失败，稍后重试'
      : '同步完成';

  String _historyStatus(WidgetRef ref, int uid) {
    final history = ref.watch(cloudHistoryProvider(uid));
    if (history.isLoading || history.hasError) return _status(history);
    final count = ref.read(historySyncProvider).waiting(uid);
    return count == 0 ? '同步完成' : '$count 部待同步';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(accountStorageUidProvider);
    final prefs = ref.watch(prefsProvider);
    return SettingsPage(
      title: '账号同步与签到',
      groups: [
        if (uid != null && uid > 0) ...[
          SettingsGroup(
            heading: '同步状态',
            children: [
              SettingsLink(
                title: 'JM 收藏',
                value: _status(ref.watch(cloudSyncProvider)),
                onTap: () => ref.invalidate(cloudSyncProvider),
              ),
              SettingsLink(
                title: 'JM 历史',
                value: _historyStatus(ref, uid),
                onTap: () => ref.invalidate(cloudHistoryProvider(uid)),
              ),
            ],
          ),
          _Calendar(
            days: {
              ...?prefs.getStringList('calendar.$uid'),
              ?prefs.getString('account.daily.$uid'),
            },
          ),
        ] else
          const Text('请先登录 JM 账号'),
      ],
    );
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({required this.days});
  final Set<String> days;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  @override
  Widget build(BuildContext context) {
    final count = DateTime(month.year, month.month + 1, 0).day;
    final cells = [
      for (final w in '一二三四五六日'.split('')) w,
      for (var i = 1; i < month.weekday; i++) '',
      for (var i = 1; i <= count; i++) '$i',
    ];
    return SettingsGroup(
      heading: '签到日历 · 仅显示本机已确认的日期',
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () =>
                  setState(() => month = DateTime(month.year, month.month - 1)),
              icon: const Icon(Icons.chevron_left, semanticLabel: '上个月'),
            ),
            Expanded(
              child: Text(
                '${month.year} 年 ${month.month} 月',
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: () =>
                  setState(() => month = DateTime(month.year, month.month + 1)),
              icon: const Icon(Icons.chevron_right, semanticLabel: '下个月'),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width:
                  MediaQuery.sizeOf(context).width.clamp(
                    MediaQuery.textScalerOf(context).scale(230) + 52,
                    double.infinity,
                  ) -
                  52,
              child: Table(
                children: [
                  for (int i = 0; i < cells.length; i += 7)
                    TableRow(
                      children: [
                        for (int j = 0; j < 7; j++)
                          cell(
                            context,
                            i + j < cells.length ? cells[i + j] : '',
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget cell(BuildContext context, String text) {
    final day = int.tryParse(text);
    final signed =
        day != null &&
        widget.days.contains(
          DateTime(
            month.year,
            month.month,
            day,
          ).toIso8601String().substring(0, 10),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        text,
        textAlign: TextAlign.center,
        semanticsLabel: signed ? '$text 日已签到' : null,
        style: signed
            ? TextStyle(
                fontWeight: FontWeight.bold,
                color: context.palette.accentText,
                decoration: TextDecoration.underline,
              )
            : null,
      ),
    );
  }
}
