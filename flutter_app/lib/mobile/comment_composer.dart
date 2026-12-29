import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/comment.dart';
import '../features/comments_feed.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'account_page.dart';

/// Comments are written and liked with an account; offers to sign in.
Future<bool> signedInToComment(BuildContext context) =>
    signedIn(context, title: S.current.comments, message: S.current.signInToComment);

/// Writes a comment, answers [replyTo] or changes [edit].
Future<void> showComposer(BuildContext context, CommentsFeed feed, {
  Comment? replyTo, Comment? edit,
}) async {
  if (!await signedInToComment(context) || !context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 720),
    builder: (_) => _Composer(feed, replyTo: replyTo, edit: edit));
}

class _Composer extends StatefulWidget {
  const _Composer(this.feed, {this.replyTo, this.edit});
  final CommentsFeed feed;
  final Comment? replyTo, edit;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  late final _text = TextEditingController(
    text: widget.edit?.text ?? (_isNew ? widget.feed.draft : ''));
  int? _rating;
  bool _sending = false;
  String? _problem;

  bool get _isNew => widget.edit == null && widget.replyTo == null;

  @override
  void dispose() {
    if (_isNew) widget.feed.draft = _text.text;
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _problem = null;
    });
    try {
      if (widget.edit case final comment?) {
        await widget.feed.edit(comment, text);
      } else {
        await widget.feed.post(text, rating: _rating, to: widget.replyTo);
      }
      if (!mounted) return;
      _text.clear();
      Navigator.pop(context);
    } catch (e) {
      debugPrint('Comment not sent: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _sending = false;
        _problem = commentProblem(e, S.current.commentNotSent);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _send,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _send,
      },
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 12, 16,
          12 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Text(
              widget.edit != null
                  ? s.editComment
                  : widget.replyTo == null ? s.addComment : s.replyTo(widget.replyTo!.author),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            TextField(
              controller: _text,
              autofocus: true,
              minLines: 2,
              maxLines: 6,
              maxLength: CommentsFeed.maxLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: s.commentHint, isDense: true)),
            if (_isNew) _stars(s),
            if (_problem case final problem?)
              Text(problem, style: const TextStyle(fontSize: 13, color: AppColors.red)),
            Align(alignment: Alignment.centerRight, child: OverflowBar(spacing: 8, children: [
              TextButton(
                onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
              ValueListenableBuilder(
                valueListenable: _text,
                builder: (_, value, _) => FilledButton(
                  onPressed: _sending || value.text.trim().isEmpty ? null : _send,
                  child: Text(_sending
                      ? s.sending
                      : widget.edit != null ? s.save : s.postComment))),
            ])),
          ])));
  }

  Widget _stars(S s) => Row(children: [
    for (var n = 1; n <= 10; n++)
      Flexible(
        child: Semantics(
          button: true,
          selected: n == _rating,
          label: s.rate(n),
          child: InkResponse(
            radius: 18,
            onTap: () => setState(() => _rating = n == _rating ? null : n),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Icon(n <= (_rating ?? 0) ? Icons.star : Icons.star_border,
                size: 24, color: _rating == null ? AppColors.textDim : AppColors.gold))))),
    const SizedBox(width: 8),
    Text(_rating == null ? s.rateOptional : '$_rating/10',
      style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
  ]);
}

/// Asks first: a deleted comment does not come back.
Future<void> confirmDelete(BuildContext context, CommentsFeed feed, Comment comment) async {
  final s = S.current;
  final sure = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(s.deleteCommentTitle),
      content: Text(s.deleteCommentMessage),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.delete)),
      ]));
  if (sure != true || !context.mounted) return;
  try {
    await feed.delete(comment);
  } catch (e) {
    debugPrint('Comment not deleted: ${e.runtimeType}');
    if (context.mounted) _tell(context, commentProblem(e, s.commentNotDeleted));
  }
}

Future<void> toggleCommentLike(
  BuildContext context, CommentsFeed feed, Comment comment) async {
  if (!await signedInToComment(context)) return;
  try {
    await feed.toggleLike(comment);
  } catch (e) {
    debugPrint('Like not saved: ${e.runtimeType}');
    if (context.mounted) _tell(context, commentProblem(e, S.current.likeNotSaved));
  }
}

void _tell(BuildContext context, String text) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    content: Text(text),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(c),
        child: Text(MaterialLocalizations.of(c).okButtonLabel)),
    ]));
