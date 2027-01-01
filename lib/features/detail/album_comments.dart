import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/jm_exception.dart';
import '../../core/models/album_comment.dart';
import '../../data/repositories/account_repository.dart';
import '../../providers/repositories.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/widgets/app_surface.dart';
import '../settings/account_controller.dart';
import '../../ui/theme/app_palette.dart';
import '../../ui/widgets/empty_state.dart';

final albumCommentsProvider = FutureProvider.autoDispose
    .family<AlbumCommentPage, ({String albumId, int page})>(
      (ref, key) => ref
          .watch(albumRepositoryProvider)
          .comments(key.albumId, page: key.page),
      retry: (_, _) => null,
    );

class AlbumComments extends ConsumerStatefulWidget {
  const AlbumComments({super.key, required this.albumId});

  final String albumId;

  @override
  ConsumerState<AlbumComments> createState() => _AlbumCommentsState();
}

class _AlbumCommentsState extends ConsumerState<AlbumComments> {
  int _page = 1;
  int _pageSize = 0;
  bool _sending = false;
  final _drafts = <String, String>{};

  Future<void> _compose([AlbumComment? parent]) async {
    if (_sending || ModalRoute.of(context)?.isCurrent != true) return;
    final user = ref.read(accountProvider).value;
    if (user == null) {
      showAppToast(context, '请先在“我的”登录');
      return;
    }
    final key = '${user.id}:${parent?.id ?? ''}';
    var draft = _drafts[key] ?? '';
    final text = await showAppSheet<String>(
      context,
      child: _CommentComposer(
        parent: parent,
        initialText: draft,
        onChanged: (value) => draft = value,
      ),
    );
    if (!mounted) return;
    _drafts[key] = draft;
    if (text == null || ref.read(accountProvider).value?.id != user.id) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(accountRepositoryProvider)
          .comment(widget.albumId, text, parent: parent?.id);
      if (!mounted) return;
      _drafts.remove(key);
      if (parent == null) _page = 1;
      ref.invalidate(
        albumCommentsProvider((albumId: widget.albumId, page: _page)),
      );
      showAppToast(context, '已发送');
    } catch (e) {
      if (mounted) showAppToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final key = (albumId: widget.albumId, page: _page);
    final provider = albumCommentsProvider(key);
    final result = ref.watch(provider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: _sending ? null : () => _compose(),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('发表评论'),
              ),
              const Spacer(),
              IconButton(
                tooltip: '刷新评论',
                onPressed: result.isLoading
                    ? null
                    : () {
                        if (_page != 1) setState(() => _page = 1);
                        ref.invalidate(
                          albumCommentsProvider((
                            albumId: widget.albumId,
                            page: 1,
                          )),
                        );
                      },
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          result.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (error, _) => ErrorView(
              compact: true,
              message: friendlyError(error),
              onRetry: () => ref.invalidate(provider),
            ),
            data: (page) {
              final comments = page.comments;
              final size = _page == 1 ? comments.length : _pageSize;
              final total = page.total;
              final hasMore =
                  comments.isNotEmpty &&
                  (total != null && total > 0
                      ? _page * size < total
                      : comments.length >= size);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (comments.isEmpty)
                    EmptyState(
                      icon: Icons.forum_outlined,
                      title: _page == 1 ? '暂无评论' : '没有更多评论',
                    ),
                  if (comments.isNotEmpty)
                    AppSurface(
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (index, comment) in comments.indexed) ...[
                            if (index > 0) Divider(color: palette.border),
                            _CommentRow(
                              comment: comment,
                              onReply: _sending
                                  ? null
                                  : () => _compose(comment),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (_page > 1 || hasMore)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: '上一页',
                          onPressed: _page > 1
                              ? () => setState(() => _page--)
                              : null,
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Text('第 $_page 页'),
                        IconButton(
                          tooltip: '下一页',
                          onPressed: hasMore
                              ? () => setState(() {
                                  _pageSize = size;
                                  _page++;
                                })
                              : null,
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CommentRow extends StatelessWidget {
  const _CommentRow({
    required this.comment,
    this.showReplies = true,
    this.onReply,
  });
  final VoidCallback? onReply;

  final AlbumComment comment;
  final bool showReplies;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: showReplies ? 12 : 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      comment.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (comment.date.isNotEmpty)
                      Text(
                        comment.date,
                        style: text.labelSmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (showReplies && comment.id.isNotEmpty)
                Semantics(
                  label: '回复 ${comment.author}',
                  button: true,
                  enabled: onReply != null,
                  onTap: onReply,
                  excludeSemantics: true,
                  child: TextButton.icon(
                    key: ValueKey('reply-${comment.id}'),
                    style: TextButton.styleFrom(
                      foregroundColor: palette.accentText,
                      minimumSize: const Size(80, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: onReply,
                    icon: const Icon(Icons.reply_rounded, size: 24),
                    label: const Text('回复'),
                  ),
                ),
            ],
          ),
          if (comment.body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              comment.body,
              style: text.bodyMedium?.copyWith(
                color: palette.textPrimary,
                height: 1.5,
              ),
            ),
          ],
          if (showReplies && comment.replies.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: palette.canvas,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  for (final reply in comment.replies)
                    _CommentRow(comment: reply, showReplies: false),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CommentComposer extends StatefulWidget {
  const _CommentComposer({
    required this.parent,
    required this.initialText,
    required this.onChanged,
  });
  final AlbumComment? parent;
  final String initialText;
  final ValueChanged<String> onChanged;

  @override
  State<_CommentComposer> createState() => _CommentComposerState();
}

class _CommentComposerState extends State<_CommentComposer> {
  late String _text = widget.initialText;

  @override
  Widget build(BuildContext context) {
    final parent = widget.parent;
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                parent == null ? '发表评论' : '回复 ${parent.author}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium,
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(68, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: _text.trim().isEmpty
                  ? null
                  : () {
                      if (ModalRoute.of(context)?.isCurrent == true) {
                        Navigator.pop(context, _text.trim());
                      }
                    },
              child: const Text('发送'),
            ),
          ],
        ),
        Flexible(
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (parent != null && parent.body.trim().isNotEmpty)
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.only(left: 10),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: palette.accent, width: 3),
                      ),
                    ),
                    child: Text(
                      parent.body.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                TextFormField(
                  initialValue: widget.initialText,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 5,
                  onChanged: (value) {
                    widget.onChanged(value);
                    setState(() => _text = value);
                  },
                  decoration: InputDecoration(
                    hintText: parent == null ? '输入评论' : '输入回复',
                    filled: true,
                    fillColor: palette.canvas,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
