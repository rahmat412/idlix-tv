import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/repository/my_list.dart';
import 'package:idlix/core/repository/my_list_api.dart';
import 'package:idlix/core/store/auth_session_store.dart';

import '../fake_my_list_api.dart';
import '../local_server.dart';
import '../support.dart';

const _film = MediaItem(id: 'f', title: 'Film', slug: 'film-2026');
const _show = MediaItem(id: 's', title: 'Show', slug: 'show', contentType: 'tv_series');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final account = AuthSessionStore.instance;
  late FakeMyListApi api;
  late MyList list;
  late DateTime clock;

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 5));
  void signIn([String id = 'u1']) =>
      account.setAuthenticated(IdlixUser(id: id, username: 'Name$id'));
  List<String> slugs() => [for (final m in list.value) m.slug];

  setUp(() async {
    await resetStores();
    account.setGuest();
    clock = DateTime(2026);
    api = FakeMyListApi();
    list = MyList(api: api, now: () => clock)..start();
  });
  tearDown(() {
    list.dispose();
    account.setGuest();
  });

  test('a guest keeps the list on the device', () async {
    expect(await list.toggle(_film), isNull);
    expect(await list.toggle(_show), isNull);
    expect(slugs(), ['show', 'film-2026']);
    final again = MyList(api: api)..start();
    addTearDown(again.dispose);
    expect(again.contains(_film) && again.contains(_show), isTrue);
    expect(again.value.first.isSeries, isTrue);
    await list.toggle(_show);
    expect(slugs(), ['film-2026']);
    expect(api.sent, isEmpty);
    expect(api.lists, 0);
  });

  test('a film and a series of the same name are different titles', () async {
    await list.toggle(const MediaItem(id: 'a', slug: 'same'));
    expect(list.contains(const MediaItem(id: 'b', slug: 'same', contentType: 'tv_series')), isFalse);
  });

  test('an account has its own list, and the guest list comes back', () async {
    await list.toggle(_film);
    api.titles = [_show];
    signIn();
    expect(list.value, isEmpty);
    await idle();
    expect(slugs(), ['show']);
    account.setGuest();
    expect(slugs(), ['film-2026']);
    api.failing = true;
    signIn();
    await idle();
    expect(slugs(), ['show']);
  });

  test('shows a change at once and sends it', () async {
    signIn();
    await idle();
    api.gate = Completer();
    final adding = list.toggle(_film);
    expect(list.contains(_film), isTrue);
    expect(await list.toggle(_film), isNull);
    api.gate!.complete();
    expect(await adding, isNull);
    expect(api.sent, ['+f']);
    await list.toggle(_film);
    expect(api.sent, ['+f', '-f']);
    expect(list.value, isEmpty);
  });

  test('a failed change is undone in place', () async {
    api.titles = [_show, _film];
    signIn();
    await idle();
    api.failing = true;
    final failure = await list.toggle(_film);
    expect((failure != null, failure?.limit), (true, null));
    expect(slugs(), ['show', 'film-2026']);
    expect(await list.toggle(const MediaItem(id: 'n', slug: 'new')), isNotNull);
    expect(slugs(), ['show', 'film-2026']);
  });

  test('a full list says how many titles fit', () async {
    api
      ..titles = [_show]
      ..limit = 1;
    signIn();
    await idle();
    expect((await list.toggle(_film))?.limit, 1);
    expect(slugs(), ['show']);
  });

  test('loads again after the server made room', () async {
    api
      ..titles = [_show]
      ..evicting = true;
    signIn();
    await idle();
    await list.toggle(_film);
    await idle();
    expect(slugs(), ['film-2026']);
  });

  test('a list from before a change is not used', () async {
    signIn();
    await idle();
    api.gate = Completer();
    final loading = list.refresh(force: true);
    final adding = list.toggle(_film);
    api.gate!.complete();
    await Future.wait([loading, adding]);
    await idle();
    expect(slugs(), ['film-2026']);
    expect(api.titles, hasLength(1));
  });

  test('a change that ends after signing out leaves the guest list alone', () async {
    signIn();
    await idle();
    api.gate = Completer();
    final adding = list.toggle(_film);
    account.setGuest();
    api.gate!.complete();
    await adding;
    expect(list.value, isEmpty);
  });

  test('loads at most every 30 seconds unless told to', () async {
    signIn();
    await idle();
    await list.refresh();
    expect(api.lists, 1);
    await list.refresh(force: true);
    clock = clock.add(const Duration(seconds: 31));
    await list.refresh();
    expect(api.lists, 3);
  });

  test('Favourites and My List are kept apart', () async {
    final favourites = Favourites(api: FakeMyListApi())..start();
    addTearDown(favourites.dispose);
    await favourites.toggle(_film);
    await list.toggle(_show);
    final again = Favourites(api: FakeMyListApi())..start();
    addTearDown(again.dispose);
    expect([for (final m in again.value) m.slug], ['film-2026']);
    expect(slugs(), ['show']);
  });

  test('speaks to the server as the website does', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <String>[];
    final answers = <(int, Object)>[
      (200, {
        'data': [
          {'type': 'movie', 'title': 'Film', 'slug': 'film-2012', 'year': '2012',
            'posterPath': '/p.jpg', 'quality': 'HD'},
        ],
        'page': 1, 'total': 25, 'totalPages': 2,
      }),
      (200, {
        'data': [{'type': 'tv_series', 'title': 'Show', 'slug': 'show', 'year': '2024'}],
        'page': 2, 'total': 25, 'totalPages': 2,
      }),
      (200, {'inWatchlist': true, 'watchlistCount': 3, 'revision': 1, 'evicted': null}),
      (200, {'inWatchlist': false, 'watchlistCount': 2, 'revision': 2}),
      (404, {'error': 'Not Found'}),
      (403, {'error': 'Full', 'code': 'LIST_FULL', 'limit': 50}),
    ];
    server.listen((r) async {
      requests.add('${r.method} ${r.uri} ${await utf8.decodeStream(r)}'.trim());
      final (status, body) = answers.removeAt(0);
      r.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await r.response.close();
    });
    final before = HttpOverrides.current;
    HttpOverrides.global = ToLocalServer(server.port);
    addTearDown(() {
      HttpOverrides.global = before;
      return server.close(force: true);
    });

    const real = MyListApi();
    final items = await real.list('Some One');
    expect([for (final m in items) (m.slug, m.isSeries, m.year)],
      [('film-2012', false, '2012'), ('show', true, '2024')]);
    expect(items.first.posterUrl, endsWith('/p.jpg'));
    expect(await real.save(_film, saved: true), isFalse);
    expect(await real.save(_show, saved: false), isFalse);
    expect(await real.save(_show, saved: false), isFalse);
    await expectLater(real.save(_film, saved: true),
      throwsA(isA<ListFullException>().having((e) => e.limit, 'limit', 50)));
    expect(requests, [
      'GET /api/users/some%20one/watchlist?page=1&limit=24',
      'GET /api/users/some%20one/watchlist?page=2&limit=24',
      'POST /api/watchlist {"contentType":"movie","movieId":"f"}',
      'DELETE /api/watchlist {"contentType":"tv_series","tvSeriesId":"s"}',
      'DELETE /api/watchlist {"contentType":"tv_series","tvSeriesId":"s"}',
      'POST /api/watchlist {"contentType":"movie","movieId":"f"}',
    ]);

    requests.clear();
    answers.addAll([
      (200, {'data': <Object>[], 'page': 1, 'total': 0, 'totalPages': 0}),
      (200, {'isFavourite': true, 'favouriteCount': 3, 'revision': 1, 'evicted': {'contentId': 'x'}}),
      (200, {'isFavourite': false, 'favouriteCount': 2, 'revision': 2}),
      (403, {'error': 'Full', 'code': 'LIST_FULL', 'list': 'favourites', 'limit': 50}),
    ]);
    const favourites = MyListApi.favourites();
    expect(await favourites.list('Some One'), isEmpty);
    expect(await favourites.save(_film, saved: true), isTrue);
    expect(await favourites.save(_show, saved: false), isFalse);
    await expectLater(favourites.save(_show, saved: true), throwsA(isA<ListFullException>()));
    expect(requests, [
      'GET /api/users/some%20one/favourites?page=1&limit=24',
      'POST /api/watchlist/favourite {"movieId":"f"}',
      'DELETE /api/watchlist/favourite {"tvSeriesId":"s"}',
      'POST /api/watchlist/favourite {"tvSeriesId":"s"}',
    ]);
  });
}
