import '../errors/jm_exception.dart';
import '../utils/json_utils.dart';

class AccountProfile {
  const AccountProfile({
    required this.id,
    required this.name,
    this.avatar,
    this.level,
    this.levelName,
    this.coins,
    this.exp,
    this.nextLevelExp,
    this.expPercent,
    this.favoriteCapacity,
  });

  factory AccountProfile.fromJson(
    Map<String, dynamic> json, {
    AccountProfile? previous,
  }) {
    final id = jInt(json['uid']);
    final name = json['username'];
    if (id <= 0 || name is! String || name.trim().isEmpty) {
      throw const JmFormatException('登录响应缺少账号资料');
    }
    // 部分资料响应不包含头像字段；只有明确返回空值时才清掉同一账号的旧头像。
    final hasAvatar = json.containsKey('photo') || json.containsKey('avatar');
    final photo = json['photo'];
    final raw = photo is String && photo.trim().isNotEmpty
        ? photo
        : json['avatar'];
    return AccountProfile(
      id: id,
      name: name.trim(),
      avatar: !hasAvatar && previous?.id == id
          ? previous?.avatar
          : raw is String
          ? jStringOrNull(raw)
          : null,
      level: jIntOrNull(json['level']),
      levelName: jStringOrNull(json['level_name']),
      coins: jIntOrNull(json['coin']),
      exp: jIntOrNull(json['exp']),
      nextLevelExp: jIntOrNull(json['nextLevelExp']),
      expPercent: double.tryParse(jString(json['expPercent'])),
      favoriteCapacity: jIntOrNull(json['album_favorites_max']),
    );
  }

  final int id;
  final String name;
  final String? avatar;
  final int? level;
  final String? levelName;
  final int? coins;
  final int? exp;
  final int? nextLevelExp;
  final double? expPercent;
  final int? favoriteCapacity;

  double? get progress {
    final reported = expPercent;
    if (reported != null && reported.isFinite && reported >= 0) {
      return (reported > 1 ? reported / 100 : reported)
          .clamp(0.0, 1.0)
          .toDouble();
    }
    final current = exp;
    final next = nextLevelExp;
    return current != null && next != null && next > 0
        ? (current / next).clamp(0.0, 1.0).toDouble()
        : null;
  }

  Map<String, Object?> toJson() => {
    'uid': id,
    'username': name,
    'photo': avatar,
    'level': level,
    'level_name': levelName,
    'coin': coins,
    'exp': exp,
    'nextLevelExp': nextLevelExp,
    'expPercent': expPercent?.isFinite == true ? expPercent : null,
    'album_favorites_max': favoriteCapacity,
  };
}

class DailyStatus {
  const DailyStatus({required this.eventId, required this.signedToday});

  factory DailyStatus.fromJson(Map<String, dynamic> json, DateTime now) {
    final eventId = jInt(json['daily_id']);
    final record = json['record'];
    if (eventId <= 0 || record is! List) {
      throw const JmFormatException('站点未返回签到活动，可能需要重新登录');
    }
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    final today = {'${now.year}-$month-$day', '$month-$day', day, '${now.day}'};
    final todayRecords = record
        .expand<Object?>((row) => row is List ? row : [row])
        .whereType<Map>()
        .where((row) => today.contains(jString(row['date']).trim()));
    final signs = todayRecords
        .map((row) {
          // 月历中已过期的未签日为 false，当天可签到和未来日期为 null。
          // 此处已筛到今天。缺少签名字段仍视为未知，不能发起自动签到。
          final value = row['signed'] ?? row['is_sign'];
          return value ?? (row.containsKey('signed') ? false : null);
        })
        .where(
          (value) => const [
            true,
            false,
            0,
            1,
            '0',
            '1',
            'true',
            'false',
          ].contains(value is String ? value.trim().toLowerCase() : value),
        );
    return DailyStatus(
      eventId: eventId,
      signedToday: signs.isEmpty ? null : signs.any((value) => jBool(value)),
    );
  }

  final int eventId;
  final bool? signedToday;
}
