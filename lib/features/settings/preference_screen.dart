import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/services/page_cache.dart';
import '../../providers/repositories.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/modal_visibility.dart';
import 'account_controller.dart';
import 'account_sync_screen.dart';
import 'blocking_controller.dart';
import 'rule_book.dart';
import 'route_diagnostics.dart';
import 'preference_choice.dart';
import 'settings_controller.dart';
import 'settings_group.dart';

enum _Section {
  reading('阅读设置', Icons.menu_book_rounded),
  search('搜索与筛选', Icons.manage_search_rounded),
  general('通用设置', Icons.tune_rounded);

  const _Section(this.title, this.icon);
  final String title;
  final IconData icon;
}

class PreferenceGroups extends ConsumerWidget {
  const PreferenceGroups({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsGroup(
    indent: 50,
    children: [
      _toggle(
        context,
        '自动签到',
        ref.watch(settingsProvider.select((s) => s.autoCheckIn)),
        ref.read(settingsProvider.notifier).setAutoCheckIn,
        icon: Icons.event_available_outlined,
      ),
      for (final section in _Section.values)
        SettingsLink(
          title: section.title,
          icon: section.icon,
          value: section == _Section.reading
              ? ref.watch(settingsProvider.select((s) => s.readerMode.label))
              : null,
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => _PreferenceScreen(section: section),
            ),
          ),
        ),
      SettingsLink(
        title: '关于 JMComic-H',
        icon: Icons.info_outline_rounded,
        onTap: () => context.push('/license'),
      ),
    ],
  );
}

class _PreferenceScreen extends ConsumerStatefulWidget {
  const _PreferenceScreen({required this.section});

  final _Section section;

  @override
  ConsumerState<_PreferenceScreen> createState() => _PreferenceScreenState();
}

