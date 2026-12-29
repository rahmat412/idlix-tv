import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/watch_history_item.dart';
import 'package:idlix/features/spotlight.dart';
import 'package:idlix/l10n/strings.dart';

import 'support.dart';

void main() {
  setUp(resetStores);
  const slow = Duration(seconds: 2);

  Future<void> use(
    WidgetTester t, StoryRepository site, Future<void> Function(SpotlightFeed) body) async {
    final feed = SpotlightFeed(repository: site);
    await body(feed);
    feed.dispose();
    await t.pump(slow);
  }

  testWidgets('only a title that the viewer rests on is looked up, and only once', (t) async {
    final site = StoryRepository();
    await use(t, site, (feed) async {
      final films = [for (final m in titles('Film', 3)) Spotlight.title(m)];
      for (final film in films) {
        feed.show(film);
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(feed.value, isNull);
      expect(site.asked, isEmpty);
      await t.pump(SpotlightFeed.rest);
      expect((feed.value!.title, feed.value!.overview), ('Film 3', 'Story of Film-3'));
      expect(feed.value!.facts, ['2020', S.current.minutes(90), 'Drama']);
      feed..show(films[0])..show(films[2]);
      await t.pump(SpotlightFeed.rest);
      expect(site.asked, ['Film-3']);
    });
  });

  testWidgets('a slow answer fills in later, unless the viewer has moved on', (t) async {
    final site = StoryRepository()..delay = slow;
    await use(t, site, (feed) async {
      final films = [for (final m in titles('Film', 2)) Spotlight.title(m)];
      feed.show(films[0]);
      await t.pump(SpotlightFeed.rest);
      expect(feed.value, isNull);
      await t.pump(const Duration(seconds: 1));
      expect((feed.value!.title, feed.value!.overview), ('Film 1', null));
      await t.pump(slow);
      expect(feed.value!.overview, 'Story of Film-1');
      feed.show(films[1]);
      await t.pump(const Duration(milliseconds: 1500));
      expect(feed.value!.title, 'Film 2');
      feed.clear();
      await t.pump(slow);
      expect(feed.value, isNull);
    });
  });

  testWidgets('an unknown title keeps what its list said and is asked for again', (t) async {
    final site = StoryRepository()..known = false;
    await use(t, site, (feed) async {
      final film = Spotlight.title(titles('Film', 1).single);
      feed.show(film);
      await t.pump(SpotlightFeed.rest);
      expect((feed.value!.title, feed.value!.rating), ('Film 1', '7.5'));
      site.known = true;
      feed.show(film);
      await t.pump(SpotlightFeed.rest);
      expect(feed.value!.overview, isNotNull);
    });
  });

  testWidgets('an episode keeps its own picture and says what is left', (t) async {
    final site = StoryRepository();
    await use(t, site, (feed) async {
      feed.show(Spotlight.history(const WatchHistoryItem(
        contentId: 'e', contentType: 'episode', title: 'Show', slug: 'show',
        episodeTitle: 'S1E2: Two', backdropUrl: '/still.jpg',
        positionMs: 600000, durationMs: 1800000)));
      await t.pump(SpotlightFeed.rest);
      final shown = feed.value!;
      expect(shown.note, 'S1E2: Two • ${S.current.remainingMinutes(20)}');
      expect(shown.imageUrl, endsWith('/w1280/still.jpg'));
      expect(shown.facts, ['2021', S.current.seasonCount(2)]);
      expect(site.asked, ['series show']);
    });
  });

  test('titles without votes show no rating', () {
    expect(Spotlight.title(const MediaItem(title: 'New', voteAverage: '0.0')).rating, isNull);
  });
}
