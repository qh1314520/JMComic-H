import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/app_sheet.dart';
import 'github_update.dart';

Future<void> showUpdateSheet(BuildContext context, AppRelease release) =>
    showAppSheet<void>(
      context,
      title: '发现新版本 ${release.version}',
      child: _UpdateSheet(release),
    );

class _UpdateSheet extends ConsumerStatefulWidget {
  const _UpdateSheet(this.release);
  final AppRelease release;

  @override
  ConsumerState<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends ConsumerState<_UpdateSheet> {
  CancelToken? _token;
  double _progress = 0;
  String? _error;

  @override
  void dispose() {
    _token?.cancel();
    super.dispose();
  }

  Future<void> _download() async {
    if (_token != null) return;
    final token = CancelToken();
    setState(() {
      _error = null;
      _token = token;
      _progress = 0;
    });
    try {
      await ref.read(updateProvider.notifier).downloadAndInstall(
        widget.release,
        token,
        (progress) {
          if (mounted && !token.isCancelled) {
            setState(() => _progress = progress);
          }
        },
      );
      if (mounted &&
          !token.isCancelled &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } on PlatformException catch (error) {
      _error = error.message ?? '无法启动安装，请使用浏览器下载';
    } on UpdateError catch (error) {
      _error = error.message;
    } catch (_) {
      if (!token.isCancelled) _error = '下载失败，请检查网络和可用空间后重试';
      if (token.cancelError?.error == 'size') _error = '安装包大小不匹配，请重新下载';
    } finally {
      if (mounted) setState(() => _token = null);
    }
  }

  Future<void> _browse() async {
    final release = widget.release;
    try {
      await openGitHub(release.asset?.url ?? release.page);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _error = '无法打开浏览器，请检查系统设置');
    }
  }

  @override
  Widget build(BuildContext context) {
    final release = widget.release;
    final asset = release.asset;
    final style = Theme.of(context).textTheme.bodyMedium;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (release.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .28,
                ),
                child: SingleChildScrollView(
                  child: Text(release.notes, style: style),
                ),
              ),
            ),
          Text(
            asset == null
                ? '没有可直接下载的适用安装包，请前往发布页查看。'
                : 'GitHub · ${asset.name} · ${(asset.size / 1048576).toStringAsFixed(1)} MB',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: style?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 18),
          if (_token != null) ...[
            LinearProgressIndicator(
              value: _progress,
              color: context.palette.accent,
            ),
            const SizedBox(height: 12),
            Text(
              _progress < 1
                  ? '正在下载 ${(_progress * 100).floor()}%'
                  : '正在校验并准备安装…',
              textAlign: TextAlign.center,
            ),
            if (_progress < 1)
              TextButton(
                onPressed: () => _token?.cancel(),
                child: const Text('取消下载'),
              ),
          ] else ...[
            if (defaultTargetPlatform == TargetPlatform.android &&
                asset != null)
              FilledButton(onPressed: _download, child: const Text('应用内下载并安装')),
            OutlinedButton(
              onPressed: _browse,
              child: Text(asset == null ? '查看 GitHub 发布页' : '在浏览器中下载'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('稍后再说'),
            ),
          ],
        ],
      ),
    );
  }
}
