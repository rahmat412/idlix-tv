import 'package:material_ui/material_ui.dart';

import '../core/models/comment.dart';
import '../features/comments_feed.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/comment_view.dart';

/// The comments at the end of a title page, as a sliver.
class CommentsSection extends StatelessWidget {
  const CommentsSection(this.feed, {super.key, required this.targets});
  final CommentsFeed feed;

  /// What can be commented on here: the title and the chosen episode.
  final List<CommentTarget> targets;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (_, _) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      sliver: SliverMainAxisGroup(slivers: [
        SliverToBoxAdapter(child: _heading()),
        SliverList.builder(
          itemCount: feed.comments.length,
          itemBuilder: (_, i) => Opacity(
            opacity: feed.loading ? 0.4 : 1, child: _thread(feed.comments[i]))),
        SliverToBoxAdapter(child: _end()),
      ])));

  Widget _heading() {
    final s = S.current;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
      Row(children: [
        Expanded(child: CommentsHeading(feed)),
        PopupMenuButton<CommentSort>(
          initialValue: feed.sort,
          onSelected: (sort) => feed.show(sort: sort),
          itemBuilder: (_) => [
            for (final sort in CommentSort.values)
              PopupMenuItem(value: sort, child: Text(sortLabel(sort))),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
              const Icon(Icons.sort, size: 18, color: AppColors.textMuted),
              Text(sortLabel(feed.sort),
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]))),
      ]),
      if (targets.length > 1)
        Wrap(spacing: 8, children: [
          for (final t in targets)
            _choice(t.label, t == feed.target, () => feed.show(target: t)),
        ]),
      Wrap(spacing: 8, children: [
        _choice(s.comments, !feed.reviewsOnly, () => feed.show(reviewsOnly: false)),
        _choice(s.reviews, feed.reviewsOnly, () => feed.show(reviewsOnly: true)),
      ]),
    ]);
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(label),
    labelStyle: const TextStyle(fontSize: 12, color: Colors.white),
    selected: selected,
    showCheckmark: false,
    selectedColor: AppColors.red,
    backgroundColor: AppColors.surface,
    side: const BorderSide(color: AppColors.border),
    onSelected: (_) => onTap());

  /// Lines stay readable on a wide window.
  Widget _narrow(Widget child) => Align(
    alignment: Alignment.centerLeft,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child));

  Widget _thread(Comment comment) => Padding(
    key: ValueKey(comment.id),
    padding: const EdgeInsets.only(top: 16),
    child: _narrow(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      CommentView(comment),
      for (final reply in comment.replies)
        Padding(
          key: ValueKey(reply.id),
          padding: const EdgeInsets.only(left: 44, top: 12),
          child: CommentView(reply, isReply: true)),
      if (comment.hiddenReplies > 0)
        Padding(
          padding: const EdgeInsets.only(left: 36),
          child: TextButton(
            onPressed: feed.loadingReplies.contains(comment.id)
                ? null
                : () => feed.loadReplies(comment),
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            child: Text(S.current.moreReplies(comment.hiddenReplies),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
    ])));

  Widget _end() {
    final s = S.current;
    if (feed.loading && feed.comments.isNotEmpty) return const SizedBox.shrink();
    if (feed.loading || feed.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(color: AppColors.red)));
    }
    final message = commentsMessage(feed) ?? (feed.failed ? s.commentsNotLoaded : null);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(spacing: 8, children: [
        if (message != null) Text(message, style: const TextStyle(color: AppColors.textMuted)),
        if (feed.failed)
          OutlinedButton(
            onPressed: feed.comments.isEmpty ? feed.refresh : feed.loadMore,
            child: Text(s.retry))
        else if (feed.hasMore)
          OutlinedButton(onPressed: feed.loadMore, child: Text(s.moreComments)),
      ]));
  }
}
