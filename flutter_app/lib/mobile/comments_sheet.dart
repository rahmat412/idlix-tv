import 'package:material_ui/material_ui.dart';

import '../core/models/comment.dart';
import '../features/comments_feed.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/comment_view.dart';
import '../ui/placeholders.dart';
import '../ui/title_standing.dart';
import 'comment_composer.dart';

/// The first comment on a title page, that opens all of them.
class CommentsCard extends StatelessWidget {
  const CommentsCard(this.feed, {super.key, required this.onOpen});
  final CommentsFeed feed;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ListenableBuilder(
          listenable: feed,
          builder: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(children: [
                Expanded(child: CommentsHeading(feed, size: 14)),
                const Icon(Icons.unfold_more, size: 18, color: AppColors.textMuted),
              ]),
              if (feed.comments.firstOrNull case final first?)
                CommentView(first, lines: 2)
              else if (commentsMessage(feed) case final message?)
                Text(message, style: const TextStyle(fontSize: 13, color: AppColors.textMuted))
              else
                const Pulse(child: Bone(width: 200, height: 12, radius: 4)),
            ])))));
}

/// Slides all comments up from the bottom, over [height] of the window.
Future<void> showComments(BuildContext context, CommentsFeed feed, {
  required List<CommentTarget> Function() targets,
  required double height,
  Color? barrier,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  barrierColor: barrier,
  clipBehavior: Clip.antiAlias,
  constraints: const BoxConstraints(maxWidth: 720),
  builder: (_) => DraggableScrollableSheet(
    expand: false,
    snap: true,
    initialChildSize: height,
    minChildSize: height / 2,
    maxChildSize: height,
    builder: (_, scroll) => _Comments(feed, targets: targets, scroll: scroll)));

class _Comments extends StatelessWidget {
  const _Comments(this.feed, {required this.targets, required this.scroll});
  final CommentsFeed feed;

  /// What can be commented on: the title and the episode that is on now.
  final List<CommentTarget> Function() targets;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (context, _) => Column(children: [
      Expanded(
        child: CustomScrollView(controller: scroll, slivers: [
          PinnedHeaderSliver(child: _header(context)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverList.builder(
              itemCount: feed.comments.length + 1,
              itemBuilder: (_, i) => i < feed.comments.length
                  ? Opacity(
                      key: ValueKey(feed.comments[i].id),
                      opacity: feed.loading ? 0.4 : 1,
                      child: _thread(context, feed.comments[i]))
                  : _end())),
        ])),
      _writeBar(context),
    ]));

  Widget _writeBar(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Material(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showComposer(context, feed),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(S.current.addComment,
                style: const TextStyle(fontSize: 13, color: AppColors.textMuted))))))));

  /// Like, reply, and what the author can do with it.
  Widget? _actions(BuildContext context, Comment comment, {required bool closed}) {
    if (comment.removed || comment.id.isEmpty) return null;
    final s = S.current, mine = feed.isMine(comment);
    final style = TextButton.styleFrom(
      foregroundColor: AppColors.textMuted,
      minimumSize: const Size(44, 36),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 12));
    return Transform.translate(
      offset: const Offset(-8, 0),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (!comment.waiting && (!mine || comment.likes > 0))
          Semantics(
            label: s.like,
            selected: comment.liked,
            child: TextButton.icon(
              style: style,
              // Nobody can like a comment of their own.
              onPressed: mine ? null : () => toggleCommentLike(context, feed, comment),
              icon: Icon(comment.liked ? Icons.favorite : Icons.favorite_border, size: 16,
                color: comment.liked ? AppColors.red : AppColors.textMuted),
              label: Text(comment.likes > 0 ? compactCount(comment.likes) : s.like))),
        if (!comment.waiting && !closed)
          TextButton(
            style: style,
            onPressed: () => showComposer(context, feed, replyTo: comment),
            child: Text(s.reply)),
        if (mine)
          PopupMenuButton<bool>(
            padding: EdgeInsets.zero,
            iconSize: 18,
            iconColor: AppColors.textMuted,
            onSelected: (edit) => edit
                ? showComposer(context, feed, edit: comment)
                : confirmDelete(context, feed, comment),
            itemBuilder: (_) => [
              PopupMenuItem(value: true, child: Text(s.edit)),
              PopupMenuItem(value: false, child: Text(s.delete)),
            ]),
      ]));
  }

  Widget _header(BuildContext context) {
    final s = S.current;
    final on = targets();
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(
              width: 36, height: 4,
              decoration: BoxDecoration(
                color: AppColors.textDim, borderRadius: BorderRadius.circular(2)))),
          Row(children: [
            Expanded(child: CommentsHeading(feed)),
            _sort(),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close)),
          ]),
          Wrap(spacing: 20, children: [
            if (on.length > 1)
              Wrap(spacing: 8, children: [
                for (final t in on)
                  _choice(t.label, t == feed.target, () => feed.show(target: t)),
              ]),
            Wrap(spacing: 8, children: [
              _choice(s.comments, !feed.reviewsOnly, () => feed.show(reviewsOnly: false)),
              _choice(s.reviews, feed.reviewsOnly, () => feed.show(reviewsOnly: true)),
            ]),
          ]),
        ])));
  }

  Widget _sort() => PopupMenuButton<CommentSort>(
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
      ])));

  Widget _choice(String label, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(label),
    labelStyle: const TextStyle(fontSize: 12, color: Colors.white),
    visualDensity: VisualDensity.compact,
    selected: selected,
    showCheckmark: false,
    selectedColor: AppColors.red,
    backgroundColor: AppColors.surfaceVariant,
    side: BorderSide.none,
    onSelected: (_) => onTap());

  Widget _thread(BuildContext context, Comment comment) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      CommentView(comment, actions: _actions(context, comment, closed: comment.closed)),
      for (final reply in comment.replies)
        Padding(
          key: ValueKey(reply.id),
          padding: const EdgeInsets.only(left: 40, top: 4),
          child: CommentView(reply, isReply: true,
            actions: _actions(context, reply, closed: comment.closed))),
      if (comment.hiddenReplies > 0)
        Padding(
          padding: const EdgeInsets.only(left: 32),
          child: TextButton(
            onPressed: feed.loadingReplies.contains(comment.id)
                ? null
                : () => feed.loadReplies(comment),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.red, visualDensity: VisualDensity.compact),
            child: Text(S.current.moreReplies(comment.hiddenReplies),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
    ]));

  /// Loads the next comments by coming into view.
  Widget _end() {
    if (feed.failed) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(spacing: 8, children: [
          Text(S.current.commentsNotLoaded, style: const TextStyle(color: AppColors.textMuted)),
          OutlinedButton(
            onPressed: feed.comments.isEmpty ? feed.refresh : feed.loadMore,
            child: Text(S.current.retry)),
        ]));
    }
    if (feed.loading ? feed.comments.isEmpty : feed.hasMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) => feed.loadMore());
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator(color: AppColors.red)));
    }
    return switch (commentsMessage(feed)) {
      null => const SizedBox.shrink(),
      final message => Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Text(message,
          textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted))),
    };
  }
}
