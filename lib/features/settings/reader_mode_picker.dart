import 'package:material_ui/material_ui.dart';

import '../../ui/widgets/segmented_control.dart';
import 'settings_controller.dart';

class ReaderModePicker extends StatelessWidget {
  const ReaderModePicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.scaleForAccessibility = false,
  });

  final ReaderMode selected;
  final ValueChanged<ReaderMode> onChanged;
  final bool scaleForAccessibility;

  @override
  Widget build(BuildContext context) {
    final scaledLabel = MediaQuery.textScalerOf(context).scale(14);
    return AppSegmentedControl<ReaderMode>(
      height: scaleForAccessibility && scaledLabel >= 28
          ? scaledLabel * 1.45 + 12
          : 48,
      segments: [
        for (final mode in ReaderMode.values)
          AppSegment(value: mode, label: mode.label),
      ],
      selected: selected,
      onChanged: onChanged,
    );
  }
}
