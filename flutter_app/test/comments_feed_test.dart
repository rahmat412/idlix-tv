import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/comment.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/net/api_client.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/features/comments_feed.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/ui/title_standing.dart';

import 'support.dart';

const _show = (type: 'tv_series', id: 'x', label: 'Whole series');
CommentTarget _episode(int n) => (type: 'episode', id: 'e$n', label: 'S1E$n');

class _Repository extends SeriesRepository {
  final asked = <String>[];
  int expire = 0, fail = 0;
  HttpStatusException? refusal;
  final sent = <String>[];

  Future<void> _take(String request) async {
    sent.add(request);
    if (refusal case final e?) throw e;
  }

  @override
  Future<void> likeComment(String id, {required bool liked}) => _take('like $id $liked');
  @override
  Future<void> editComment(String id, String text) => _take('edit $id $text');
  @override
  Future<void> deleteComment(String id) => _take('delete $id');
  @override
  Future<Comment> postComment({
    required String type, required String id, required String text,
    int? rating, Comment? replyTo, bool nested = false,
  }) async {
    await _take('post $type $id $text $rating ${replyTo?.id} $nested');
    return Comment(id: 'new${sent.length}', text: text, userId: 'me', rating: rating);
  }

  @override
  Future<CommentPage> comments({
    required String type, required String id, required String sort,
    required bool reviewsOnly, required int limit, String? after,
  }) async {
    asked.add('$id $sort${reviewsOnly ? ' reviews' : ''} $limit ${after ?? '-'}');
    if (after != null && expire-- > 0) throw const HttpStatusException(400);
    if (fail-- > 0) throw const HttpStatusException(503);
    final from = after == null ? 0 : int.parse(after);
    return CommentPage(
      comments: [for (var i = from; i < from + limit && i < 70; i++) Comment(id: '$id-$i')],
      total: 90, next: from + limit < 70 ? '${from + limit}' : null);
  }
}

