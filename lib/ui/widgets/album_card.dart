import 'package:material_ui/material_ui.dart';

import '../../core/models/album.dart';
import '../theme/app_palette.dart';
import 'pressable.dart';
import 'smart_cover.dart';

class AlbumCard extends StatelessWidget {
  const AlbumCard({
    super.key,
    required this.album,
    this.onTap,
    this.onLongPress,
    this.showAuthor = true,
    this.titleSize = 13,
    this.authorSize = 11.5,
    this.coverCacheWidth = 130,
    this.radius = 14,
    this.showBorder = true,
  });

  final AlbumSummary album;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showAuthor;
  final double titleSize;
  final double authorSize;
  final double coverCacheWidth;
  final double radius;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final cover = SmartCover(
      albumId: album.id,
      imageUrl: album.coverUrl,
      logicalWidth: coverCacheWidth,
      borderRadius: BorderRadius.circular(radius),
    );
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(radius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: showBorder
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(color: palette.border, width: 0.6),
                    ),
                    child: cover,
                  )
                : cover,
          ),
          const SizedBox(height: 8),
          Text(
            album.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: titleSize,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
          if (showAuthor && album.author.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              album.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: palette.textSecondary,
                fontSize: authorSize,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