class _PreferenceScreenState extends ConsumerState<_PreferenceScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.section == _Section.general) _loadCacheSize();
  }

  void _toast(String text) => showAppToast(context, text);
  int? _cacheBytes;
  int _cacheRequest = 0;
  Future<void> _loadCacheSize() async {
    final request = ++_cacheRequest;
    final cache = ref.read(pageCacheProvider);
    final networkCache = Directory(
      p.join(cache.cacheDirectory.path, DefaultCacheManager.key),
    );
    final sizes = await Future.wait([
      cache.sizeBytes(),
      PageCache.directorySize(networkCache),
    ]);
    if (mounted && request == _cacheRequest) {
      setState(() => _cacheBytes = sizes.first + sizes.last);
    }
  }

  Future<void> _clearCache() async {
    try {
      await Future.wait([
        ref.read(pageCacheProvider).clear(),
        ref.read(coverCacheProvider).clear(),
      ]);
    } catch (_) {
      if (mounted) _toast('部分缓存未清理，请稍后重试');
      return;
    }
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    if (!mounted) return;
    await _loadCacheSize();
    if (!mounted) return;
    _toast('图片与阅读缓存已清理');
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  Future<void> _openLineSheet() async {
    await showAppSheet<void>(
      context,
      barrierColor: Colors.transparent,
      title: '线路与图源',
      child: Consumer(
        builder: (sheet, ref, _) {
          final host = ref.watch(apiHostProvider);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SettingsValue(
                '当前 API',
                host.when(
                  data: (value) => value,
                  loading: () => '自动测速中',
                  error: (_, _) => '暂不可用',
                ),
              ),
              SettingsValue('图片 CDN', ref.watch(imageHostProvider)),
              const Flexible(child: RouteDiagnostics()),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton.icon(
                  icon: const Icon(Icons.speed_rounded, size: 21),
                  onPressed: host.isLoading
                      ? null
                      : () async {
                          ref.invalidate(domainResolverProvider);
                          try {
                            await ref.read(apiHostProvider.future);
                            if (sheet.mounted) showAppToast(sheet, '测速完成');
                          } catch (_) {
                            if (sheet.mounted) {
                              showAppToast(sheet, '测速失败，请检查网络');
                            }
                          }
                        },
                  label: Text(host.isLoading ? '测速中' : '重新测速'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmClearCache() async {
    final confirmed = await showAppModal<bool>(
      context: context,
      barrierColor: Colors.transparent,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AppSheet(
        title: '清理图片与阅读缓存？',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '保留收藏、历史和下载文件。',
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: context.palette.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: const Text('清理'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) await _clearCache();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final actions = ref.read(settingsProvider.notifier);
    return SettingsPage(
      title: widget.section.title,
      groups: switch (widget.section) {
        _Section.reading => [
          SettingsGroup(
            children: [
              PreferenceChoice<ReaderMode>(
                title: '默认阅读模式',
                value: settings.readerMode,
                choices: [
                  for (final mode in ReaderMode.values) (mode, mode.label),
                ],
                onChanged: actions.setReaderMode,
              ),
              PreferenceChoice<int>(
                title: '预加载页数',
                value: settings.preloadPages,
                choices: [for (var i = 1; i <= 10; i++) (i, '$i 页')],
                onChanged: actions.setPreloadPages,
              ),
              _toggle(
                context,
                '音量键翻页',
                settings.volumePageTurn,
                actions.setVolumePageTurn,
                disabledHint: defaultTargetPlatform == TargetPlatform.android
                    ? null
                    : 'iOS 系统不开放应用拦截音量键',
              ),
            ],
          ),
        ],
        _Section.search => [_search(settings)],
        _Section.general => [
          SettingsGroup(
            children: [
              PreferenceChoice<ThemeMode>(
                title: '主题模式',
                value: settings.themeMode,
                choices: const [
                  (ThemeMode.system, '跟随系统'),
                  (ThemeMode.light, '浅色'),
                  (ThemeMode.dark, '深色'),
                ],
                onChanged: actions.setThemeMode,
              ),
              SettingsLink(title: '线路与图源', onTap: _openLineSheet),
              if ((ref.watch(accountStorageUidProvider) ?? 0) > 0)
                SettingsLink(
                  title: '账号同步与签到',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AccountSyncScreen(),
                    ),
                  ),
                ),
              SettingsLink(
                title: '清理图片缓存',
                value: _cacheBytes == null ? '计算中' : _formatBytes(_cacheBytes!),
                onTap: _confirmClearCache,
              ),
            ],
          ),
        ],
      },
    );
  }

  Widget _search(AppSettings settings) {
    final blocking = ref.watch(blockingProvider);
    final owner = ref.watch(accountStorageUidProvider);
    return SettingsGroup(
      children: [
        _toggle(
          context,
          '简繁同步检索',
          settings.autoTraditionalSearch,
          ref.read(settingsProvider.notifier).setAutoTraditionalSearch,
        ),
        SettingsLink(
          title: '关键词屏蔽',
          value: owner == null
              ? '—'
              : blocking.enabled
              ? '${blocking.words.length} 个'
              : '已关闭',
          onTap: owner == null ? null : () => _showBlockedTags(context, owner),
        ),
      ],
    );
  }

  Future<void> _showBlockedTags(BuildContext context, int owner) async {
    final controller = TextEditingController();
    await showAppModal<void>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (modalContext) => Consumer(
        builder: (context, ref, _) {
          if (ref.watch(accountStorageUidProvider) != owner) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted &&
                  ModalRoute.of(context)?.isCurrent == true) {
                Navigator.of(context).pop();
              }
            });
            return const SizedBox.shrink();
          }
          final blocking = ref.watch(blockingProvider);
          final actions = ref.read(blockingProvider.notifier);
          final tags = blocking.words;
          final rules = ref.watch(ruleBook);
          final palette = context.palette;
          void add() {
            final value = controller.text.trim();
            if (value.isEmpty) return;
            actions.add(owner, value);
            controller.clear();
          }

          return AppSheet(
            maxHeightFactor: .72,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '关键词屏蔽',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      AppToggle(
                        value: blocking.enabled,
                        onChanged: (value) => actions.setEnabled(owner, value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => add(),
                          decoration: InputDecoration(
                            hintText: '标题、作者、简介或标签',
                            filled: true,
                            fillColor: palette.surfaceMuted,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 46,
                        child: FilledButton(
                          onPressed: add,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('添加'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (tags.isNotEmpty) ...[
                    const Text('点按关键词设置匹配字段、精确匹配或白名单'),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          for (final word in tags) {
                            ref.read(ruleBook.notifier).set(owner, word, null);
                          }
                          actions.clear(owner);
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: palette.textTertiary,
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('全部清除'),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in tags)
                          InputChip(
                            backgroundColor: palette.surfaceMuted,
                            shape: const StadiumBorder(),
                            side: BorderSide(color: palette.accentSoft),
                            label: Text(
                              rules[tag]?.allowed == true ? '白名单 · $tag' : tag,
                            ),
                            onPressed: () => editRule(context, ref, owner, tag),
                            deleteIcon: const Icon(
                              Icons.close_rounded,
                              size: 15,
                            ),
                            onDeleted: () {
                              ref.read(ruleBook.notifier).set(owner, tag, null);
                              actions.remove(owner, tag);
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
    controller.dispose();
  }
}

Widget _toggle(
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