void main() {
  late _Repository repo;
  late CommentsFeed feed;
  setUp(() {
    repo = _Repository();
    feed = CommentsFeed(repo);
  });
  List<String> ids() => [for (final c in feed.comments) c.id];

  test('follows the episode, but leaves the whole series alone', () async {
    feed.follow([_show, _episode(1)]);
    await pumpEventQueue();
    expect((feed.target, feed.comments.length, feed.summary.total), (_show, 20, 90));
    feed.follow([_show, _episode(2)]);
    expect(feed.target, _show);
    feed.show(target: _episode(2));
    feed.follow([_show, _episode(3)]);
    await pumpEventQueue();
    expect((feed.target, ids().first), (_episode(3), 'e3-0'));
  });

  test('an answer to an earlier choice is dropped', () async {
    feed.show(target: _show);
    feed.show(target: _episode(1));
    await pumpEventQueue();
    expect(ids().toSet(), {for (var i = 0; i < 20; i++) 'e1-$i'});
  });

  test('sorting and reviews ask again and keep the old list meanwhile', () async {
    feed.show(target: _show);
    await pumpEventQueue();
    feed.show(sort: CommentSort.latest);
    expect((feed.loading, feed.comments.length), (true, 20));
    await pumpEventQueue();
    feed.show(reviewsOnly: true);
    await pumpEventQueue();
    feed.show(reviewsOnly: true);
    expect(repo.asked, ['x best 20 -', 'x latest 20 -', 'x latest reviews 20 -']);
  });

  test('goes on where it was when the place in the list has expired', () async {
    feed.show(target: _show);
    await pumpEventQueue();
    await feed.loadMore();
    repo.expire = 1;
    await feed.loadMore();
    await feed.loadMore();
    expect(repo.asked.skip(2), ['x best 20 40', 'x best 50 -', 'x best 50 50']);
    expect(ids(), [for (var i = 0; i < 70; i++) 'x-$i']);
    expect(feed.hasMore, isFalse);
  });

  test('a failed page can be tried again without losing the others', () async {
    feed.show(target: _show);
    await pumpEventQueue();
    repo
      ..expire = 1
      ..fail = 1;
    await feed.loadMore();
    expect((feed.failed, feed.comments.length), (true, 20));
    await feed.loadMore();
    expect((feed.failed, feed.comments.length), (false, 50));
  });

  test('a first page that fails says so', () async {
    repo.fail = 1;
    feed.show(target: _show);
    await pumpEventQueue();
    expect((feed.failed, feed.comments.length), (true, 0));
    await feed.refresh();
    expect((feed.failed, feed.comments.length), (false, 20));
  });

  test('replies are added below the ones already there', () async {
    feed = CommentsFeed(SeriesRepository());
    feed.show(target: _show);
    await pumpEventQueue();
    expect(feed.comments.first.hiddenReplies, 2);
    await feed.loadReplies(feed.comments.first);
    final first = feed.comments.first;
    expect([for (final r in first.replies) r.text], ['Reply 1', 'Reply 2', 'Reply 3']);
    expect((first.hiddenReplies, feed.loadingReplies.length), (0, 0));
  });

  test('comments are read as the website sends them', () {
    final page = CommentPage.fromJson({
      'data': [
        {
          'id': 'a', 'content': ' Good \n', 'depth': 0, 'rating': 10, 'upCount': 3,
          'createdAt': '2026-12-28T12:06:56.472Z', 'username': 'ann', 'displayName': 'Ann',
          'avatar': '/uploads/avatar/a.webp', 'role': 'moderator', 'isDeleted': false,
          'descendantReplyCount': 3, 'replies': [
            {'id': 'b', 'content': 'Yes', 'depth': 1, 'replyToName': 'Ann', 'username': 'bob'},
            {'id': 'c', 'content': 'No', 'depth': 2, 'replyToName': 'Bob', 'isDeleted': true},
          ],
        },
      ],
      'totalAll': 39, 'nextCursor': 'n', 'hasMore': true, 'avgRating': 9.8, 'ratingCount': 5,
    });
    final c = page.comments.single;
    expect((page.total, page.averageRating, page.ratingCount, page.next), (39, 9.8, 5, 'n'));
    expect((c.text, c.author, c.role, c.rating, c.likes), ('Good', 'Ann', 'moderator', 10, 3));
    expect(c.avatarUrl, 'https://z4.idlixku.com/uploads/avatar/a.webp');
    expect(c.hiddenReplies, 1);
    final own = CommentPage.fromJson({
      'viewerPending': [{'id': 'p', 'userId': 'me'}],
      'data': [{'id': 'd', 'userVote': 1, 'repliesDisabled': true, 'isEdited': true}],
    }).comments;
    expect((own.first.waiting, own.first.userId), (true, 'me'));
    expect((own.last.waiting, own.last.liked, own.last.closed, own.last.edited),
      (false, true, true, true));
    expect([for (final r in c.replies) (r.author, r.replyTo, r.removed)],
      [('bob', null, false), ('', 'Bob', true)]);
  });

  group('taking part', () {
    setUp(() async {
      await resetStores();
      AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'me'));
      feed.show(target: _show);
      await pumpEventQueue();
    });
    tearDown(AuthSessionStore.instance.setGuest);
    Comment first() => feed.comments.first;

    test('a like shows at once and is taken back when refused', () async {
      final saved = feed.toggleLike(first());
      expect((first().liked, first().likes), (true, 1));
      await feed.toggleLike(first());
      await saved;
      expect(repo.sent, ['like x-0 true']);
      await feed.toggleLike(first());
      expect((first().liked, first().likes, repo.sent.last), (false, 0, 'like x-0 false'));
      repo.refusal = const HttpStatusException(429, 'Slow down');
      await expectLater(feed.toggleLike(first()), throwsA(isA<HttpStatusException>()));
      expect((first().liked, first().likes), (false, 0));
    });

    test('a comment, its replies and their end', () async {
      await feed.post('Hello', rating: 8);
      expect((first().text, first().rating, feed.summary.total), ('Hello', 8, 91));
      expect(feed.isMine(first()), isTrue);
      expect(feed.isMine(feed.comments[1]), isFalse);
      await feed.post('Reply', to: first());
      await feed.post('Reply to that', to: first().replies.single);
      expect(repo.sent, [
        'post tv_series x Hello 8 null false', 'post tv_series x Reply null new1 false',
        'post tv_series x Reply to that null new2 true',
      ]);
      expect((first().replyCount, first().replies.last.text), (2, 'Reply to that'));

      await feed.edit(first().replies.last, 'Changed');
      expect((first().replies.last.text, first().replies.last.edited), ('Changed', true));
      await feed.delete(first().replies.last);
      expect((first().replyCount, first().replies.length), (1, 1));
      await feed.delete(first());
      expect((first().id, first().removed), ('new1', true));
    });

    test('a comment without replies disappears', () async {
      await feed.post('Hello');
      await feed.delete(first());
      expect((ids().first, feed.summary.total), ('x-0', 90));
    });

    test('a refusal leaves the list alone', () async {
      repo.refusal = const HttpStatusException(403, 'You cannot comment');
      final before = ids();
      await expectLater(feed.post('Hello'), throwsA(isA<HttpStatusException>()));
      await expectLater(feed.delete(first()), throwsA(isA<HttpStatusException>()));
      expect(ids(), before);
      expect(commentProblem(repo.refusal!, 'other'), 'You cannot comment');
      expect(commentProblem(const HttpStatusException(503, 'nginx'), 'other'), 'other');
    });

    test('an answer for a title that was left is not shown', () async {
      final posted = feed.post('Hello');
      feed.show(target: _episode(1));
      await posted;
      await pumpEventQueue();
      expect(ids().first, 'e1-0');
    });
  });

  test('details read well in both languages', () {
    const en = S(false), id = S(true);
    expect((en.country('us'), id.country('US'), en.country('XX')),
      ('United States', 'Amerika Serikat', 'XX'));
    final now = DateTime.utc(2026, 12, 28, 12);
    String ago(S s, Duration d) => s.ago(now.subtract(d), now: now);
    expect(ago(en, const Duration(seconds: 20)), 'Just now');
    expect(ago(en, const Duration(minutes: 1)), '1 minute ago');
    expect(ago(id, const Duration(hours: 5)), '5 jam lalu');
    expect(ago(en, const Duration(days: 29)), '29 days ago');
    expect(ago(id, const Duration(days: 60)), '29 Okt 2026');
    expect([for (final n in [999, 1000, 1349, 12600, 999600, 2500000]) compactCount(n)],
      ['999', '1K', '1.3K', '13K', '1M', '2.5M']);
    expect(const Episode(runtime: 62, airDate: '2026-12-25', voteAverage: '4').facts,
      [S.current.minutes(62), S.current.date(DateTime(2026, 12, 25)), '★ 4.0']);
  });
}
