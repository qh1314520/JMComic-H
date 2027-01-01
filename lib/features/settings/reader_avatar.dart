import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/account.dart';
import '../../core/utils/image_urls.dart';
import '../../providers/repositories.dart';

final avatarProvider = FutureProvider.autoDispose
    .family<Uint8List, ({int uid, String url, bool relative})>(
      (ref, key) => ref
          .watch(coverCacheProvider)
          .loadAvatar(key.uid, key.url, relative: key.relative),
      retry: (_, _) => null,
    );

class ReaderAvatar extends StatelessWidget {
  const ReaderAvatar({super.key, this.profile, this.imageHost});

  final AccountProfile? profile;
  final String? imageHost;

  @override
  Widget build(BuildContext context) {
    final fallback = Image.asset(
      'assets/icon/app_icon.png',
      cacheWidth: 240,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    );
    final user = profile;
    if (user == null) return fallback;
    final url = resolveAvatarUrl(imageHost, user.avatar);
    if (url == null) return fallback;
    final key = (
      uid: user.id,
      url: url,
      relative: !Uri.parse(user.avatar!.trim()).hasAuthority,
    );
    return Consumer(
      key: ValueKey(key),
      builder: (context, ref, _) {
        final request = avatarProvider(key);
        final result = ref.watch(request);
        if (result.hasError && !result.isLoading) {
          ref.listen(coverRetryProvider, (_, _) => ref.invalidate(request));
        }
        final data = result.value;
        if (data == null) return fallback;
        return Image.memory(
          data,
          cacheWidth: 300,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          frameBuilder: (_, child, frame, _) =>
              frame == null ? fallback : child,
          errorBuilder: (_, _, _) => fallback,
        );
      },
    );
  }
}
