import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../update/github_update.dart';
import '../update/update_sheet.dart';
import 'about_sky.dart';
import 'license_screen.dart';
import 'settings_controller.dart';
import 'settings_group.dart';

class AboutScreen extends ConsumerStatefulWidget {
  const AboutScreen({super.key});

  @override
  ConsumerState<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends ConsumerState<AboutScreen> {
  bool _checking = false;
  String? _status;

  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _status = null;
    });
    try {
      final release = await ref.read(updateProvider.notifier).check();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (release == null) {
        _status = '已是最新版本';
      } else {
        setState(() => _checking = false);
        await showUpdateSheet(context, release);
      }
    } on UpdateError catch (error) {
      _status = error.message;
    } catch (_) {
      _status = '无法读取版本信息，请稍后重试';
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openProject() async {
    try {
      await openGitHub(projectUrl);
    } catch (_) {
      if (mounted) showAppToast(context, '无法打开浏览器');
    }
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    final height = size.height - safe.vertical;
    final gap = ((height - 540) * .16).clamp(12.0, 60.0);
    final logoSize = (height * .13).clamp(68.0, 96.0);
    final compact = height < 610;
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: palette.canvas,
      body: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: size.height),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: safe.top + 56 + gap + logoSize + 84,
                child: CustomPaint(painter: AboutSky(dark: context.isDark)),
              ),
              SafeArea(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      children: [
                        _identity(context, gap, logoSize, compact),
                        _links(context),
                      ],
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        18,
                        compact ? 14 : 32,
                        18,
                        compact ? 12 : 28,
                      ),
                      child: Text(
                        '第三方客户端，与 JMComic 官方无关。\n作品、封面和商标归各自权利人所有。',
                        textAlign: TextAlign.center,
                        style: theme.bodySmall?.copyWith(
                          color: palette.textTertiary,
                          height: 1.65,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _identity(
    BuildContext context,
    double gap,
    double logoSize,
    bool compact,
  ) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final version = ref.watch(installedVersionProvider);
    final release = ref.watch(updateProvider);
    final status =
        _status ?? (release == null ? null : '新版 ${release.version}');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: CenteredTitle(
            title: '关于',
            leading: Center(
              child: IconButton.filledTonal(
                tooltip: '返回',
                style: IconButton.styleFrom(
                  backgroundColor: palette.surface.withValues(alpha: .68),
                  foregroundColor: palette.textPrimary,
                ),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ),
        SizedBox(height: gap),
        _BookIcon(size: logoSize),
        SizedBox(height: compact ? 12 : 20),
        Text(
          'JMComic-H',
          style: theme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          version.when(
            data: (value) => '版本 $value',
            error: (_, _) => '版本信息暂不可用',
            loading: () => '正在读取版本…',
          ),
          style: theme.bodyMedium?.copyWith(
            color: palette.textSecondary,
            letterSpacing: .45,
          ),
        ),
        SizedBox(height: compact ? 14 : 22),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(158, 46),
            backgroundColor: const Color(0xFF1469DB),
            disabledBackgroundColor: palette.accentSoft,
            disabledForegroundColor: palette.accentText,
            textStyle: theme.titleSmall,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          ),
          icon: _checking
              ? SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.accentText,
                  ),
                )
              : const Icon(Icons.refresh_rounded, size: 20),
          label: Text(_checking ? '正在检查更新…' : '检查更新'),
          onPressed: _checking ? null : _check,
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: gap.clamp(compact ? 28.0 : 36.0, 48.0),
          ),
          child: Center(
            child: status == null
                ? null
                : Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: compact ? 4 : 8,
                    ),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        status,
                        textAlign: TextAlign.center,
                        style: theme.bodySmall?.copyWith(
                          color: release == null
                              ? palette.textSecondary
                              : palette.accentText,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _links(BuildContext context) {
    final palette = context.palette;
    final auto = ref.watch(settingsProvider.select((s) => s.autoCheckUpdates));
    final change = ref.read(settingsProvider.notifier).setAutoCheckUpdates;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SettingsGroup(
          indent: 62,
          children: [
            _AboutItem(
              icon: Icons.autorenew_rounded,
              label: '自动检查更新',
              onTap: () => change(!auto),
              trailing: AppToggle(value: auto, onChanged: change),
            ),
            _AboutItem(
              icon: Icons.code_rounded,
              label: 'GitHub 项目主页',
              onTap: _openProject,
              trailing: Icon(
                Icons.north_east_rounded,
                size: 19,
                color: palette.textTertiary,
              ),
            ),
            _AboutItem(
              icon: Icons.article_outlined,
              label: '开源许可与致谢',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const LicenseScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookIcon extends StatelessWidget {
  const _BookIcon({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: context.isDark
            ? const [Color(0xFF273E61), Color(0xFF15233F)]
            : const [Colors.white, Color(0xFFEAF4FF)],
      ),
      borderRadius: BorderRadius.circular(size * .26),
      border: Border.all(
        color: Colors.white.withValues(alpha: context.isDark ? .2 : .95),
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF2457B8).withValues(alpha: .2),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: Image.asset(
      'assets/profile/launch_book.png',
      excludeFromSemantics: true,
    ),
  );
}

class _AboutItem extends StatelessWidget {
  const _AboutItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: ListTile(
        minTileHeight: MediaQuery.sizeOf(context).height < 640 ? 54 : 62,
        horizontalTitleGap: 12,
        minLeadingWidth: 34,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: p.accentSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            color: context.isDark
                ? const Color(0xFF78B5FF)
                : const Color(0xFF1469DB),
            size: 21,
          ),
        ),
        title: Text(
          label,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(fontWeight: FontWeight.w500),
        ),
        trailing:
            trailing ??
            Icon(Icons.chevron_right_rounded, size: 22, color: p.textTertiary),
        onTap: onTap,
      ),
    );
  }
}
