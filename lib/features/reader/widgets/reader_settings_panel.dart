import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/theme/app_palette.dart';
import '../../../ui/widgets/app_surface.dart';
import '../../../ui/widgets/pressable.dart';
import '../reader_options.dart';
import '../../settings/reader_mode_picker.dart';
import '../../settings/settings_controller.dart';
import '../../settings/volume_page_turn_toggle.dart';

class ReaderSettingsPanel extends ConsumerWidget {
  const ReaderSettingsPanel({
    super.key,
    required this.brightness,
    required this.onModeChanged,
  });

  final ValueNotifier<double> brightness;
  final ValueChanged<ReaderMode> onModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final count = settings.preloadPages;
    final options = ref.watch(readerOptions);
    final palette = context.palette;
    final label = Theme.of(context).textTheme.bodyLarge;
    return SingleChildScrollView(
      primary: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          ReaderModePicker(
            scaleForAccessibility: true,
            selected: settings.readerMode,
            onChanged: onModeChanged,
          ),
          const VolumePageTurnToggle(compact: true),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Text('预加载页数', style: label)),
              for (final delta in [-1, 1]) ...[
                if (delta == 1)
                  SizedBox(
                    width: 32,
                    child: Text(
                      '$count',
                      textAlign: TextAlign.center,
                      style: label,
                    ),
                  ),
                IconButton(
                  color: palette.accent,
                  icon: Icon(
                    delta < 0 ? Icons.remove_rounded : Icons.add_rounded,
                    semanticLabel: delta < 0 ? '减少预加载' : '增加预加载',
                  ),
                  onPressed: count == (delta < 0 ? 1 : 10)
                      ? null
                      : () {
                          final latest = ref
                              .read(settingsProvider)
                              .preloadPages;
                          ref
                              .read(settingsProvider.notifier)
                              .setPreloadPages(latest + delta);
                        },
                ),
              ],
            ],
          ),
          const Divider(),
          const SizedBox(height: 12),
          ReaderBrightnessControl(brightness: brightness),
          const Divider(),
          for (final o in ReaderOption.values)
            if (o != ReaderOption.rtl || options.contains(ReaderOption.split))
              Row(
                children: [
                  Expanded(child: Text(o.label, style: label)),
                  Semantics(
                    label: o.label,
                    child: AppToggle(
                      value: options.contains(o),
                      onChanged: (v) =>
                          ref.read(readerOptions.notifier).set(o, v),
                    ),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}

class ReaderBrightnessControl extends StatelessWidget {
  const ReaderBrightnessControl({super.key, required this.brightness});
  final ValueNotifier<double> brightness;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final label = Theme.of(context).textTheme.bodyLarge;
    return ValueListenableBuilder<double>(
      valueListenable: brightness,
      builder: (context, value, _) {
        final percent = (value * 100).round();
        final brighter = (percent + 5).clamp(35, 100);
        final dimmer = (percent - 5).clamp(35, 100);
        return Column(
          children: [
            Row(
              children: [
                Expanded(child: Text('阅读亮度', style: label)),
                Text(
                  '$percent%',
                  style: TextStyle(color: palette.textSecondary),
                ),
              ],
            ),
            Row(
              children: [
                Icon(
                  Icons.brightness_low_rounded,
                  size: 18,
                  color: palette.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    slider: true,
                    label: '阅读亮度',
                    value: '$percent%',
                    increasedValue: '$brighter%',
                    decreasedValue: '$dimmer%',
                    onIncrease: percent < 100
                        ? () => brightness.value = brighter / 100
                        : null,
                    onDecrease: percent > 35
                        ? () => brightness.value = dimmer / 100
                        : null,
                    child: AppSlider(
                      value: value,
                      height: 48,
                      min: .35,
                      onChanged: (next) => brightness.value = next,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  Icons.brightness_high_rounded,
                  size: 18,
                  color: palette.textSecondary,
                ),
              ],
            ),
            Row(
              spacing: 6,
              children: [
                for (final preset in [35, 60, 80, 100])
                  Expanded(
                    child: Semantics(
                      selected: percent == preset,
                      button: true,
                      child: Pressable(
                        onTap: () => brightness.value = preset / 100,
                        borderRadius: BorderRadius.circular(22),
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: percent == preset
                                ? palette.accentSoft
                                : palette.surfaceMuted,
                            border: percent == preset
                                ? Border.all(color: palette.accent, width: 1.5)
                                : null,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$preset%',
                              style: TextStyle(
                                fontWeight: percent == preset
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
