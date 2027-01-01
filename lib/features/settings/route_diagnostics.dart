import 'package:material_ui/material_ui.dart';

import '../../core/network/route_book.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/theme/app_palette.dart';

class RouteDiagnostics extends StatelessWidget {
  const RouteDiagnostics({super.key});
  @override
  Widget build(BuildContext context) {
    final book = RouteBook.shared;
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) {
        final entries =
            book.entries.entries
                .where((e) => e.key.startsWith('${book.network}|'))
                .toList()
              ..sort((a, b) => b.value.score.compareTo(a.value.score));
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(),
              Text(
                '网络诊断 · ${book.network}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Row(
                children: [
                  const Expanded(child: Text('弱网阅读模式')),
                  Semantics(
                    label: '弱网阅读模式',
                    child: AppToggle(value: book.weak, onChanged: book.setWeak),
                  ),
                ],
              ),
              Text(
                '弱网时仅预取一页，减少并发图源请求。',
                style: TextStyle(
                  color: context.palette.textSecondary,
                  fontSize: 13,
                ),
              ),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('等待本次网络的请求样本'),
                ),
              for (final e in entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    e.key.split('|').skip(1).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${e.value.ms} ms · 成功 ${e.value.good} / ${e.value.good + e.value.bad}${e.value.kbps > 0 ? ' · ${e.value.kbps} KB/s' : ''}',
                  ),
                  trailing: Text(
                    e.value.cooling ? '冷却中' : '${e.value.score} 分',
                    style: TextStyle(color: context.palette.accentText),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
