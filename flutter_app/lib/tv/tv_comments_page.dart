import 'package:material_ui/material_ui.dart';

import '../core/models/comment.dart';
import '../core/store/auth_session_store.dart';
import '../features/comments_feed.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/comment_view.dart';
import 'tv_widgets.dart';

/// All comments of [feed], starting at the one with [startAt].
class TvCommentsPage extends StatefulWidget {
  const TvCommentsPage(this.feed, {super.key, required this.targets, this.startAt});
  final CommentsFeed feed;
  final List<CommentTarget> targets;
  final String? startAt;

  @override
  State<TvCommentsPage> createState() => _TvCommentsPageState();
}

class _TvCommentsPageState extends State<TvCommentsPage> {
  late final _feed = CommentsFeed.like(widget.feed);

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TvLineTraversal(
      child: ListenableBuilder(
        listenable: _feed,
        builder: (_, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
            child: Row(spacing: 16, children: [
              CommentsHeading(_feed, size: 24),
              Text(S.current.pressToLike,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ])),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 8),
            child: _filters()),
          Expanded(child: _list()),
        ]))));

  Widget _filters() {
    final s = S.current;
    Widget choice(String label, bool selected, VoidCallback onPressed) => TvButton(
      label: label, compact: true, selected: selected, onPressed: onPressed);
    return Row(spacing: 8, children: [
      if (widget.targets.length > 1) ...[
        for (final t in widget.targets)
          choice(t.label, t == _feed.target, () => _feed.show(target: t)),
        const SizedBox(width: 12),
      ],
      choice(s.comments, !_feed.reviewsOnly, () => _feed.show(reviewsOnly: false)),
      choice(s.reviews, _feed.reviewsOnly, () => _feed.show(reviewsOnly: true)),
      const SizedBox(width: 12),
      for (final sort in CommentSort.values)
        choice(sortLabel(sort), sort == _feed.sort, () => _feed.show(sort: sort)),
    ]);
  }

  Widget _list() {
    final s = S.current;
    final comments = _feed.comments;
    if (comments.isEmpty && _feed.loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.red));
    }
    final message = commentsMessage(_feed);
    return Opacity(
      opacity: _feed.loading ? 0.4 : 1,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(28, 4, 28, 28),
        // Reaches the comment to start at, which has to exist to take the focus.
        scrollCacheExtent: const ScrollCacheExtent.pixels(3000),
        itemCount: comments.length + 1,
        itemBuilder: (_, i) => i < comments.length
            ? _thread(comments[i])
            : Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(spacing: 12, children: [
                  if (message != null) Text(message),
                  if (_feed.failed)
                    TvButton(
                      label: s.retry, icon: Icons.refresh, style: TvButtonStyle.primary,
                      onPressed: comments.isEmpty ? _feed.refresh : _feed.loadMore)
                  else if (_feed.hasMore)
                    TvButton(
                      label: _feed.loadingMore ? s.loading : s.moreComments,
                      onPressed: _feed.loadMore),
                ]))));
  }

  Widget _thread(Comment comment) => Column(
    key: ValueKey(comment.id),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _tile(comment),
      for (final reply in comment.replies) _tile(reply, isReply: true),
      if (comment.hiddenReplies > 0)
        Padding(
          padding: const EdgeInsets.only(left: 52, bottom: 8),
          child: TvButton(
            label: _feed.loadingReplies.contains(comment.id)
                ? S.current.loading
                : S.current.moreReplies(comment.hiddenReplies),
            compact: true, onPressed: () => _feed.loadReplies(comment))),
    ]);

  Future<void> _like(Comment comment) async {
    final s = S.current;
    if (comment.removed || comment.waiting || _feed.isMine(comment)) return;
    String? problem;
    if (AuthSessionStore.instance.isAuthenticated) {
      try {
        await _feed.toggleLike(comment);
      } catch (e) {
        problem = commentProblem(e, s.likeNotSaved);
      }
    } else {
      problem = s.signInToComment;
    }
    if (problem == null || !mounted) return;
    await showTvDialog<void>(context,
      title: s.comments, message: problem, actions: [(s.back, null)]);
  }

  Widget _tile(Comment comment, {bool isReply = false}) => Padding(
    key: ValueKey(comment.id),
    padding: EdgeInsets.only(left: isReply ? 40 : 0, bottom: 6),
    child: TvFocusable(
      autofocus: comment.id == widget.startAt,
      onPressed: () => _like(comment),
      builder: (_, focused) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: focused ? AppColors.tvCard : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: focused ? Colors.white : Colors.transparent, width: 2)),
        child: CommentView(comment, isReply: isReply, collapsible: false))));
}
