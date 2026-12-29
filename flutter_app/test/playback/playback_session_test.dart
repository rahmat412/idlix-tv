import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/models/subdl.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:idlix/playback/playback_session.dart';

import '../support.dart';

const _movie = PlaybackTarget(contentId: 'm1', contentType: 'movie', title: 'Film');
PlaybackTarget _episode(String id, int season, int n) => PlaybackTarget(
  contentId: id, contentType: 'episode', title: 'Show E$n', historyTitle: 'Show',
  slug: 'show', season: season, episode: n);

const _show = SeriesDetail(
  id: 's', title: 'Show', slug: 'show',
  seasons: [Season(seasonNumber: 2), Season(seasonNumber: 1)],
  defaultSeason: Season(seasonNumber: 1, episodes: [
    Episode(id: 'e1', episodeNumber: 1), Episode(id: 'e2', episodeNumber: 2),
  ]));

PlaybackSources _sources({
  Future<ResolvedPlayback> Function(PlaybackTarget)? resolve,
  Future<SubdlSearchResult> Function(SubdlQuery)? search,
  Future<SubtitleTrack?> Function(SubdlSubtitle)? download,
  Future<SubtitleTrack?> Function(PlaybackTarget, String)? find,
}) => PlaybackSources(
  resolve: (t, _, _, _) =>
      resolve?.call(t) ?? Future.value(ResolvedPlayback(hlsMasterUrl: 'https://x/${t.contentId}')),
  seriesDetail: (_) async => _show,
  episodeDetail: (_, season, _) async => EpisodeResponse(
    season: Season(seasonNumber: season, episodes: [Episode(id: 's${season}e1')])),
  searchSubdl: search ?? (_) async => const SubdlNotFound(),
  downloadSubdl: download ?? (_) async => null,
  findSubtitle: find ?? (_, _) async => null);

