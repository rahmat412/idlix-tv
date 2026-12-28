import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/episode_sheet.dart';
import 'package:idlix/playback/playback_session.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:idlix/ui/watched_mark.dart';

import '../support.dart';

List<Episode> _season(int season, int count) => [
  for (var n = 1; n <= count; n++)
    Episode(
      id: 's${season}e$n', episodeNumber: n, runtime: 45,
      name: 'Part $n of season $season with quite a long name'),
];

void main() {
  setUp(resetStores);

  Future<PlaybackSession> open(WidgetTester t, {
    required Size size, double textScale = 1, bool Function()? fails,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final session = PlaybackSession(sources: PlaybackSources(
      resolve: (target, _, _, _) async => ResolvedPlayback(hlsMasterUrl: target.contentId),
      seriesDetail: (_) async => fails?.call() ?? false ? null : SeriesDetail(
        title: 'Show', slug: 'show',
        seasons: const [Season(seasonNumber: 1), Season(seasonNumber: 2)],
        defaultSeason: Season(seasonNumber: 1, episodes: _season(1, 40))),
      episodeDetail: (_, season, _) async =>
          EpisodeResponse(season: Season(seasonNumber: season, episodes: _season(season, 3)))));
    addTearDown(session.dispose);
    await session.play(const PlaybackTarget(
      contentId: 's1e30', contentType: 'episode', title: 'Show', slug: 'show',
      season: 1, episode: 30));
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: w!),
      home: Scaffold(body: Builder(builder: (c) => TextButton(
        onPressed: () => showEpisodes(c, session.episodes), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    return session;
  }

  for (final (size, scale) in [
    (const Size(360, 740), 1.0), (const Size(360, 740), 1.6), (const Size(844, 390), 1.0),
    (const Size(844, 390), 2.0),
  ]) {
    testWidgets('finds this episode and plays another season ($size, text x$scale)', (t) async {
      WatchHistoryStore.instance.recordStart(
        contentId: 's1e30', contentType: 'episode', title: 'Show');
      WatchHistoryStore.instance.updateProgress('s1e30', 1200000, 6000000);
      final session = await open(t, size: size, textScale: scale);
      expect(t.takeException(), isNull);
      expect(find.textContaining('30. Part 30').hitTestable(), findsOneWidget);
      expect(find.byIcon(Icons.equalizer), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WatchedMark), matching: find.byType(LinearProgressIndicator)),
        findsOneWidget);
      await t.tap(find.text('Season 2'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.tap(find.textContaining('1. Part 1 of season 2'));
      await t.pumpAndSettle();
      expect(session.target?.contentId, 's2e1');
      expect(find.text(S.current.episodes), findsNothing);
    });
  }

  testWidgets('offers another try when nothing loads', (t) async {
    var offline = true;
    await open(t, size: const Size(360, 740), fails: () => offline);
    expect(find.text(S.current.loadingError), findsOneWidget);
    offline = false;
    await t.tap(find.text(S.current.retry));
    await t.pumpAndSettle();
    expect(find.textContaining('30. Part 30'), findsOneWidget);
  });
}
