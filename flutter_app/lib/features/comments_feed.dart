import 'package:flutter/foundation.dart';

import '../core/models/comment.dart';
import '../core/net/api_client.dart';
import '../core/repository/idlix_repository.dart';
import '../core/store/auth_session_store.dart';

enum CommentSort { best, top, latest }

/// What the website said about a refusal, or [fallback].
String commentProblem(Object e, String fallback) =>
    e is HttpStatusException && e.status < 500 && e.context.isNotEmpty ? e.context : fallback;

/// A film, a series or a single episode.
typedef CommentTarget = ({String type, String id, String label});

class CommentsFeed extends ChangeNotifier {
  CommentsFeed(this._repo);

  /// Goes on from [other] without changing it.
  CommentsFeed.like(CommentsFeed other)
    : _repo = other._repo, target = other.target, sort = other.sort,
      reviewsOnly = other.reviewsOnly, comments = other.comments, summary = other.summary,
      _next = other._next, _limit = other._limit;

  static const _pageSize = 20, _largestPage = 50;
  static const maxLength = 1000;

  final IdlixRepository _repo;
  CommentTarget? target;
  CommentSort sort = CommentSort.best;
  bool reviewsOnly = false;

  List<Comment> comments = const [];
  CommentPage summary = const CommentPage();
  bool loading = false;
  bool loadingMore = false;
  bool failed = false;
  final loadingReplies = <String>{};

  /// Written but not posted yet.
  String draft = '';
  final _voting = <String>{};
  String? _next;
  int _limit = _pageSize;
  int _generation = 0;
  bool _disposed = false;

  bool get hasMore => _next != null;

  void show({CommentTarget? target, CommentSort? sort, bool? reviewsOnly}) {
    final wanted = (
      target ?? this.target, sort ?? this.sort, reviewsOnly ?? this.reviewsOnly);
    if (wanted == (this.target, this.sort, this.reviewsOnly)) return;
    if (wanted.$1 != this.target) summary = const CommentPage();
    this.target = wanted.$1;
    this.sort = wanted.$2;
    this.reviewsOnly = wanted.$3;
    refresh();
  }

  /// Keeps to one of [targets], such as the episode that plays now.
  void follow(List<CommentTarget> targets) {
    if (targets.isEmpty || targets.contains(target)) return;
    show(target: target == null ? targets.first : targets.last);
  }

  /// The old comments stay until the new ones are here.
  Future<void> refresh() {
    _next = null;
    _limit = _pageSize;
    loadingReplies.clear();
    return _load(restart: true);
  }

  Future<void> loadMore() async {
    if (loading || loadingMore || !(hasMore || failed)) return;
    await _load(restart: false);
  }

  Future<void> _load({required bool restart}) async {
    final on = target;
    if (on == null) return;
    final generation = ++_generation;
    loading = restart;
    loadingMore = !restart;
    failed = false;
    _notify();
    try {
      final known = {if (!restart) for (final c in comments) c.id};
      List<Comment> added;
      do {
        final page = await _request(on);
        if (generation != _generation) return;
        added = [for (final c in page.comments) if (known.add(c.id)) c];
        // Replies may have been added to the old ones meanwhile.
        comments = [if (!restart) ...comments, ...added];
        summary = page;
        _next = page.next;
      } while (added.isEmpty && hasMore);
    } catch (e) {
      if (generation != _generation) return;
      debugPrint('Comments not loaded: ${e.runtimeType}');
      if (restart) comments = const [];
      failed = true;
    }
    loading = loadingMore = false;
    _notify();
  }

  Future<CommentPage> _request(CommentTarget on) async {
    Future<CommentPage> ask() => _repo.comments(
      type: on.type, id: on.id, sort: sort.name, reviewsOnly: reviewsOnly,
      limit: _limit, after: _next);
    try {
      return await ask();
    } on HttpStatusException catch (e) {
      // The server forgets the place in the list after some minutes.
      if (e.status != 400 || _next == null) rethrow;
      _next = null;
      _limit = _largestPage;
      return ask();
    }
  }

  Future<void> loadReplies(Comment comment) async {
    if (!loadingReplies.add(comment.id)) return;
    _notify();
    List<Comment>? found;
    try {
      found = await _repo.replies(comment.id, except: [for (final r in comment.replies) r.id]);
    } catch (e) {
      debugPrint('Replies not loaded: ${e.runtimeType}');
    }
    if (!loadingReplies.remove(comment.id)) return;
    comments = [
      for (final c in comments)
        c.id == comment.id && found != null ? _withMore(c, found) : c,
    ];
    _notify();
  }

  bool isMine(Comment comment) =>
      comment.userId.isNotEmpty && comment.userId == AuthSessionStore.instance.value?.id;

  /// Shows at once, and is taken back when the website refuses it.
  Future<void> toggleLike(Comment comment) async {
    if (!_voting.add(comment.id)) return;
    void set(bool liked) => _change(comment.id, (c) => c.liked == liked
        ? c
        : c.copyWith(liked: liked, likes: c.likes + (liked ? 1 : -1)));
    set(!comment.liked);
    try {
      await _repo.likeComment(comment.id, liked: !comment.liked);
    } catch (_) {
      set(comment.liked);
      rethrow;
    } finally {
      _voting.remove(comment.id);
    }
  }

  /// Posts a comment, or an answer to the comment or reply [to].
  Future<void> post(String text, {int? rating, Comment? to}) async {
    final on = target!;
    final thread = to == null ? null : _threadOf(to.id);
    final posted = await _repo.postComment(
      type: on.type, id: on.id, text: text, rating: rating,
      replyTo: to, nested: to != null && to.id != thread?.id);
    if (on != target) return;
    if (posted.id.isEmpty) return refresh();
    if (thread != null) {
      return _change(thread.id, (c) => c.copyWith(
        replies: [...c.replies, posted], replyCount: c.replyCount + 1));
    }
    if (!reviewsOnly || rating != null) comments = [posted, ...comments];
    summary = summary.plus(1);
    _notify();
  }

  Future<void> edit(Comment comment, String text) async {
    await _repo.editComment(comment.id, text);
    _change(comment.id, (c) => c.copyWith(text: text, edited: true));
  }

  /// A comment with replies leaves its place behind, as on the website.
  Future<void> delete(Comment comment) async {
    await _repo.deleteComment(comment.id);
    final thread = _threadOf(comment.id);
    if (thread == null) return;
    if (thread.id != comment.id) {
      _change(thread.id, (c) => c.copyWith(
        replies: [for (final r in c.replies) if (r.id != comment.id) r],
        replyCount: c.replyCount - 1));
    } else if (thread.replyCount > 0) {
      _change(thread.id, (c) => c.copyWith(removed: true));
    } else {
      comments = [for (final c in comments) if (c.id != comment.id) c];
    }
    summary = summary.plus(-1);
    _notify();
  }

  Comment? _threadOf(String id) => comments
      .where((c) => c.id == id || c.replies.any((r) => r.id == id)).firstOrNull;

  void _change(String id, Comment Function(Comment) change) {
    comments = [
      for (final c in comments)
        c.id == id
            ? change(c)
            : c.copyWith(replies: [for (final r in c.replies) r.id == id ? change(r) : r]),
    ];
    _notify();
  }

  static Comment _withMore(Comment comment, List<Comment> found) {
    final known = {for (final r in comment.replies) r.id};
    final added = [for (final r in found) if (known.add(r.id)) r];
    final all = [...comment.replies, ...added];
    // Replies can disappear meanwhile; the button must not ask for them forever.
    return comment.copyWith(
      replies: all, replyCount: added.isEmpty ? all.length : comment.replyCount);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