void main() {
  setUp(resetStores);

  test('resolves, records history and resumes from the saved position', () async {
    WatchHistoryStore.instance.recordStart(
      contentId: 'm1', contentType: 'movie', title: 'Film');
    WatchHistoryStore.instance.updateProgress('m1', 600000, 6000000);
    final s = PlaybackSession(sources: _sources());
    addTearDown(s.dispose);
    await s.play(_movie);
    expect((s.loading, s.error, s.stream?.hlsMasterUrl), (false, null, 'https://x/m1'));
    expect(s.startPositionMs, WatchHistoryStore.instance.savedPosition('m1'));
    expect(s.startPositionMs, greaterThan(0));
    expect(WatchHistoryStore.instance.find('m1')?.title, 'Film');
  });

  test('a slow answer for the previous title is ignored', () async {
    final slow = Completer<ResolvedPlayback>();
    final s = PlaybackSession(sources: _sources(resolve: (t) => t.contentId == 'm1'
        ? slow.future
        : Future.value(const ResolvedPlayback(hlsMasterUrl: 'second'))));
    addTearDown(s.dispose);
    final first = s.play(_movie);
    await s.play(const PlaybackTarget(contentId: 'm2', contentType: 'movie', title: 'Two'));
    slow.complete(const ResolvedPlayback(hlsMasterUrl: 'first'));
    await first;
    expect(s.stream?.hlsMasterUrl, 'second');
    expect(s.target?.contentId, 'm2');
  });

  group('address renewal', () {
    late DateTime clock;
    setUp(() {
      clock = DateTime(2026);
      PlaybackSession.now = () => clock;
    });
    tearDown(() => PlaybackSession.now = DateTime.now);

    test('swaps the address without opening another video', () async {
      var calls = 0;
      final s = PlaybackSession(sources: _sources(
        resolve: (_) async => ResolvedPlayback(hlsMasterUrl: 'https://x/${++calls}')));
      addTearDown(s.dispose);
      await s.play(_movie);
      final id = s.streamId;
      clock = clock.add(const Duration(minutes: 50));
      expect(s.addressAge, const Duration(minutes: 50));

      final both = [s.renewAddress(), s.renewAddress()];
      expect(s.renewing, isTrue);
      expect(await Future.wait(both), ['https://x/2', 'https://x/2']);
      expect((s.renewing, s.streamId, s.addressAge), (false, id, Duration.zero));
      expect((s.stream?.hlsMasterUrl, s.error, s.loading), ('https://x/2', null, false));
    });

    test('a failed renewal leaves the video alone', () async {
      var calls = 0;
      final s = PlaybackSession(sources: _sources(resolve: (_) async =>
          ++calls == 1 ? const ResolvedPlayback(hlsMasterUrl: 'one') : throw StateError('no')));
      addTearDown(s.dispose);
      await s.play(_movie);
      expect(await s.renewAddress(), isNull);
      expect((s.stream?.hlsMasterUrl, s.error, s.renewing), ('one', null, false));
    });

    test('starting another title drops a renewal under way', () async {
      final slow = Completer<ResolvedPlayback>();
      var calls = 0;
      final s = PlaybackSession(sources: _sources(resolve: (t) => ++calls == 2
          ? slow.future
          : Future.value(ResolvedPlayback(hlsMasterUrl: t.contentId))));
      addTearDown(s.dispose);
      await s.play(_movie);
      final renewal = s.renewAddress();
      await Future<void>.delayed(Duration.zero);
      await s.play(const PlaybackTarget(contentId: 'm2', contentType: 'movie', title: 'Two'));
      expect(s.renewing, isFalse);
      slow.complete(const ResolvedPlayback(hlsMasterUrl: 'late'));
      expect(await renewal, isNull);
      expect(s.stream?.hlsMasterUrl, 'm2');
    });
  });

  test('a missing subtitle never holds up the video, nor replaces a choice', () async {
    const french = SubtitleTrack(lang: 'fr', label: 'French', path: 'fr');
    const found = SubtitleTrack(lang: 'xx', label: 'Found', path: 'found');
    for (final choose in [false, true]) {
      final late = Completer<SubtitleTrack?>();
      final s = PlaybackSession(sources: _sources(
        resolve: (_) async => const ResolvedPlayback(hlsMasterUrl: 'a', subtitles: [french]),
        find: (_, _) => late.future));
      addTearDown(s.dispose);
      await s.play(_movie);
      expect((s.loading, s.stream?.hlsMasterUrl, s.activeSubtitle), (false, 'a', french));
      if (choose) s.selectSubtitle(null);
      final id = s.streamId;
      late.complete(found);
      await Future<void>.delayed(Duration.zero);
      expect(s.activeSubtitle, choose ? null : found);
      expect(s.stream?.subtitles, unorderedEquals([french, found]));
      expect(s.streamId, id);
    }
  });

  test('failure is reported and retry recovers', () async {
    var calls = 0;
    final s = PlaybackSession(sources: _sources(resolve: (_) async =>
        ++calls == 1 ? throw StateError('boom') : const ResolvedPlayback(hlsMasterUrl: 'ok')));
    addTearDown(s.dispose);
    await s.play(_movie);
    expect(s.error, isNotEmpty);
    await s.retry();
    expect((s.error, s.stream?.hlsMasterUrl), (null, 'ok'));
  });

  test('next episode: within the season, across seasons, and the last one', () async {
    final sources = _sources();
    final a = await findNextEpisode(sources, _episode('e1', 1, 1));
    expect((a?.season, a?.episode.id), (1, 'e2'));
    final b = await findNextEpisode(sources, _episode('e2', 1, 2));
    expect((b?.season, b?.episode.id), (2, 's2e1'));
    expect(await findNextEpisode(sources, _episode('s2e1', 2, 1)), isNull);
  });

  test('playNext moves on and clears the dismissal', () async {
    final s = PlaybackSession(sources: _sources());
    addTearDown(s.dispose);
    await s.play(_episode('e1', 1, 1));
    await pumpEventQueue();
    s.dismissNext();
    await s.playNext();
    expect((s.target?.contentId, s.nextDismissed), ('e2', false));
  });

  test('SubDL: candidates, manual search and a downloaded track becomes active', () async {
    final asked = <SubdlQuery>[];
    const track = SubtitleTrack(lang: 'id', label: 'SubDL', path: '/tmp/a.srt');
    final s = PlaybackSession(sources: _sources(
      search: (q) async {
        asked.add(q);
        return q.filmName == 'Right'
            ? const SubdlFound([SubdlSubtitle(releaseName: 'R', url: 'u')])
            : const SubdlNotFound([SubdlItem(name: 'Maybe', sdId: 9)]);
      },
      download: (_) async => track));
    addTearDown(s.dispose);
    await s.play(_movie);
    await s.subdl.searchCurrent();
    expect(s.subdl.candidates.single.name, 'Maybe');
    await s.subdl.searchManual(
      const SubdlForm(title: 'Right', year: '2020', season: '', episode: ''));
    expect((asked.last.filmName, asked.last.year), ('Right', 2020));
    expect(await s.subdl.select(s.subdl.results.single), isTrue);
    expect(s.activeSubtitle?.path, '/tmp/a.srt');
    s.toggleSubtitle();
    expect(s.activeSubtitle, isNull);
  });
}
