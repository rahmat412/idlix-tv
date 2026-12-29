import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/watch_history_item.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/detail_controller.dart';

import 'support.dart';

Future<DetailController> _open({String? contentId}) async {
  final c = DetailController(
    DetailArgs(contentType: 'series', slug: 'show', contentId: contentId),
    repository: SeriesRepository());
  addTearDown(c.dispose);
  await c.load();
  return c;
}

void main() {
  setUp(resetStores);
  final s = S.current;
  final store = WatchHistoryStore.instance;

  test('a new series starts at the first episode', () async {
    final c = await _open();
    expect((c.playLabel, c.season), ('${s.play} S1E1', 1));
  });

  test('a series goes on after the last finished episode, also in the next season', () async {
    watch(1, 1, 100);
    expect((await _open()).playLabel, '${s.play} S1E2');
    watch(1, 2, 100);
    watch(1, 3, 100);
    final c = await _open();
    expect((c.playLabel, c.season, c.episodes.first.id), ('${s.play} S2E1', 2, 's2e1'));
  });

  test('a link to an episode opens that one, wherever the series was left', () async {
    watch(1, 2, 40);
    final c = DetailController(
      const DetailArgs(contentType: 'series', slug: 'show', season: 2, episode: 1),
      repository: SeriesRepository());
    addTearDown(c.dispose);
    await c.load();
    expect((c.playLabel, c.season), ('${s.play} S2E1', 2));
  });

  test('an episode that was asked for is offered even when it is finished', () async {
    watch(1, 2, 100);
    expect((await _open(contentId: 's1e2')).playLabel, '${s.play} S1E2');
  });

  test('looking at another season does not change what plays next', () async {
    watch(1, 2, 50);
    final c = await _open();
    await c.selectSeason(2);
    expect(c.playLabel, '${s.resume} S1E2 • ${s.remainingMinutes(20)}');
  });

  test('similar titles are loaded', () async {
    final c = await _open();
    await pumpEventQueue();
    expect(c.related, hasLength(12));
  });

  test('finished episodes stay marked when the account no longer lists them', () {
    store.useAccount('a');
    watch(1, 1, 100);
    store.markSynced('s1e1', 2400);
    store.merge(const []);
    expect((store.find('s1e1'), store.progressOf('s1e1')), (null, 1));
    store.useAccount('b');
    expect(store.progressOf('s1e1'), 0);
    store.useAccount('a');
    expect(store.progressOf('s1e1'), 1);
    watch(1, 1, 10);
    expect(store.progressOf('s1e1'), 0.1, reason: 'watching it again');
    store.clear();
    expect(store.progressOf('s1e1'), 0);
  });

  test('details are read from the website', () {
    final film = MovieDetail.fromJson(const {
      'id': 'm', 'director': 'Joe', 'directorTmdbId': 5, 'trailerUrl': 'https://youtu.be/x'}).withSlug('m');
    expect((film.director?.name, film.director?.id, film.trailerUrl),
      ('Joe', 5, 'https://youtu.be/x'));
    expect(MovieDetail.fromJson(const {'id': 'm'}).director, isNull);
    expect(CastMember.fromJson(const {'id': 'c', 'tmdbPersonId': 3}).person.id, 3);
    final series = SeriesDetail.fromJson(const {
      'id': 's', 'trailerUrl': 'intent://x', 'createdBy': [{'id': 7, 'name': 'Ana'}, {'name': ''}]})
        .withSlug('s');
    expect([for (final p in series.creators) (p.name, p.id)], [('Ana', 7)]);
    expect(series.trailerUrl, isNull);
    expect(const WatchHistoryItem(
      contentId: 'a', title: 'A', positionMs: 5000, durationMs: 20000).minutesLeft, 1);
  });

  test("a person's titles start with the tapped role, newest first", () {
    const json = {
      'castMovies': [{'id': 'old', 'releaseDate': '2001-01-01'}],
      'castSeries': [{'id': 'show', 'firstAirDate': '2020-01-01'}],
      'directedMovies': [{'id': 'own', 'releaseDate': '1999-01-01'}],
    };
    List<String> ids({required bool madeFirst}) =>
        [for (final i in MediaPage.fromPerson(json, madeFirst: madeFirst).items) i.id];
    expect(ids(madeFirst: false), ['show', 'old', 'own']);
    expect(ids(madeFirst: true), ['own', 'show', 'old']);
    expect(MediaPage.fromPerson(json, madeFirst: false).items.first.isSeries, isTrue);
  });

  test('a film shows its length, origin and quality, and no made-up quality', () async {
    Future<DetailController> film(Map<String, Object?> json) async {
      final c = DetailController(
        const DetailArgs(contentType: 'movie', slug: 'film'), repository: _Film(json));
      addTearDown(c.dispose);
      await c.load();
      return c;
    }
    final c = await film({
      'id': 'f', 'title': 'Film', 'releaseDate': '2026-11-18', 'runtime': 159, 'country': 'US',
      'originalLanguage': 'en', 'quality': 'web-dl', 'voteAverage': '7.6', 'logoPath': '/l.png',
    });
    expect(c.facts, ['2026', s.minutes(159), s.country('US'), 'EN']);
    expect((c.rating, c.quality, c.status), ('7.6', 'WEB-DL', null));
    expect(c.logoUrl, endsWith('/l.png'));
    expect(c.commentTargets.single.type, 'movie');
    final bare = await film({'id': 'g', 'title': 'Bare', 'voteAverage': '0'});
    expect((bare.facts.length, bare.rating, bare.quality, bare.logoUrl), (0, null, null, ''));
  });
}

class _Film extends FilmRepository {
  _Film(this.json);
  final Map<String, Object?> json;

  @override
  Future<MovieDetail?> movieDetail(String slug) async => MovieDetail.fromJson(json);
}
