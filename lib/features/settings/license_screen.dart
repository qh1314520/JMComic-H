import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import 'settings_group.dart';

class LicenseScreen extends StatelessWidget {
  const LicenseScreen({super.key});

  static const _groups = {
    '框架与应用': [
      ('Flutter / Dart', 'BSD-3-Clause · 跨平台 UI 与 Dart 运行时'),
      ('Riverpod', 'MIT · 状态管理与依赖注入'),
      ('Dio', 'MIT · HTTP 客户端'),
    ],
    '数据与缓存': [
      ('shared_preferences', 'BSD-3-Clause · 轻量本地偏好'),
      ('sqflite', 'BSD-2-Clause · 本地 SQLite 存储'),
      ('flutter_cache_manager', 'MIT · 网络图片缓存'),
      ('scrollable_positioned_list', 'BSD-3-Clause · 定位滚动列表'),
      ('path_provider', 'BSD-3-Clause · 应用目录访问'),
      ('crypto / PointyCastle', 'BSD-3-Clause · 协议摘要与密码学原语'),
    ],
    '字体、图标与字词表': [
      ('系统字体', '界面文字跟随设备的系统字体。'),
      ('OpenCC', 'Apache License 2.0 · 简繁检索字词表'),
      ('Material Icons', 'Google LLC · SDK 随附 CC BY 4.0 声明'),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SettingsPage(
      title: '开源许可与致谢',
      groups: [
        for (final group in _groups.entries)
          SettingsGroup(
            heading: group.key,
            children: [
              for (final (name, license) in group.value)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        license,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
