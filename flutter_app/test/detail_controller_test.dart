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
      'id': 'm', 'director': 'Joe', 'trailerUrl': 'https://youtu.be/x'}).withSlug('m');
    expect((film.director, film.trailerUrl), ('Joe', 'https://youtu.be/x'));
    final series = SeriesDetail.fromJson(const {
      'id': 's', 'trailerUrl': 'intent://x', 'createdBy': [{'name': 'Ana'}, {'name': ''}]})
        .withSlug('s');
    expect((series.creators.join(), series.trailerUrl), ('Ana', null));
    expect(const WatchHistoryItem(
      contentId: 'a', title: 'A', positionMs: 5000, durationMs: 20000).minutesLeft, 1);
  });
}
