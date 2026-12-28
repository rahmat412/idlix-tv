import '../config.dart';
import '../util/json.dart';
import '../util/text.dart';

class Comment {
  const Comment({
    this.id = '', this.text = '', this.author = '', this.avatarUrl, this.role,
    this.createdAt, this.rating, this.likes = 0, this.replyTo, this.removed = false,
    this.replyCount = 0, this.replies = const [],
  });
  factory Comment.fromJson(Json j) => Comment(
    id: asString(j['id']),
    text: asString(j['content']).trim(),
    author: asStringOrNull(j['displayName']).orNull ?? asString(j['username']),
    avatarUrl: switch (asStringOrNull(j['avatar']).orNull) {
      null => null,
      final path => AppConfig.backendUri.resolve(path).toString(),
    },
    role: asStringOrNull(j['role']),
    createdAt: DateTime.tryParse(asString(j['createdAt'])),
    rating: asIntOrNull(j['rating']),
    likes: asInt(j['upCount']),
    replyTo: asInt(j['depth']) > 1 ? asStringOrNull(j['replyToName']).orNull : null,
    removed: asBool(j['isDeleted']),
    replyCount: asInt(j['descendantReplyCount']),
    replies: asList(j['replies'], Comment.fromJson),
  );

  final String id, text, author;
  final String? avatarUrl, role;
  final DateTime? createdAt;

  /// Out of 10, only on reviews.
  final int? rating;
  final int likes;

  /// Set when it answers another reply rather than the comment itself.
  final String? replyTo;
  final bool removed;

  /// All replies there are; [replies] may hold only the first few.
  final int replyCount;
  final List<Comment> replies;

  int get hiddenReplies => replyCount > replies.length ? replyCount - replies.length : 0;

  Comment withReplies(List<Comment> replies, int count) => Comment(
    id: id, text: text, author: author, avatarUrl: avatarUrl, role: role,
    createdAt: createdAt, rating: rating, likes: likes, replyTo: replyTo,
    removed: removed, replyCount: count, replies: replies);
}

class CommentPage {
  const CommentPage({
    this.comments = const [], this.total = 0, this.averageRating = 0,
    this.ratingCount = 0, this.next,
  });
  factory CommentPage.fromJson(Json j) => CommentPage(
    comments: asList(j['data'], Comment.fromJson),
    total: asInt(j['totalAll']),
    averageRating: double.tryParse(asString(j['avgRating'])) ?? 0,
    ratingCount: asInt(j['ratingCount']),
    next: asBool(j['hasMore']) ? asStringOrNull(j['nextCursor']).orNull : null,
  );

  final List<Comment> comments;

  /// Includes replies.
  final int total;
  final int ratingCount;
  final double averageRating;

  /// Asks for the page after this one; null on the last page.
  final String? next;
}
