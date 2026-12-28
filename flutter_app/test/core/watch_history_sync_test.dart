import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/models/watch_history_item.dart';
import 'package:idlix/core/net/api_client.dart';
import 'package:idlix/core/repository/watch_history_sync.dart';
import 'package:idlix/core/repository/watch_progress_api.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:idlix/core/util/json.dart';

import '../fake_progress_api.dart';
import '../support.dart';

const _stream = ResolvedPlayback(progressToken: 'token', playbackSessionId: 'session-1');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = WatchHistoryStore.instance;
  final account = AuthSessionStore.instance;
  late FakeProgressApi api;
  late WatchHistorySync sync;
  late DateTime clock;

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 5));
  void signIn([String id = 'u1']) => account.setAuthenticated(IdlixUser(id: id));
  List<String> ids() => [for (final i in store.value) i.contentId];
  void watch(String id, int seconds, {int of = 6000}) => store
    ..recordStart(contentId: id, contentType: 'movie', title: id)
    ..updateProgress(id, seconds * 1000, of * 1000);

  setUp(() async {
    await resetStores();
    account.setGuest();
    clock = DateTime(2026);
    api = FakeProgressApi();
    sync = WatchHistorySync(
      api: api, now: () => clock, retryDelays: const [Duration.zero, Duration.zero])..start();
  });
  tearDown(() {
    sync.dispose();
    account.setGuest();
    store.useAccount(null);
  });

  test('reads films and episodes as the website lists them', () {
    final film = WatchHistoryItem.fromServer(const {
      'id': 'm', 'contentType': 'movie', 'title': 'Film', 'slug': 'film-2026',
      'posterPath': '/p.jpg', 'backdropPath': '/b.jpg', 'progress': 600, 'duration': '6000',
    });
    expect((film.title, film.slug, film.positionMs, film.durationMs, film.episodeTitle),
      ('Film', 'film-2026', 600000, 6000000, null));
    final episode = WatchHistoryItem.fromServer(const {
      'id': 'e', 'contentType': 'episode', 'name': 'Pilot', 'episodeNumber': 3,
      'stillPath': '/s.jpg', 'season': {'seasonNumber': 2},
      'series': {'title': 'Show', 'slug': 'show', 'posterPath': '/p.jpg', 'backdropPath': '/b.jpg'},
      'progress': 60, 'duration': 1200,
    });
    expect((episode.title, episode.slug, episode.episodeTitle), ('Show', 'show', 'S2E3: Pilot'));
    expect((episode.seasonNumber, episode.episodeNumber), (2, 3));
    expect((episode.posterUrl, episode.backdropUrl), ('/p.jpg', '/s.jpg'));
  });

  test('signing in shows the account, signing out the device', () async {
    watch('device', 600);
    api.titles = [serverTitle('web', 300)];
    signIn();
    await idle();
    expect(ids(), ['web']);
    signIn('u2');
    expect(ids(), isEmpty, reason: 'accounts do not see each other');
    account.setGuest();
    expect(ids(), ['device']);
    // Known again before the server has answered.
    api.failing = true;
    signIn();
    expect(ids(), ['web']);
    await idle();
    expect(ids(), ['web'], reason: 'a failed load keeps the copy');
  });

  test('a list that arrives after signing out is ignored', () async {
    final gate = api.gate = Completer<void>();
    api.titles = [serverTitle('web', 300)];
    signIn();
    await idle();
    account.setGuest();
    gate.complete();
    await idle();
    expect(ids(), isEmpty);
  });

  test('the account wins, except over progress it has not received', () async {
    api.titles = [serverTitle('a', 300), serverTitle('b', 300)];
    signIn();
    await idle();
    watch('a', 900); // Further than the account.
    watch('b', 100); // Behind it.
    watch('offline', 500);
    store.recordStart(contentId: 'opened', contentType: 'movie', title: 'opened');
    await sync.refresh(force: true);
    expect(ids(), ['offline', 'a', 'b']);
    expect(store.find('a')?.positionMs, 900000);
    expect(store.find('b')?.positionMs, 300000);

    api.titles = [serverTitle('b', 300)];
    store.markSynced('a', 900);
    await sync.refresh(force: true);
    expect(ids(), ['offline', 'b'], reason: 'a was removed on the website');
  });

  test('a title in the player stays listed', () async {
    signIn();
    await idle();
    sync.opened('now');
    store.recordStart(contentId: 'now', contentType: 'movie', title: 'now');
    await sync.refresh(force: true);
    expect(ids(), ['now']);
    sync.closed('now');
    await sync.refresh(force: true);
    expect(ids(), isEmpty);
  });

  test('loads again only after a while', () async {
    signIn();
    await idle();
    await sync.refresh();
    expect(api.lists, 1);
    clock = clock.add(const Duration(seconds: 31));
    await sync.refresh();
    expect(api.lists, 2);
  });

  group('resuming', () {
    test('a guest is not looked up', () => expect(sync.resumePosition('movie', 'a'), isNull));

    Future<int> position(String id) => sync.resumePosition('movie', id)!;

    test('follows the account', () async {
      watch('device', 700);
      signIn();
      await idle();
      expect(await position('new'), 0);
      expect(await position('device'), 700000, reason: 'from before the account had a list');
      api.positions['device'] = const ServerProgress(progressSec: 60, durationSec: 6000);
      expect(await position('device'), 60000);
      api.positions['a'] =
          const ServerProgress(progressSec: 5990, durationSec: 6000, startOver: true);
      expect(await position('a'), 0);
    });

    test('prefers progress the account has not received', () async {
      signIn();
      await idle();
      watch('a', 900);
      api.positions['a'] = const ServerProgress(progressSec: 300, durationSec: 6000);
      expect(await position('a'), 900000);
      api.positions['a'] = const ServerProgress(progressSec: 1200, durationSec: 6000);
      expect(await position('a'), 1200000);
      store.markSynced('a', 900);
      api.positions.clear();
      expect(await position('a'), 0, reason: 'removed on the website');
      api.failing = true;
      expect(await position('a'), 900000, reason: 'offline');
    });
  });

  group('removing', () {
    setUp(() async {
      watch('a', 100);
      api.titles = [serverTitle('b', 300), serverTitle('a', 300)];
      signIn();
      await idle();
    });

    test('one title also leaves the account and this device', () async {
      expect(await sync.remove(store.find('a')!), isTrue);
      expect([api.removed, ids()], [['movie/a'], ['b']]);
      account.setGuest();
      expect(ids(), isEmpty);
    });

    test('puts a title back when the server cannot be reached', () async {
      api.failing = true;
      expect(await sync.remove(store.find('a')!), isFalse);
      expect(ids(), ['b', 'a']);
      expect(await sync.clear(), isFalse);
      expect(ids(), ['b', 'a']);
    });

    test('a list from before the removal does not bring it back', () async {
      final gate = api.gate = Completer<void>();
      final refresh = sync.refresh(force: true);
      await idle();
      final remove = sync.remove(store.find('a')!);
      await remove;
      api.gate = null;
      gate.complete();
      await refresh;
      expect(ids(), ['b']);
    });

    test('everything', () async {
      expect(await sync.clear(), isTrue);
      expect([api.cleared, ids()], [1, isEmpty]);
      account.setGuest();
      expect(ids(), isEmpty);
      expect(await sync.clear(), isTrue);
      expect(api.cleared, 1, reason: 'a guest has nothing on the server');
    });
  });

  group('sending', () {
    late ProgressReporter reporter;
    var at = 0;

    void tick(int seconds, {bool playing = true, ResolvedPlayback stream = _stream}) {
      at = seconds;
      reporter.update(stream,
        positionMs: seconds * 1000, durationMs: 6000400, playing: playing);
    }

    /// Plays for [seconds] in steps of one second.
    void playFor(int seconds) {
      for (var i = 0; i < seconds; i++) {
        clock = clock.add(const Duration(seconds: 1));
        tick(at + 1);
      }
    }

    setUp(() async {
      at = 0;
      signIn();
      await idle();
      store.recordStart(contentId: 'a', contentType: 'movie', title: 'a');
      reporter = sync.reporter('movie', 'a', 0);
    });

    test('at the start, every minute, on pause and at the end', () async {
      tick(0);
      await idle();
      expect(api.sent, isEmpty);
      tick(1);
      await idle();
      playFor(59);
      await idle();
      expect(api.sent, hasLength(1));
      playFor(1);
      await idle();
      expect(api.sent, hasLength(2));
      tick(61, playing: false);
      reporter.close();
      await idle();
      expect([for (final s in api.sent) (s['progress'], s['sequence'], s['watchedSeconds'])],
        [(1, 0, 0), (61, 1, 60)], reason: 'the same position is not sent twice');
      expect(api.sent.last, {
        'contentType': 'movie', 'contentId': 'a', 'progress': 61, 'duration': 6000,
        'progressToken': 'token', 'playbackSessionId': 'session-1',
        'watchedSeconds': 60, 'sequence': 1,
      });
      expect(store.find('a')?.synced, isTrue);
    });

    test('nothing before the resume position was reached', () async {
      reporter = sync.reporter('movie', 'a', 600000);
      tick(2);
      await idle();
      expect(api.sent, isEmpty);
      reporter.close();
      await idle();
      expect(api.sent, isEmpty);
      tick(599);
      await idle();
      expect(api.sent.single['progress'], 599);
    });

    test('skipped time does not count as watched', () async {
      tick(1);
      playFor(10);
      reporter.jumped();
      tick(3000);
      playFor(5);
      reporter.close();
      await idle();
      expect((api.sent.last['progress'], api.sent.last['watchedSeconds']), (3005, 15));
    });

    test('a reopened video carries the counters on', () async {
      tick(1);
      playFor(10);
      reporter.close();
      await idle();
      reporter = sync.reporter('movie', 'a', 11000);
      playFor(5);
      reporter.close();
      await idle();
      expect(api.sent.last['watchedSeconds'], greaterThanOrEqualTo(14));
      expect(api.sent.last['sequence'], api.sent.length - 1);
    });

    test('retries, and then only the newest position', () async {
      api.answers = [503, 429];
      tick(1);
      playFor(10);
      reporter.close();
      await idle();
      expect([for (final s in api.sent) s['progress']], [1, 11, 11]);
      expect(store.find('a')?.synced, isTrue);
    });

    test('a position saved just as the last one was accepted still goes out', () async {
      for (var gap = 0; gap < 12; gap++) {
        api.sent.clear();
        final stream = ResolvedPlayback(progressToken: 't', playbackSessionId: 'gap-$gap');
        reporter = sync.reporter('movie', 'a', 0);
        tick(1, stream: stream);
        for (var i = 0; i < gap; i++) {
          await null;
        }
        tick(20, playing: false, stream: stream);
        await idle();
        expect([for (final s in api.sent) s['progress']], [1, 20], reason: 'after $gap steps');
      }
    });

    test('unsent progress stays marked and goes out later', () async {
      api.failing = true;
      tick(1);
      await idle();
      expect(store.find('a')?.synced, isFalse);
      api.failing = false;
      playFor(60);
      await idle();
      expect(api.sent.last['progress'], 61);
      expect(store.find('a')?.synced, isTrue);
    });

    test('stops when the server refuses or another device took over', () async {
      for (final answer in [403, {'reason': 'stale'}, {'meter': {'status': 'stale'}}]) {
        api
          ..sent.clear()
          ..answers = [answer];
        final stream = ResolvedPlayback(progressToken: 't', playbackSessionId: '$answer');
        reporter = sync.reporter('movie', 'a', 0);
        tick(1, stream: stream);
        await idle();
        tick(90, playing: false, stream: stream);
        await idle();
        expect(api.sent, hasLength(1), reason: '$answer');
      }
    });

    test('a newer token takes over in the middle', () async {
      tick(1);
      await idle();
      tick(50, playing: false, stream: _stream.renewedBy(
        const ResolvedPlayback(progressToken: 'new', playbackSessionId: 'session-2'), clock));
      await idle();
      expect((api.sent.last['progressToken'], api.sent.last['sequence']), ('new', 0));
    });

    test('nothing for guests or without a token', () async {
      tick(1, stream: const ResolvedPlayback());
      account.setGuest();
      reporter = sync.reporter('movie', 'a', 0);
      tick(1);
      tick(100, playing: false);
      await idle();
      expect(api.sent, isEmpty);
    });
  });

  group('requests', () {
    late HttpServer server;
    late Uri base;
    late Future<void> Function(HttpRequest) answer;

    setUp(() async {
      HttpOverrides.global = null; // The test binding blocks real requests.
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://127.0.0.1:${server.port}');
      server.listen((r) => answer(r));
    });
    tearDown(() => server.close(force: true));

    test('PATCH carries its body, DELETE has none', () async {
      final seen = <(String, Json?)>[];
      answer = (r) async {
        final body = await utf8.decodeStream(r);
        seen.add((r.method, body.isEmpty ? null : asMap(jsonDecode(body))));
        r.response.write('{}');
        await r.response.close();
      };
      await ApiClient.instance.patch(base.resolve('/p'), const {'progress': 1});
      await ApiClient.instance.delete(base.resolve('/d'));
      expect(seen[0].$1, 'PATCH');
      expect(seen[0].$2, {'progress': 1});
      expect(seen[1], ('DELETE', null));
    });

    test('a redirect never turns a change into a read', () async {
      final methods = <String>[];
      answer = (r) async {
        methods.add(r.method);
        r.response
          ..statusCode = 302
          ..headers.set('location', '/elsewhere');
        await r.response.close();
      };
      await expectLater(
        ApiClient.instance.delete(base.resolve('/d')), throwsA(isA<HttpException>()));
      await expectLater(
        ApiClient.instance.patch(base.resolve('/p'), const {}), throwsA(isA<HttpException>()));
      expect(methods, ['DELETE', 'PATCH']);
    });
  });
}
