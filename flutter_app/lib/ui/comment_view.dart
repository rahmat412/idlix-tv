import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/comment.dart';
import '../features/comments_feed.dart';
import '../l10n/strings.dart';
import 'app_colors.dart';
import 'more_text.dart';
import 'title_standing.dart';

String sortLabel(CommentSort sort) => switch (sort) {
  CommentSort.best => S.current.sortBest,
  CommentSort.top => S.current.sortTop,
  CommentSort.latest => S.current.sortLatest,
};

/// What fills the place of the list, or null when there are comments.
String? commentsMessage(CommentsFeed feed) => feed.comments.isNotEmpty || feed.loading
    ? null
    : feed.failed
    ? S.current.commentsNotLoaded
    : feed.reviewsOnly
    ? S.current.noReviews
    : S.current.noComments;

/// "Comments • 240 • ★ 9.1/10"
String commentsTitle(CommentsFeed feed) => [
  S.current.comments,
  if (feed.summary.total > 0) compactCount(feed.summary.total),
  if (feed.summary.ratingCount > 0) '★ ${feed.summary.averageRating.toStringAsFixed(1)}/10',
].join(' • ');

class CommentsHeading extends StatelessWidget {
  const CommentsHeading(this.feed, {super.key, this.size = 16});
  final CommentsFeed feed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final summary = feed.summary;
    const muted = TextStyle(fontSize: 12, color: AppColors.textMuted);
    return Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text(S.current.comments, style: TextStyle(fontSize: size, fontWeight: FontWeight.bold)),
      if (summary.total > 0) Text(compactCount(summary.total), style: muted),
      if (summary.ratingCount > 0) ...[
        const Icon(Icons.star, size: 14, color: AppColors.gold),
        Text('${summary.averageRating.toStringAsFixed(1)}/10',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        Text('(${compactCount(summary.ratingCount)})', style: muted),
      ],
    ]);
  }
}

class CommentView extends StatelessWidget {
  const CommentView(this.comment, {
    super.key, this.isReply = false, this.lines, this.collapsible = true,
  });
  final Comment comment;
  final bool isReply;

  /// Cuts the text off without a way to open it, for cards.
  final int? lines;
  final bool collapsible;

  @override
  Widget build(BuildContext context) {
    final s = S.current, c = comment;
    const muted = TextStyle(fontSize: 11, color: AppColors.textDim);
    const body = TextStyle(fontSize: 13, height: 1.35, color: AppColors.text);
    final text = c.replyTo == null ? c.text : '@${c.replyTo} ${c.text}';
    return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
      _Avatar(c, isReply ? 24 : 30),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 1, children: [
          Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(c.author, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            if (c.role == 'moderator' || c.role == 'admin')
              Text(c.role == 'admin' ? s.admin : s.moderator,
                style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.red)),
            if (c.rating case final rating?)
              Text('★ $rating/10', style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.gold)),
            if (c.createdAt case final time?) Text(s.ago(time), style: muted),
            if (c.likes > 0)
              Semantics(
                label: s.likes(c.likes),
                excludeSemantics: true,
                child: Row(mainAxisSize: MainAxisSize.min, spacing: 3, children: [
                  const Icon(Icons.favorite_border, size: 12, color: AppColors.textDim),
                  Text(compactCount(c.likes), style: muted),
                ])),
          ]),
          if (c.removed)
            Text(s.commentRemoved, style: body.copyWith(
              fontStyle: FontStyle.italic, color: AppColors.textDim))
          else if (lines != null)
            Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: body)
          else if (collapsible)
            MoreText(text, lines: 6, style: body)
          else
            Text(text, style: body),
        ])),
    ]);
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.comment, this.size);
  final Comment comment;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = ColoredBox(
      color: AppColors.redDark,
      child: Center(
        child: Text(comment.author.characters.firstOrNull?.toUpperCase() ?? '?',
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.bold))));
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: switch (comment.avatarUrl) {
            null => letter,
            final url => CachedNetworkImage(
              imageUrl: url, fit: BoxFit.cover,
              placeholder: (_, _) => letter, errorWidget: (_, _, _) => letter),
          })));
  }
}
