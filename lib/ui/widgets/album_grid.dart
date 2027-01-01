import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/album.dart';
import '../../providers/album_filter.dart';
import 'album_card.dart';
import 'empty_state.dart';
import 'skeleton.dart';

class AlbumGridSliver extends ConsumerWidget {
  const AlbumGridSliver({
    super.key,
    required this.albums,
    required this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 28),
    this.crossAxisCount,
    this.childAspectRatio = 0.53,
    this.mainAxisExtent,
    this.emptySliver,
    this.crossAxisSpacing = 12,
    this.mainAxisSpacing = 20,
    this.titleSize = 13,
    this.authorSize = 11.5,
    this.coverCacheWidth = 130,
    this.radius = 11,
    this.showBorder = true,
    this.skipBlocking = false,
    this.marks = const {},
  });

  final List<AlbumSummary> albums;
  final ValueChanged<AlbumSummary> onTap;
  final ValueChanged<AlbumSummary>? onLongPress;
  final EdgeInsets padding;
  final int? crossAxisCount;
  final double childAspectRatio;
  final double? mainAxisExtent;
  final Widget? emptySliver;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final double titleSize;
  final double authorSize;
  final double coverCacheWidth;
  final double radius;
  final bool showBorder, skipBlocking;
  final Map<String, String> marks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(albumFilterProvider);
    final visible = skipBlocking ? albums : filter.visibleAlbums(albums);
    if (visible.isEmpty && emptySliver != null) return emptySliver!;
    if (visible.isEmpty && albums.isNotEmpty) {
      return const SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.filter_alt_off_rounded,
          title: '当前内容已被关键词屏蔽',
        ),
      );
    }
    final columns = crossAxisCount ?? 3;
    return SliverPadding(
      padding: padding,
      sliver: ArrivingGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          childAspectRatio: childAspectRatio,
          mainAxisExtent: mainAxisExtent,
          crossAxisSpacing: crossAxisSpacing,
          mainAxisSpacing: mainAxisSpacing,
        ),
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final album = visible[index];
          if (!skipBlocking && filter.check(album) == AlbumVisibility.pending) {
            filter.request(album);
            return SkeletonPulse(child: GridSkeletonCell(index: index));
          }
          return Semantics(
            identifier: 'album-${album.id}',
            child: Stack(
              fit: StackFit.expand,
              children: [
                AlbumCard(
                  album: album,
                  onTap: () => onTap(album),
                  onLongPress: onLongPress == null
                      ? null
                      : () => onLongPress!(album),
                  titleSize: titleSize,
                  authorSize: authorSize,
                  coverCacheWidth: coverCacheWidth,
                  radius: radius,
                  showBorder: showBorder,
                ),
                if (marks[album.id] case final mark?)
                  Positioned(
                    top: 4,
                    left: 4,
                    right: 4,
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 2,
                            horizontal: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            mark,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Share a single transition across a batch, never replay it on ordinary scroll.
class ArrivingGrid extends StatefulWidget {
  const ArrivingGrid({
    super.key,
    required this.gridDelegate,
    required this.itemBuilder,
    required this.itemCount,
  });
  final SliverGridDelegate gridDelegate;
  final IndexedWidgetBuilder itemBuilder;
  final int itemCount;
  @override
  State<ArrivingGrid> createState() => _ArrivingGridState();
}

class _ArrivingGridState extends State<ArrivingGrid>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: LoadingMotion.fade,
  );
  late final _fade = _clock.drive(CurveTween(curve: LoadingMotion.curve));
  int _start = 0;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = LoadingMotion.reduced(context);
    if (_reduced) {
      _clock.value = 1;
    } else if (_clock.isDismissed && !_clock.isAnimating) {
      _clock.forward();
    }
  }

  @override
  void didUpdateWidget(ArrivingGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.itemCount > oldWidget.itemCount && !_reduced) {
      _start = oldWidget.itemCount;
      _clock.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SliverGrid.builder(
      gridDelegate: widget.gridDelegate,
      itemCount: widget.itemCount,
      itemBuilder: (context, index) {
        final fade = _reduced || index < _start || _clock.isCompleted
            ? kAlwaysCompleteAnimation
            : _fade;
        return AnimatedBuilder(
          animation: fade,
          child: widget.itemBuilder(context, index),
          builder: (context, child) => Stack(
            fit: StackFit.expand,
            children: [
              if (!fade.isCompleted)
                Opacity(
                  opacity: 1 - fade.value,
                  child: GridSkeletonCell(index: index),
                ),
              Transform.translate(
                key: const ValueKey('card'),
                offset: Offset(0, 5 * (1 - fade.value)),
                child: Opacity(opacity: fade.value, child: child),
              ),
            ],
          ),
        );
      },
    );
  }
}

class AlbumRail extends ConsumerWidget {
  const AlbumRail({
    super.key,
    required this.albums,
    required this.onTap,
    this.width = 124,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final List<AlbumSummary> albums;
  final ValueChanged<AlbumSummary> onTap;
  final double width;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(albumFilterProvider);
    final visible = filter.visibleAlbums(albums);
    if (visible.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: width * 4 / 3 + 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: padding,
        itemCount: visible.length,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final album = visible[index];
          if (filter.check(album) == AlbumVisibility.pending) {
            filter.request(album);
            return SizedBox(
              width: width,
              child: GridSkeletonCell(index: index),
            );
          }
          return SizedBox(
            width: width,
            child: AlbumCard(album: album, onTap: () => onTap(album)),
          );
        },
      ),
    );
  }
}
