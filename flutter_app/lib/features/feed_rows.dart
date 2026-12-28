import '../core/repository/idlix_repository.dart';
import '../l10n/strings.dart';
import 'home_feed.dart';

final _s = S.current;

List<FeedRow> _highlights() => [
  FeedRow.of(_s.topTen, IdlixRepository.instance.topTen, ranked: true),
  FeedRow.of(_s.recommended, IdlixRepository.instance.recommendations, personal: true),
];

/// Without a sort, the website sends the newest first.
List<FeedRow> mobileHomeRows() => [
  ..._highlights(),
  FeedRow.site(_s.trendingNow, (site) => site.above),
  FeedRow(_s.popularSeries, true, sort: 'popularity'),
  FeedRow(_s.popularMovies, false, sort: 'popularity'),
  FeedRow.site('', (site) => site.below),
  FeedRow(_s.moviesAction, false, genre: 'action'),
  FeedRow(_s.moviesComedy, false, genre: 'comedy'),
];

List<FeedRow> tvHomeRows() => [
  ..._highlights(),
  FeedRow.site(_s.trendingNow, (site) => site.above),
  FeedRow(_s.popularMovies, false, sort: 'popularity'),
  FeedRow(_s.popularSeries, true, sort: 'popularity'),
  FeedRow.site('', (site) => site.below),
  FeedRow(_s.moviesAction, false, genre: 'action'),
];

List<FeedRow> tvMovieRows() => [
  FeedRow(_s.popularMoviesIndonesia, false, sort: 'popularity'),
  FeedRow(_s.latestMovies, false, sort: 'createdAt'),
  FeedRow(_s.moviesAction, false, genre: 'action'),
  FeedRow(_s.moviesComedy, false, genre: 'comedy'),
  FeedRow(_s.moviesHorror, false, genre: 'horror'),
  FeedRow(_s.moviesScifi, false, genre: 'science-fiction'),
];

List<FeedRow> tvSeriesRows() => [
  FeedRow(_s.popularSeries, true, sort: 'popularity'),
  FeedRow(_s.onTheAirSeries, true, sort: 'createdAt'),
  FeedRow(_s.seriesDrama, true, genre: 'drama'),
  FeedRow(_s.seriesAction, true, genre: 'action'),
  FeedRow(_s.seriesComedy, true, genre: 'comedy'),
];
