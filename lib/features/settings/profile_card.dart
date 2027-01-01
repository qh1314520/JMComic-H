import 'package:material_ui/material_ui.dart';

import '../../core/models/account.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/pressable.dart';
import 'reader_avatar.dart';
import 'settings_group.dart';

class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.profile,
    required this.title,
    required this.onLogin,
    this.favoriteCount,
    this.imageHost,
    this.error,
  });
  final AccountProfile? profile;
  final int? favoriteCount;
  final String? imageHost, error;
  final String title;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    final user = profile;
    final p = context.palette;
    final capacity = user?.favoriteCapacity;
    final count = user == null ? null : favoriteCount;
    final text = Theme.of(context).textTheme;
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.headlineSmall?.copyWith(fontSize: 20),
        ),
        if (user?.levelName case final name?) ...[
          const SizedBox(height: 3),
          Text(name, style: text.titleSmall?.copyWith(color: p.accentText)),
        ],
        const SizedBox(height: 4),
        Text(
          error ?? (user == null ? '登录后同步收藏和历史' : 'UID ${user.id}'),
          style: text.bodySmall,
        ),
      ],
    );
    final avatar = SizedBox.square(
      dimension: 60,
      child: ClipOval(
        child: ReaderAvatar(profile: user, imageHost: imageHost),
      ),
    );
    final login = user == null ? onLogin : null;
    final arrow = Icon(
      Icons.chevron_right_rounded,
      size: 20,
      color: p.textTertiary,
    );
    return SettingsGroup(
      children: [
        Semantics(
          container: true,
          button: login != null,
          hint: login != null ? '登录' : null,
          child: Pressable(
            onTap: login,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final scaler = MediaQuery.textScalerOf(context);
                  if (bounds.maxWidth < 100 + scaler.scale(14) * 9) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            avatar,
                            const Spacer(),
                            if (login != null) arrow,
                          ],
                        ),
                        const SizedBox(height: 10),
                        identity,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      avatar,
                      const SizedBox(width: 12),
                      Expanded(child: identity),
                      if (login != null) arrow,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        if (user != null)
          _ProfileStats(level: user.level, coins: user.coins, count: count),
        if (user != null &&
            (user.progress != null ||
                user.exp != null ||
                count != null ||
                capacity != null))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              spacing: 8,
              children: [
                if (user.progress != null || user.exp != null)
                  _meter(
                    context,
                    '等级经验',
                    user.exp,
                    user.nextLevelExp,
                    user.progress,
                  ),
                if (count != null || capacity != null)
                  _meter(
                    context,
                    '收藏容量',
                    count,
                    capacity,
                    count != null && capacity != null && capacity > 0
                        ? count / capacity
                        : null,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _meter(
    BuildContext context,
    String title,
    int? current,
    int? max,
    double? ratio,
  ) {
    final p = context.palette;
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              Text(
                current == null && max == null
                    ? '${((ratio ?? 0) * 100).round()}%'
                    : '${current ?? '—'}/${max ?? '—'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        if (ratio != null) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            semanticsLabel: title,
            value: ratio.clamp(0.0, 1.0),
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: p.accent,
            backgroundColor: p.surfaceMuted,
          ),
        ],
      ],
    );
  }
}

class _ProfileStats extends StatelessWidget {
  const _ProfileStats({
    required this.level,
    required this.coins,
    required this.count,
  });

  final int? level, coins, count;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('等级', level == null ? '—' : 'LV $level'),
      ('J coins', coins?.toString() ?? '—'),
      ('收藏', count?.toString() ?? '—'),
    ];
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final stacked =
              bounds.maxWidth < MediaQuery.textScalerOf(context).scale(20) * 13;
          Widget stat(String label, String value) {
            final number = Text(value, style: text.headlineSmall);
            final caption = Text(
              label,
              style: text.bodySmall?.copyWith(fontSize: 13),
            );
            return MergeSemantics(
              child: stacked
                  ? SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [caption, number],
                      ),
                    )
                  : Column(spacing: 5, children: [number, caption]),
            );
          }

          if (stacked) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                spacing: 8,
                children: [
                  for (final (label, value) in items) stat(label, value),
                ],
              ),
            );
          }
          return Row(
            children: [
              for (final (label, value) in items)
                Expanded(child: stat(label, value)),
            ],
          );
        },
      ),
    );
  }
}
