import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/models/album.dart';
import '../../core/utils/format.dart';
import '../theme/app_palette.dart';
import 'pressable.dart';

/// Fixed row extents let the local viewport start on a distant chapter
/// without laying out its siblings or moving any ancestor scrollable.
class ChapterList extends StatelessWidget {
  const ChapterList({
    super.key,
    required this.chapters,
    required this.albumTitle,
    required this.currentId,
    this.currentLabel,
    required this.onSelect,
    this.onDownload,
    this.scaleRows = false,
    this.showDownloadTooltip = true,
  });

  final List<AlbumChapter> chapters;
  final String albumTitle;
  final String? currentId;
  final String? currentLabel;
  final ValueChanged<AlbumChapter> onSelect;
  final ValueChanged<AlbumChapter>? onDownload;
  final bool scaleRows;
  final bool showDownloadTooltip;

  @override
  Widget build(BuildContext context) {
    if (chapters.isEmpty) return const SizedBox.shrink();
    final current = chapters.indexWhere((c) => c.id == currentId);
    final baseExtent = onDownload == null ? 54.0 : 58.0;
    final scaledText = MediaQuery.textScalerOf(context).scale(15);
    final extent = scaleRows
        ? math.max(baseExtent, scaledText * 1.35 + 16)
        : baseExtent;
    return LayoutBuilder(
      builder: (context, constraints) {
        final rows =
            (math.min(constraints.maxHeight, chapters.length * extent) / extent)
                .floor()
                .clamp(1, chapters.length);
        final height = rows * extent;
        // Start on a whole row even if the sheet has room for an even count.
        final offset =
            (current - rows ~/ 2).clamp(0, chapters.length - rows) * extent;
        return SizedBox(
          height: height,
          child: _ChapterViewport(
            key: ValueKey((currentId, current, height, chapters.length)),
            offset: offset,
            extent: extent,
            count: chapters.length,
            itemBuilder: (context, index) {
              final chapter = chapters[index];
              final selected = current == index;
              final name = chapterDisplayName(chapter.name, albumTitle);
              final label =
                  name.isEmpty || name == albumTitle || name == '${index + 1}'
                  ? '第 ${index + 1} 话'
                  : name;
              final palette = context.palette;
              final accent = palette.onAccent;
              return Padding(
                padding: const EdgeInsets.fromLTRB(2, 2, 6, 2),
                child: Semantics(
                  key: ValueKey('chapter-${chapter.id}'),
                  selected: selected,
                  container: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: selected ? palette.accent : null,
                      border: selected
                          ? Border.all(color: palette.accentText)
                          : null,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Pressable(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => onSelect(chapter),
                            child: Row(
                              children: [
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: selected
                                          ? accent
                                          : palette.textPrimary,
                                    ),
                                  ),
                                ),
                                if (selected)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.check_circle_rounded,
                                          size: 20,
                                          color: accent,
                                        ),
                                        if (currentLabel != null) ...[
                                          const SizedBox(width: 5),
                                          Text(
                                            currentLabel!,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: accent,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (onDownload != null)
                          Semantics(
                            button: true,
                            label: '下载 $label',
                            child: IconButton(
                              tooltip: showDownloadTooltip ? '下载章节' : null,
                              onPressed: () => onDownload!(chapter),
                              icon: Icon(
                                Icons.download_rounded,
                                size: 21,
                                color: selected
                                    ? accent
                                    : palette.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _ChapterViewport extends StatefulWidget {
  const _ChapterViewport({
    required super.key,
    required this.offset,
    required this.extent,
    required this.count,
    required this.itemBuilder,
  });
  final double offset, extent;
  final int count;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<_ChapterViewport> createState() => _ChapterViewportState();
}

class _ChapterViewportState extends State<_ChapterViewport> {
  late final _scroll = ScrollController(
    initialScrollOffset: widget.offset,
    keepScrollOffset: false,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _scroll,
    thumbVisibility: true,
    child: ListView.builder(
      controller: _scroll,
      primary: false,
      padding: EdgeInsets.zero,
      itemExtent: widget.extent,
      itemCount: widget.count,
      itemBuilder: widget.itemBuilder,
    ),
  );
}
