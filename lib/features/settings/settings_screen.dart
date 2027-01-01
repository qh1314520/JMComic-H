import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../providers/library_providers.dart';
import '../../providers/repositories.dart';
import '../../ui/theme/app_motion.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/app_dock.dart';
import '../../ui/widgets/app_top_bar.dart';
import '../../ui/widgets/modal_visibility.dart';
import '../../ui/widgets/app_refresh_indicator.dart';
import '../library/library_controller.dart';
import 'preference_screen.dart';
import 'profile_card.dart';
import 'profile_menu.dart';
import 'reader_avatar.dart';
import '../home/home_controller.dart';
import 'account_controller.dart';
import 'settings_group.dart';
import 'settings_controller.dart';

final _legacyCount = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(databaseProvider).legacyHistoryCount(),
);

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _scroll = ScrollController();
  bool _accountBusy = false;

  @override
  void initState() {
    super.initState();
    Future<void>(() {
      if (mounted) {
        ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toggleTheme() {
    final next = context.isDark ? ThemeMode.light : ThemeMode.dark;
    ref.read(settingsProvider.notifier).setThemeMode(next);
    HapticFeedback.selectionClick();
  }

  void _toast(String text) {
    showAppToast(context, text);
  }

  bool _onScroll(ScrollNotification n) {
    ref.read(homeChromeVisibleProvider.notifier).handleScroll(n);
    return false;
  }

  Future<void> _openLoginSheet() async {
    final account = ref.read(accountProvider);
    if (_accountBusy || account.isLoading || account.value != null) return;
    final controller = ref.read(accountProvider.notifier);
    await showAppModal<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AppSheet(
        title: '登录 JMComic 账号',
        child: SingleChildScrollView(
          child: _LoginForm(onLogin: controller.login),
        ),
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final id = ref.read(accountProvider).value?.id;
    final confirmed = await confirmRemoval(
      context,
      title: '退出本机登录？',
      action: '退出账号',
    );
    if (!mounted || !confirmed || ref.read(accountProvider).value?.id != id) {
      return;
    }
    await _accountAction(() async {
      await ref.read(accountProvider.notifier).logout();
      if (mounted) _toast('已退出本机登录');
    });
  }

  Future<void> _checkIn() => _accountAction(() async {
    final result = await ref.read(accountProvider.notifier).checkIn();
    if (!mounted) return;
    if (!result.alreadySigned) HapticFeedback.mediumImpact();
    final reward = result.reward;
    _toast(
      result.alreadySigned
          ? '今日已签到'
          : reward == null
          ? '签到成功'
          : '签到成功：$reward',
    );
  });

  Future<void> _refreshAccount() => _accountAction(() async {
    try {
      await ref.read(accountProvider.notifier).refreshProfile();
      if (mounted) ref.invalidate(avatarProvider);
    } on JmNetworkException {
      if (mounted) _toast('网络连接失败，已保留原有资料');
      return;
    }
    if (mounted) _toast('资料已更新');
  });

  Future<void> _accountAction(Future<void> Function() action) async {
    if (_accountBusy) return;
    setState(() => _accountBusy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) _toast(friendlyError(error));
    } finally {
      if (mounted) setState(() => _accountBusy = false);
    }
  }

  void _openLibrary(int tab) {
    ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
    ref.read(libraryTabSeedProvider.notifier).seed(tab);
    if (tab == 0) ref.invalidate(cloudSyncProvider);
    if (tab == 1) ref.invalidate(historyProvider);
    context.go('/library');
  }

  Future<void> _importHistory() async {
    final profile = ref.read(accountProvider).value;
    final legacy = ref.read(_legacyCount).asData?.value ?? 0;
    if (profile == null || legacy == 0 || _accountBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: AppMotion.menu,
              curve: AppMotion.curve,
            ),
      builder: (dialog) => AlertDialog(
        title: const Text('导入旧版阅读进度？'),
        content: Text(
          '旧版的 $legacy 条本机记录没有账号标记。确认属于 ${profile.name} 后再导入。已有进度优先，导入后其他账号不可见。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _accountAction(() async {
      if (ref.read(accountProvider).value?.id != profile.id) return;
      final count = await ref
          .read(databaseProvider)
          .importLegacyHistory(profile.id);
      if (!mounted) return;
      ref.invalidate(_legacyCount);
      ref.invalidate(historyProvider(profile.id));
      ref.invalidate(albumHistoryProvider);
      _toast('已导入 $count 条阅读进度');
    });
  }

  Future<void> _refreshPage() async {
    if (ref.read(accountProvider).value == null) return;
    await Future.wait([refreshFavorites(ref), _refreshAccount()]);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(accountProvider.select((value) => value.value?.id), (_, _) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
      ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
    });
    final palette = context.palette;
    final account = ref.watch(accountProvider);
    final profile = account.value;
    final autoBusy = ref.watch(
      automaticCheckInProvider.select((a) => a.isLoading),
    );
    final daily = profile == null || autoBusy
        ? null
        : ref.watch(dailyStatusProvider);
    final signed = daily?.asData?.value?.signedToday == true;
    final busy =
        autoBusy ||
        _accountBusy ||
        account.isLoading ||
        daily?.isLoading == true;
    final failed = daily?.hasError == true;
    final expired =
        daily?.error is JmException &&
        (daily?.error as JmException).code == 401;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final inset = (MediaQuery.sizeOf(context).width - 500) / 2;
    final margin = inset > 16 ? inset : 16.0;
    final String action;
    final VoidCallback? onAction;
    if (profile != null && autoBusy) {
      action = '签到中';
      onAction = null;
    } else if (busy) {
      action = '加载中';
      onAction = null;
    } else if (expired) {
      action = '重新登录';
      onAction = () async {
        await _confirmLogout();
        if (mounted) await _openLoginSheet();
      };
    } else if (profile == null) {
      action = '登录后签到';
      onAction = _openLoginSheet;
    } else if (failed) {
      action = '重查状态';
      onAction = () => ref.invalidate(dailyStatusProvider);
    } else {
      action = signed ? '已签到' : '每日签到';
      onAction = signed ? null : _checkIn;
    }
    return Scaffold(
      backgroundColor: palette.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: AppRefreshWrapper(
                origin: topInset + AppHeader.extent,
                onRefresh: _refreshPage,
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(
                    margin,
                    topInset + AppHeader.contentStart,
                    margin,
                    bottom + AppDock.clearanceFor(context),
                  ),
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ProfileCard(
                        profile: profile,
                        imageHost: ref.watch(imageHostProvider),
                        title:
                            profile?.name ??
                            (account.isLoading ? '我的账号' : '未登录'),
                        favoriteCount: profile == null
                            ? null
                            : ref.watch(favoritesProvider).asData?.value.length,
                        onLogin:
                            profile != null || _accountBusy || account.isLoading
                            ? null
                            : _openLoginSheet,
                        error: account.hasError
                            ? friendlyError(account.error!)
                            : expired
                            ? '会话已失效，请重新登录'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      LibraryShortcuts(
                        onOpen: _openLibrary,
                        action: action,
                        onAction: onAction,
                      ),
                      const SizedBox(height: 14),
                      const PreferenceGroups(),
                      if (profile != null &&
                          (ref.watch(_legacyCount).asData?.value ?? 0) > 0) ...[
                        const SizedBox(height: 14),
                        SettingsGroup(
                          children: [
                            SettingsLink(
                              title: '导入旧版阅读进度',
                              subtitle: '旧记录保持独立，确认归属后再导入',
                              onTap: _importHistory,
                            ),
                          ],
                        ),
                      ],
                      if (profile != null || account.hasError) ...[
                        const SizedBox(height: 14),
                        SettingsGroup(
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 54),
                                textStyle: Theme.of(context)
                                    .textTheme
                                    .titleSmall,
                                foregroundColor: context.isDark
                                    ? const Color(0xFFF87171)
                                    : const Color(0xFFB91C1C),
                              ),
                              onPressed: _accountBusy ? null : _confirmLogout,
                              child: const Text('退出账号'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ScrollChrome(
              child: AppHeader(
                inset: 6,
                child: CenteredTitle(
                  title: '我的',
                  trailing: Semantics(
                    label: context.isDark ? '切换至浅色' : '切换至深色',
                    button: true,
                    onTap: _toggleTheme,
                    child: ExcludeSemantics(
                      child: IconButton(
                        key: const ValueKey('my-theme-toggle'),
                        tooltip: null,
                        icon: Icon(
                          context.isDark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 23,
                        ),
                        onPressed: _toggleTheme,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginForm extends StatefulWidget {
  const _LoginForm({required this.onLogin});

  final Future<void> Function(String, String) onLogin;

  @override
  State<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<_LoginForm> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入账号和密码');
      return;
    }
    _password.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onLogin(username, password);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = friendlyError(error);
        });
      }
    }
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: context.palette.surfaceMuted,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TextField(
        controller: _username,
        enabled: !_submitting,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        textInputAction: TextInputAction.next,
        decoration: _decoration('账号 / 邮箱'),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _password,
        enabled: !_submitting,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: _decoration('密码'),
      ),
      if (_error case final String error)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(error, textAlign: TextAlign.center),
        ),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        height: 46,
        child: FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? '登录中' : '登录'),
        ),
      ),
    ],
  );
}
