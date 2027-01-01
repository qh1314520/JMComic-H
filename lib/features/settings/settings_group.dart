import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/pressable.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.title, required this.groups});
  final String title;
  final List<Widget> groups;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.canvas,
    body: Stack(
      children: [
        Positioned.fill(
          child: SafeArea(
            top: false,
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.paddingOf(context).top + AppHeader.contentStart,
                16,
                32,
              ),
              itemCount: groups.length,
              separatorBuilder: (_, _) => const SizedBox(height: 20),
              itemBuilder: (_, index) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: groups[index],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AppBackHeader(
            title: title,
            onBack: () => Navigator.of(context).maybePop(),
          ),
        ),
      ],
    ),
  );
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.children,
    this.indent = 16,
    this.heading,
  });
  final List<Widget> children;
  final double indent;
  final String? heading;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (heading != null)
          Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 7),
            child: Semantics(
              header: true,
              child: Text(
                heading!,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
        Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, child) in children.indexed) ...[
                if (index > 0)
                  Divider(
                    indent: indent,
                    height: 1,
                    thickness: 1 / MediaQuery.devicePixelRatioOf(context),
                    color: palette.border,
                  ),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class SettingsLink extends StatelessWidget {
  const SettingsLink({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.choice = false,
    this.icon,
    this.value,
  });
  final String title;
  final String? subtitle;
  final bool choice;
  final IconData? icon;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final heading = Text(
      title,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: p.textPrimary,
      ),
    );
    final label = subtitle == null
        ? heading
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: 2),
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ],
          );
    final detail = Text(
      value ?? '',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 14,
        color: choice ? p.accentText : p.textSecondary,
      ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      child: Pressable(
        onTap: onTap,
        scale: false,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: p.textPrimary),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    if (value == null) return label;
                    if (bounds.maxWidth <
                        MediaQuery.textScalerOf(context).scale(190)) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [label, const SizedBox(height: 3), detail],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(flex: 3, child: label),
                        const SizedBox(width: 8),
                        Flexible(
                          flex: 2,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: detail,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 4),
              if (onTap != null)
                Icon(
                  choice
                      ? Icons.unfold_more_rounded
                      : Icons.chevron_right_rounded,
                  size: 20,
                  color: p.textTertiary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsValue extends StatelessWidget {
  const SettingsValue(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final valueText = Text(
          value.replaceFirst(RegExp(r'https?://'), ''),
          textAlign: TextAlign.end,
          softWrap: true,
          style: Theme.of(context).textTheme.bodySmall,
        );
        final labelText = Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium,
        );
        if (bounds.maxWidth < MediaQuery.textScalerOf(context).scale(240)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelText,
              const SizedBox(height: 3),
              Align(alignment: Alignment.centerLeft, child: valueText),
            ],
          );
        }
        return Row(
          children: [
            labelText,
            const SizedBox(width: 12),
            Expanded(child: valueText),
          ],
        );
      },
    ),
  );
}

Widget settingsToggle(
  BuildContext context,
  String label,
  bool value,
  ValueChanged<bool> change, {
  IconData? icon,
  String? disabledHint,
}) {
  final enabled = disabledHint == null;
  final active = enabled && value;
  final onTap = enabled ? () => change(!active) : null;
  return Semantics(
    container: true,
    label: label,
    hint: disabledHint,
    enabled: enabled,
    toggled: active,
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 22, color: context.palette.textPrimary),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: context.palette.textPrimary,
                    ),
                  ),
                  if (disabledHint != null)
                    Text(
                      disabledHint,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            AppToggle(value: active, onChanged: enabled ? change : null),
          ],
        ),
      ),
    ),
  );
}
