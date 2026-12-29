import '../util/json.dart';
import '../util/text.dart';
import 'catalog.dart';

class Comment {
  const Comment({
    this.id = '', this.text = '', this.userId = '', this.author = '', this.avatarUrl,
    this.role, this.createdAt, this.rating, this.likes = 0, this.liked = false, this.replyTo,
    this.removed = false, this.edited = false, this.waiting = false, this.closed = false,
    this.replyCount = 0, this.replies = const [],
  });
  factory Comment.fromJson(Json j) => Comment(
    id: asString(j['id']),
    text: asString(j['content']).trim(),
    userId: asString(j['userId']),
    author: asStringOrNull(j['displayName']).orNull ?? asString(j['username']),
    avatarUrl: avatarUrlOf(j['avatar']),
    role: asStringOrNull(j['role']),
    createdAt: DateTime.tryParse(asString(j['createdAt'])),
    rating: asIntOrNull(j['rating']),
    likes: asInt(j['upCount']),
    liked: asInt(j['userVote']) > 0,
    replyTo: asInt(j['depth']) > 1 ? asStringOrNull(j['replyToName']).orNull : null,
    removed: asBool(j['isDeleted']),
    edited: asBool(j['isEdited']),
    waiting: asBool(j['isHeld']),
    closed: asBool(j['repliesDisabled']),
    replyCount: asInt(j['descendantReplyCount']),
    replies: asList(j['replies'], Comment.fromJson),
  );

  final String id, text, userId, author;
  final String? avatarUrl, role;
  final DateTime? createdAt;

  /// Out of 10, only on reviews.
  final int? rating;
  final int likes;

  /// By the signed-in account.
  final bool liked;

  /// Set when it answers another reply rather than the comment itself.
  final String? replyTo;
  final bool removed, edited;

  /// Only its author sees it until a moderator allows it.
  final bool waiting;

  /// Takes no replies.
  final bool closed;

  /// All replies there are; [replies] may hold only the first few.
  final int replyCount;
  final List<Comment> replies;

  int get hiddenReplies => replyCount > replies.length ? replyCount - replies.length : 0;

  Comment copyWith({
    String? text, int? likes, bool? liked, bool? removed, bool? edited,
    int? replyCount, List<Comment>? replies,
  }) => Comment(
    id: id, text: text ?? this.text, userId: userId, author: author, avatarUrl: avatarUrl,
    role: role, createdAt: createdAt, rating: rating, likes: likes ?? this.likes,
    liked: liked ?? this.liked, replyTo: replyTo, removed: removed ?? this.removed,
    edited: edited ?? this.edited, waiting: waiting, closed: closed,
    replyCount: replyCount ?? this.replyCount, replies: replies ?? this.replies);
}

class CommentPage {
  const CommentPage({
    this.comments = const [], this.total = 0, this.averageRating = 0,
    this.ratingCount = 0, this.next,
  });
  factory CommentPage.fromJson(Json j) => CommentPage(
    comments: [
      ...asList(j['viewerPending'], (c) => Comment.fromJson({...c, 'isHeld': true})),
      ...asList(j['data'], Comment.fromJson),
    ],
    total: asInt(j['totalAll']),
    averageRating: double.tryParse(asString(j['avgRating'])) ?? 0,
    ratingCount: asInt(j['ratingCount']),
    next: asBool(j['hasMore']) ? asStringOrNull(j['nextCursor']).orNull : null,
  );

  CommentPage plus(int count) => CommentPage(
    comments: comments, total: total + count, averageRating: averageRating,
    ratingCount: ratingCount, next: next);

  final List<Comment> comments;

  /// Includes replies.
  final int total;
  final int ratingCount;
  final double averageRating;

  /// Asks for the page after this one; null on the last page.
  final String? next;
}
