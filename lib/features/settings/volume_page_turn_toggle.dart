import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_surface.dart';
import 'settings_controller.dart';

class VolumePageTurnToggle extends ConsumerWidget {
  const VolumePageTurnToggle({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = defaultTargetPlatform == TargetPlatform.android;
    final settings = ref.watch(settingsProvider);
    final palette = context.palette;
    final toggle = AppToggle(
      value: enabled && settings.volumePageTurn,
      onChanged: enabled
          ? ref.read(settingsProvider.notifier).setVolumePageTurn
          : null,
    );

    if (compact) {
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('音量键翻页'),
                if (!enabled)
                  Text(
                    'iOS 系统不开放应用拦截音量键',
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          toggle,
        ],
      );
    }

    return Semantics(
      label: '音量键翻页',
      value: !enabled
          ? 'iOS 不支持'
          : settings.volumePageTurn
          ? '开启'
          : '关闭',
      hint: enabled ? null : 'iOS 系统不开放应用拦截音量键',
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '音量键翻页',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: palette.textPrimary,
                    ),
                  ),
                  if (!enabled) ...[
                    const SizedBox(height: 3),
                    Text(
                      'iOS 系统不开放应用拦截音量键',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            toggle,
          ],
        ),
      ),
    );
  }
}
