import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import 'settings_group.dart';

class LicenseScreen extends StatefulWidget {
  const LicenseScreen({super.key});

  @override
  State<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends State<LicenseScreen> {
  static const _info = MethodChannel('app.jmcomic.jmcomic_h/app_info');
  late final _version = _info.invokeMethod<String>('version');
  static const _groups = {
    '框架与应用': [
      (
        'Liquid Glass / GlassTabBar',
        'MIT · Glass HQ / unzoid / ktiays · 底栏布局与动效',
      ),
      ('dock-gl.js', 'MIT · 画心人（simot0etf）· 底栏透镜与手势'),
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
      title: '关于 JMComic-H',
      groups: [
        Column(
          children: [
            const SizedBox(height: 14),
            Semantics(
              image: true,
              label: 'JMComic-H 应用图标',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset(
                  'assets/icon/app_icon.png',
                  width: 84,
                  height: 84,
                  excludeFromSemantics: true,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('JMComic-H', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            FutureBuilder<String?>(
              future: _version,
              builder: (context, version) => Text(
                version.hasData
                    ? '版本 ${version.data}'
                    : version.hasError
                    ? '版本信息暂不可用'
                    : '正在读取版本信息…',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        SettingsGroup(
          heading: '漫画阅读',
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '浏览最新漫画与每周必看，按标题、作者、简介和标签屏蔽关键词。支持流式阅读、逐页阅读、章节续读与离线下载。',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        SettingsGroup(
          heading: '作品与版权',
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'JMComic-H 是第三方阅读客户端，与 JMComic 官方无关。作品、封面和商标归各自权利人所有。',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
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
