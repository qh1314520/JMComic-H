<div align="center">

<img src="assets/icon/app_icon.png" alt="JMComic-H 应用图标" width="112" height="112" />

# JMComic-H

**从发现到阅读，把喜欢的作品放进书架。**

基于 Flutter 构建的 JMComic 第三方阅读客户端，面向 Android 与 iOS。

<p>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.50.3-02569B?style=flat-square&amp;logo=flutter&amp;logoColor=white" alt="Flutter 3.50.3" /></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-3.14.3-0175C2?style=flat-square&amp;logo=dart&amp;logoColor=white" alt="Dart 3.14.3" /></a>
  <img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white" alt="Android 7.0 及以上" />
  <img src="https://img.shields.io/badge/iOS-15.0%2B-555555?style=flat-square&amp;logo=apple&amp;logoColor=white" alt="iOS 工程目标为 15.0 及以上" />
  <a href="https://github.com/qh1314520/JMComic-H/blob/main/LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-blue?style=flat-square" alt="GPL-3.0 许可证" /></a>
</p>

流式与逐页阅读 · 简繁同步搜索 · 章节下载 · 收藏与阅读进度 · 浅色与深色主题

[功能特性](#功能特性) · [获取与安装](#获取与安装) · [快速开始](#快速开始) · [常见问题](#常见问题) · [参与贡献](#参与贡献)

</div>

> [!IMPORTANT]
> 本项目仅面向年满 18 周岁的成年人。使用前请确认符合所在地法律法规及第三方服务条款。
>
> JMComic-H 为独立第三方客户端，与 JMComic / 禁漫天堂及其关联方无隶属、合作或授权关系。项目本身不提供、不托管、不分发漫画内容。

## 功能特性

### 发现与搜索

| 功能 | 说明 |
| --- | --- |
| 首页与分类 | 浏览最新作品，通过分类、排序与时间范围筛选，支持分页与下拉刷新 |
| 全屏搜索 | 通过标题、作者关键词查找作品，输入纯数字 JM 编号可直达详情 |
| 简繁同步检索 | 并行检索原词、简体与繁体，合并结果并去重，可在设置中关闭 |
| 标签筛选 | 支持包含、排除与自定义标签，结合排序缩小搜索范围 |
| 每周必看 | 按期数浏览周刊内容，查看历史期数 |
| 作品详情 | 查看简介、作者、标签与章节，支持评论及回复，作者与标签可继续搜索 |

### 阅读与书架

- **两种阅读模式** — 流式阅读与逐页阅读随时切换，逐页模式支持双指缩放。
- **沉浸阅读** — 点按显示或隐藏工具栏，配合页码、进度条与章节目录定位内容。
- **续读与跨章** — 自动保存阅读进度，支持上一话、下一话与章节边界切换。
- **图片预加载** — 可调整预加载页数，图源失败时尝试备用线路，单页加载失败可重试。
- **收藏与历史** — 本地收藏、云端收藏快照与阅读历史集中管理，支持搜索和批量操作。
- **章节下载** — 下载任务可暂停、继续、重试或删除，已完成的章节可离线阅读。

### 账号与体验

- 登录后查看账号资料、云端收藏与签到状态，支持自动签到。
- 支持浅色、深色与跟随系统外观，适配系统减少动态效果设置。
- 首页、分类、书架与我的各自保留导航和滚动状态。
- 提供图片缓存清理、线路诊断与开源许可查看入口。

## 获取与安装

当前仓库尚未发布 GitHub Release，暂不提供安装包下载入口。可按下文从源码构建。

| 平台 | 要求与状态 |
| --- | --- |
| Android | Android 7.0 / API 24 及以上，提供应用工程与 APK 构建方式 |
| iOS | 工程部署目标为 iOS 15.0 及以上，需要 macOS、Xcode 与签名配置，尚未完成 iOS 构建及真机验证 |
| Web 与桌面 | 当前仓库未提供对应平台工程 |

> [!WARNING]
> Android 工程的 Release 构建当前使用调试签名。正式分发前请配置自己的发布签名，并妥善保管密钥。不同签名的安装包无法直接覆盖安装，卸载会删除应用沙盒中的数据。

## 快速开始

### 准备环境

| 工具 | 要求 |
| --- | --- |
| Flutter / Dart | 当前开发环境使用 Flutter 3.50.3 / Dart 3.14.3，Dart 版本约束见 `pubspec.yaml` |
| Android 工具链 | Android SDK Platform 37，兼容项目 Gradle 9.5 与 Android Gradle Plugin 9.3.1 的 JDK，建议使用 JDK 21 |
| iOS 工具链 | macOS 与支持 iOS 15.0 部署目标的 Xcode，按 Flutter 提示准备平台依赖 |
| Git | 用于获取源码，私有仓库需要对应访问权限 |

```bash
git clone https://github.com/qh1314520/JMComic-H.git
cd JMComic-H
flutter doctor
flutter pub get
```

先处理 `flutter doctor` 中与目标平台相关的环境问题，再连接设备。

```bash
flutter devices
flutter run -d <device-id>
```

将 `<device-id>` 替换为 `flutter devices` 输出的设备标识。

### 构建 Android APK

```bash
# 调试构建
flutter build apk --debug

# Release 构建，正式分发前需先配置发布签名
flutter build apk --release
```

默认产物分别位于 `build/app/outputs/flutter-apk/app-debug.apk` 和 `build/app/outputs/flutter-apk/app-release.apk`。

Android 工程当前配置为 `minSdk = 24`、`compileSdk = 37`、`targetSdk = 37`。签名配置位于 `android/app/build.gradle.kts`，请勿将签名文件、密码或本机配置提交到仓库。

### 构建 iOS

在 macOS 上准备 Flutter 与 Xcode 环境，安装依赖后打开工程。

```bash
flutter pub get
open ios/Runner.xcworkspace
```

在 Xcode 中选择 `Runner` target，在 `Signing & Capabilities` 配置开发团队和唯一 Bundle Identifier，并确认部署目标满足 iOS 15.0 要求。

```bash
# 构建供后续签名使用的应用
flutter build ios --release --no-codesign

# 配置签名后构建
flutter build ios --release
```

若 Flutter 提示需要额外的 Swift Package Manager 或 CocoaPods 配置，请按当前工具链提示完成。未签名产物无法直接安装到普通 iPhone。

## 使用指南

1. **查找作品** — 从首页、分类或每周必看进入详情，也可使用关键词或 JM 编号搜索。
2. **开始阅读** — 在详情中选择章节，通过阅读器工具栏切换模式、查看目录或调整设置。
3. **整理书架** — 在收藏、历史与下载分页查看作品，长按进入批量管理。
4. **离线阅读** — 保持应用在前台完成章节下载，随后从书架的下载分页进入。
5. **账号与偏好** — 在「我的」中登录、查看签到状态，进入阅读设置、搜索与筛选或通用设置调整体验。

## 技术栈与目录

| 层次 | 主要技术 |
| --- | --- |
| 应用与界面 | Flutter、Material 3、`material_ui`、`cupertino_ui` |
| 状态与路由 | Riverpod、go_router |
| 网络 | Dio、connectivity_plus |
| 本地存储 | SQLite / sqflite、shared_preferences |
| 图片与文件 | flutter_cache_manager、自定义 ImageProvider、path_provider |
| 搜索字词转换 | OpenCC 字词表，随资源保留对应许可 |

```text
lib/
├── main.dart          # 应用初始化
├── app.dart           # 主题与应用配置
├── router.dart        # 页面路由
├── core/              # 模型、网络与基础服务
├── data/              # 本地存储与数据仓库
├── features/          # 首页、分类、搜索、详情、阅读器、书架与设置
├── providers/         # 依赖注入与共享状态
└── ui/                # 主题、通用组件与动效
android/               # Android 工程
ios/                   # iOS 工程
assets/                # 图标、字词表及第三方许可
shaders/               # 界面着色器
```

具体依赖版本以 `pubspec.yaml` 与 `pubspec.lock` 为准。

## 常见问题

<details>
<summary><strong>首页或图片加载失败怎么办？</strong></summary>

先确认设备网络可用，在「我的 → 通用设置 → 线路与图源」查看诊断信息并重新检测线路，再返回页面刷新或点按失败图片重试。第三方服务的域名、接口与可用性可能变化，客户端无法保证服务持续可用。

</details>

<details>
<summary><strong>为什么下载在退出应用后暂停？</strong></summary>

下载队列当前在应用前台执行。进程结束后，未完成任务会在下次启动时显示为暂停，需要手动继续。建议保持应用在前台，确认章节下载完成后再离线阅读。

</details>

<details>
<summary><strong>收藏和阅读进度会同步到哪里？</strong></summary>

登录后可读取并同步云端收藏，客户端按账号保存收藏快照，网络异常时继续展示已有数据。阅读历史与阅读进度保存在本机，不应视为跨设备同步或云端备份。

</details>

<details>
<summary><strong>清理缓存或卸载会影响下载吗？</strong></summary>

缓存与离线下载是不同的管理入口。删除下载会移除所选作品的离线章节，卸载应用会删除整个应用沙盒，包括下载、本地历史与设置。操作前请确认需要保留的数据。

</details>

<details>
<summary><strong>可以直接安装到 iPhone 吗？</strong></summary>

仓库提供 iOS 工程，尚未提供经过验证的 iOS 安装包。需要在 macOS 上使用 Xcode 构建、配置签名并自行验证，Android APK 无法在 iOS 上安装。

</details>

<details>
<summary><strong>目前有哪些功能限制？</strong></summary>

暂未接入月榜、网页专属操作和 GitHub 自动更新检测。离线下载保存在应用沙盒，下载任务需要应用保持前台运行。账号相关功能还受第三方服务的权限与接口状态影响。

</details>

## 参与贡献

欢迎通过 [Issues](https://github.com/qh1314520/JMComic-H/issues) 反馈问题，或通过 [Pull Requests](https://github.com/qh1314520/JMComic-H/pulls) 提交改进。访问私有仓库及其协作页面需要相应权限。

反馈时请提供应用版本、系统版本、复现步骤、预期结果和实际表现。日志与截图请先脱敏，移除账号资料、密码、Cookie、令牌、设备标识及私人路径，避免上传阅读内容。

修改前可先阅读对应功能目录，优先复用现有主题与组件，页面通过状态层和数据仓库访问数据。提交前运行静态分析，并验证受影响的平台与操作路径。

```bash
flutter analyze
```

## 许可证与第三方资源

项目代码采用 [GNU General Public License v3.0](https://github.com/qh1314520/JMComic-H/blob/main/LICENSE)。修改、再分发及衍生作品请遵循许可证要求。

第三方依赖、图标与资源分别遵循各自许可证，相关文本保留于资源目录及依赖包中，可在应用「我的 → 关于 JMComic-H」查看开源许可。感谢 Flutter、Dart、Riverpod、go_router、Dio、OpenCC 及其他开源项目。

## 免责声明

所有作品信息、图片与评论来自用户主动访问的第三方服务，相关权利归原作者及权利人所有。请尊重版权，仅在获得合法授权且符合当地法律与服务条款的前提下使用。

项目作者不对第三方服务的可用性、内容合法性或账号状态作出保证。请勿将本项目用于侵权、违法传播或其他违反服务条款的行为。

<div align="center">

[返回顶部](#jmcomic-h)

</div>
