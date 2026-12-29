import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/downloads/download_item.dart';
import 'package:idlix/downloads/download_store.dart';
import 'package:idlix/playback/playback_session.dart';

import '../support.dart';

const _show = SeriesDetail(
  title: 'Show', slug: 'show',
  seasons: [Season(seasonNumber: 1), Season(seasonNumber: 2), Season(seasonNumber: 3)],
  defaultSeason: Season(seasonNumber: 1, episodes: [
    Episode(id: 's1e1', episodeNumber: 1, name: 'One'),
    Episode(id: 's1e2', episodeNumber: 2, name: 'Two'),
  ]));

PlaybackTarget _playing(int season, int n) => PlaybackTarget(
  contentId: 's${season}e$n', contentType: 'episode', title: 'Show', historyTitle: 'Show',
  slug: 'show', season: season, episode: n);

void main() {
  setUp(resetStores);

  var asked = 0, askedForSeries = 0;
  SeriesDetail? detail;
  late Future<EpisodeResponse?> Function(int season) season;
  setUp(() {
    asked = askedForSeries = 0;
    detail = _show;
    season = (n) async => EpisodeResponse(
      season: Season(seasonNumber: n, episodes: [Episode(id: 's${n}e1')]));
  });

  Future<PlaybackSession> play(PlaybackTarget target) async {
    final session = PlaybackSession(sources: PlaybackSources(
      resolve: (t, _, _, _) async => ResolvedPlayback(hlsMasterUrl: 'https://x/${t.contentId}'),
      seriesDetail: (_) async {
        askedForSeries++;
        return detail;
      },
      episodeDetail: (_, n, _) {
        asked++;
        return season(n);
      }));
    addTearDown(session.dispose);
    await session.play(target);
    await pumpEventQueue();
    asked = 0;
    return session;
  }

  String listed(PlaybackSession s) => [for (final e in s.episodes.episodes) e.id].join(' ');

  test('opens the season that is playing and plays from any other', () async {
    final session = await play(_playing(2, 1));
    final browser = session.episodes;
    await browser.open();
    expect((browser.season, listed(session)), (2, 's2e1'));
    expect(browser.isCurrent(browser.episodes.single), isTrue);

    await browser.select(1);
    expect(listed(session), 's1e1 s1e2');
    browser.play(browser.episodes.last);
    await pumpEventQueue();
    final target = session.target!;
    expect((target.contentId, target.season, target.episode), ('s1e2', 1, 2));
    expect((target.title, target.historyTitle), ('Show - S1E2: Two', 'Show'));
    expect(session.stream?.hlsMasterUrl, 'https://x/s1e2');
  });

  test('what was loaded for the next episode is used for the list', () async {
    final session = await play(_playing(1, 1));
    expect(session.episodes.seasons, isNotEmpty);
    await session.episodes.open();
    expect((listed(session), askedForSeries), ('s1e1 s1e2', 1));
  });

  test('a season is asked for once', () async {
    final session = await play(_playing(2, 1));
    await session.episodes.open();
    await session.episodes.select(1);
    await session.episodes.open();
    expect((session.episodes.season, asked), (2, 1));
  });

  test('the episode that is playing is not started again', () async {
    final session = await play(_playing(1, 1));
    await session.episodes.open();
    final running = session.streamId;
    session.episodes.play(session.episodes.episodes.first);
    await pumpEventQueue();
    expect(session.streamId, running);
  });

  test('a slow answer for another season is ignored', () async {
    final session = await play(_playing(1, 1));
    await session.episodes.open();
    final slow = Completer<EpisodeResponse?>();
    final answer = season;
    season = (n) => n == 2 ? slow.future : answer(n);
    final second = session.episodes.select(2);
    expect((session.episodes.loading, listed(session)), (true, ''));
    await session.episodes.select(3);
    slow.complete(await answer(2));
    await second;
    expect((session.episodes.season, listed(session)), (3, 's3e1'));
  });

  test('a season that did not load can be tried again', () async {
    final session = await play(_playing(2, 1));
    final answer = season;
    season = (_) async => null;
    await session.episodes.open();
    expect((session.episodes.loading, listed(session)), (false, ''));
    season = answer;
    await session.episodes.open();
    expect(listed(session), 's2e1');
  });

  test('without a connection it lists the downloads', () async {
    detail = null;
    DownloadItem.root = (await Directory.systemTemp.createTemp('episodes')).path;
    addTearDown(() => Directory(DownloadItem.root).delete(recursive: true));
    File('${DownloadItem.root}/index.m3u8').createSync();
    for (final (s, n) in [(2, 1), (1, 2), (1, 1)]) {
      final item = DownloadItem(
        contentId: 's${s}e$n', contentType: 'episode', slug: 'show', title: 'Show - $n',
        seriesTitle: 'Show', episodeTitle: 'S${s}E$n: Part $n',
        seasonNumber: s, episodeNumber: n, status: DownloadStatus.completed,
        localPlaylistPath: 'index.m3u8');
      DownloadStore.instance.upsert(item);
      addTearDown(() => DownloadStore.instance.remove(item.contentId));
    }
    final session = await play(_playing(1, 2));
    await session.episodes.open();
    expect([for (final s in session.episodes.seasons) s.seasonNumber], [1, 2]);
    expect(listed(session), 's1e1 s1e2');
    expect(session.episodes.episodes.first.name, 'Part 1');
  });

  test('a film has no list', () async {
    final session = await play(
      const PlaybackTarget(contentId: 'm', contentType: 'movie', title: 'Film', slug: 'film'));
    expect(session.episodes.available, isFalse);
  });
}
