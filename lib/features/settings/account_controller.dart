import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/models/account.dart';
import '../../data/repositories/account_repository.dart';
import '../../providers/repositories.dart';
import 'settings_controller.dart';

final accountProvider =
    AsyncNotifierProvider<AccountController, AccountProfile?>(
      AccountController.new,
      retry: (_, _) => null,
    );

// 仅明确退出登录才使用游客空间。恢复期间与恢复失败时不读写本地账号数据。
final accountStorageUidProvider = Provider<int?>((ref) {
  final account = ref.watch(accountProvider);
  if (account.isLoading || account.hasError) return null;
  return account.requireValue?.id ?? 0;
});

// 只跟踪开关和账号 ID，签到后更新积分不会再次触发。
final automaticCheckInProvider = FutureProvider<CheckInResult?>((ref) async {
  if (!ref.watch(settingsProvider.select((s) => s.autoCheckIn))) return null;
  final repository = ref.watch(accountRepositoryProvider);
  // 先等会话恢复，再订阅 UID。恢复完成本身不应使正在等待的任务失效。
  await ref.read(accountProvider.future);
  if (!ref.mounted) return null;
  final uid = ref.watch(accountStorageUidProvider);
  if (!ref.mounted || uid == null || uid == 0) return null;
  if (repository.signedToday(uid)) {
    return const CheckInResult(alreadySigned: true);
  }
  final day = repository.localDay;
  bool canSubmit() =>
      ref.mounted &&
      ref.read(settingsProvider).autoCheckIn &&
      ref.read(accountStorageUidProvider) == uid &&
      day == repository.localDay;
  // 只重试提交前的网络错误。提交结果不明时，不能再次发起写入。
  for (var attempt = 0; ; attempt++) {
    try {
      await repository.prepareCheckIn();
      if (!canSubmit()) return null;
      return await ref
          .read(accountProvider.notifier)
          .autoCheckIn(uid, canSubmit);
    } on JmNetworkException {
      if (attempt >= 2 || !canSubmit()) rethrow;
      await Future<void>.delayed(Duration(seconds: 1 << attempt));
    }
    if (!canSubmit()) return null;
  }
}, retry: (_, _) => null);

final dailyStatusProvider = FutureProvider.autoDispose<DailyStatus?>((
  ref,
) async {
  final repository = ref.watch(accountRepositoryProvider);
  final profile = await ref.watch(accountProvider.future);
  if (profile == null || !ref.mounted) return null;
  // Tab 会保留页面；跨日后不能沿用昨天已签到的禁用状态。
  final now = DateTime.now();
  final midnight = DateTime(now.year, now.month, now.day + 1);
  final rollover = Timer(midnight.difference(now), () => ref.invalidateSelf());
  ref.onDispose(rollover.cancel);
  if (repository.signedToday(profile.id)) {
    return const DailyStatus(eventId: 0, signedToday: true);
  }
  return repository.dailyStatus();
}, retry: (_, _) => null);

class AccountController extends AsyncNotifier<AccountProfile?> {
  Completer<void>? _operation;
  bool get _busy => _operation != null;

  Future<CheckInResult?> autoCheckIn(int uid, bool Function() allowed) async {
    while (_operation != null) {
      await _operation!.future;
      if (!allowed()) return null;
    }
    if (!allowed()) return null;
    if (ref.read(accountRepositoryProvider).signedToday(uid)) {
      return const CheckInResult(alreadySigned: true);
    }
    return checkIn(canAutoSubmit: allowed);
  }

  @override
  Future<AccountProfile?> build() =>
      ref.read(accountRepositoryProvider).restore();

  Future<void> login(String username, String password) =>
      _changeAccount(() async {
        final profile = await ref
            .read(accountRepositoryProvider)
            .login(username, password);
        if (ref.mounted) state = AsyncData(profile);
      });

  /// 签到和资料刷新共用账号锁。等签到释放锁，但签到失败不妨碍读取资料。
  Future<void> syncOnOpen(Future<CheckInResult?> pendingCheckIn) async {
    final cached = state.value;
    if (cached == null) return;
    try {
      final checkIn = await pendingCheckIn;
      if (!ref.mounted) return;
      final synced = checkIn?.profile;
      // 仅复用本轮签到刚刷新的资料，恢复前台不能复用上一次的结果。
      if (synced != null &&
          !identical(cached, synced) &&
          identical(synced, state.value)) {
        return;
      }
    } on JmException catch (error) {
      if (error.code == 401) rethrow;
    }
    if (!ref.mounted || state.value?.id != cached.id || _busy) return;
    await refreshProfile();
  }

  /// 手动刷新积分、经验与等级；401 表示会话已失效。
  Future<void> refreshProfile() => _run(() async {
    final profile = await ref.read(accountRepositoryProvider).refresh();
    if (ref.mounted) state = AsyncData(profile);
  });

  Future<void> logout() => _changeAccount(() async {
    await ref.read(accountRepositoryProvider).logout();
    if (ref.mounted) state = const AsyncData(null);
  });

  Future<CheckInResult> checkIn({bool Function()? canAutoSubmit}) =>
      _run(() async {
        try {
          final result = await ref
              .read(accountRepositoryProvider)
              .checkIn(
                canAutoSubmit: canAutoSubmit,
                expectedUid: state.value?.id,
              );
          final profile = result.profile;
          if (ref.mounted && profile != null) state = AsyncData(profile);
          return result;
        } finally {
          if (ref.mounted) ref.invalidate(dailyStatusProvider);
        }
      });

  Future<void> _changeAccount(Future<void> Function() action) async {
    // 等待自动刷新或签到完成写入，防止旧资料覆盖新会话。
    final current = state.value?.id;
    if (_operation != null) {
      await _operation!.future;
      if (!ref.mounted || current != state.value?.id) {
        throw const JmException('账号已切换');
      }
    }
    await _run(action);
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    if (_busy || state.isLoading) {
      throw const JmException('账号操作进行中，请稍候');
    }
    _operation = Completer<void>();
    try {
      return await action();
    } finally {
      _operation!.complete();
      _operation = null;
    }
  }
}
