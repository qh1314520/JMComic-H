import 'dart:async';

import '../../core/network/route_book.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../providers/library_providers.dart';
import '../../providers/repositories.dart';
import '../../ui/widgets/app_surface.dart';
import '../../ui/widgets/app_dock.dart';
import '../../ui/widgets/modal_visibility.dart';
import '../home/home_controller.dart';
import '../library/library_controller.dart';
import '../search/global_search_overlay.dart';
import '../settings/account_controller.dart';
import '../settings/reader_avatar.dart';
import '../settings/settings_controller.dart';
import '../update/github_update.dart';
import '../update/update_sheet.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<List<ConnectivityResult>> _network;
  Timer? _recovery;
  final _dockBackdrop = GlobalKey();
  DateTime _opened = DateTime.now();
  bool _syncing = false;
  int? _retryProfile;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdates());
    unawaited(_syncProfile());
    _network = Connectivity().onConnectivityChanged.listen((links) {
      RouteBook.shared.links(links);
      _recovery?.cancel();
      if (links.any((link) => link != ConnectivityResult.none)) {
        _recovery = Timer(const Duration(seconds: 1), _recoverOnline);
      }
    }, onError: (Object _) {});
  }

  void _onResume() {
    unawaited(_checkUpdates());
    final now = DateTime.now();
    if (!DateUtils.isSameDay(now, _opened)) {
      _opened = now;
      ref.invalidate(automaticCheckInProvider);
    }
    _recoverOnline();
    unawaited(_syncProfile());
  }

  Future<void> _checkUpdates() async {
    if (!mounted || !ref.read(settingsProvider).autoCheckUpdates) return;
    AppRelease? release;
    try {
      release = await ref.read(updateProvider.notifier).check(automatic: true);
    } catch (_) {
      // Automatic checks stay quiet when offline. Manual checks report errors.
      return;
    }
    if (!mounted ||
        release == null ||
        !ref.read(settingsProvider).autoCheckUpdates ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true ||
        appModalVisible.value ||
        ref.read(globalSearchLayerProvider) != SearchLayer.closed) {
      return;
    }
    await showUpdateSheet(context, release);
  }

  Future<void> _syncProfile() async {
    if (_syncing || !mounted) return;
    _syncing = true;
    _retryProfile = null;
    int? uid;
    try {
      uid = (await ref.read(accountProvider.future))?.id;
      if (!mounted ||
          uid == null ||
          ref.read(accountStorageUidProvider) != uid) {
        return;
      }
      await ref
          .read(accountProvider.notifier)
          .syncOnOpen(ref.read(automaticCheckInProvider.future));
      if (mounted && ref.read(accountStorageUidProvider) == uid) {
        _expired = null;
        ref.invalidate(avatarProvider);
      }
    } on JmNetworkException {
      _retryProfile = uid;
    } on JmException catch (error) {
      if (error.code == 401 &&
          mounted &&
          uid != null &&
          ref.read(accountStorageUidProvider) == uid) {
        reportExpired(uid);
      }
    } catch (_) {
      // 静默刷新失败时保留本机资料，手动下拉仍可查看错误。
    } finally {
      _syncing = false;
    }
  }

  int? _expired;
  void reportExpired(int uid) {
    if (_expired == uid) return;
    _expired = uid;
    showAppToast(context, '登录已失效，请在「我的」重新登录');
  }

  void _recoverOnline() {
    if (!mounted ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    ref.read(coverRetryProvider.notifier).retry();
    ref.invalidate(cloudHistoryProvider);
    final result = ref.read(automaticCheckInProvider);
    // 提交后的未知结果由仓库转为业务错误，不自动重发。
    if (!result.isLoading && result.error is JmNetworkException) {
      ref.invalidate(automaticCheckInProvider);
    }
    if (_retryProfile != null &&
        _retryProfile == ref.read(accountStorageUidProvider)) {
      unawaited(_syncProfile());
    }
    if (ref.read(dailyStatusProvider.exists) &&
        ref.read(dailyStatusProvider).error is JmNetworkException) {
      ref.invalidate(dailyStatusProvider);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _recovery?.cancel();
    _network.cancel();
    super.dispose();
  }

  void _onTap(int index) {
    closeGlobalSearch(ref);
    ref.read(homeChromeVisibleProvider.notifier).setVisible(true);
    if (index == 2) {
      ref.invalidate(historyProvider);
      ref.invalidate(cloudHistoryProvider);
      ref.invalidate(cloudSyncProvider);
    }
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(automaticHistoryProvider);
    ref.listen(accountStorageUidProvider, (_, next) {
      if (next != _expired) _expired = null;
    });
    ref.listen(automaticCheckInProvider, (_, next) {
      if (next.isLoading) return;
      final result = next.asData?.value;
      if (result == null || result.alreadySigned) return;
      final reward = result.reward;
      showAppToast(context, reward == null ? '自动签到成功' : '自动签到成功：$reward');
    });
    final searchLayer = ref.watch(globalSearchLayerProvider);
    final searchOpen = searchLayer != SearchLayer.closed;
    final libraryMode = widget.navigationShell.currentIndex == 2
        ? ref.watch(libraryModeProvider)
        : LibraryMode.browse;
    final hideBottom = searchOpen || libraryMode != LibraryMode.browse;

    return PopScope(
      canPop: !searchOpen && widget.navigationShell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || searchOpen) return;
        if (libraryMode != LibraryMode.browse) {
          ref.read(libraryModeProvider.notifier).back();
          return;
        }
        _onTap(0);
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Offstage(
                // Keep the source tab painted for the full-screen search blur.
                offstage: searchLayer == SearchLayer.results,
                child: ExcludeSemantics(
                  excluding: searchOpen,
                  child: IgnorePointer(
                    ignoring: searchOpen,
                    child: DockBackdrop(
                      key: _dockBackdrop,
                      child: TickerMode(
                        enabled: !searchOpen,
                        child: widget.navigationShell,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (searchOpen) const Positioned.fill(child: GlobalSearchOverlay()),
            ValueListenableBuilder<bool>(
              valueListenable: appModalVisible,
              builder: (context, modalOpen, _) {
                final keyboardVisible =
                    MediaQuery.viewInsetsOf(context).bottom > 0;
                if (hideBottom || modalOpen || keyboardVisible) {
                  return const SizedBox.shrink();
                }
                return Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: ScrollChrome(
                    bottom: true,
                    child: AppDock(
                      backdropKey: _dockBackdrop,
                      currentIndex: widget.navigationShell.currentIndex,
                      onTap: _onTap,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
