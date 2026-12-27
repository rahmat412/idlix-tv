import '../l10n/strings.dart';
import 'home_feed.dart';

final _s = S.current;

/// Same queries as the Kotlin apps: no sort is the backend's own "popular".
List<FeedRow> mobileHomeRows() => [
  FeedRow(_s.trendingNow, false, sort: 'popularity'),
  FeedRow(_s.popularSeries, true, sort: 'popularity'),
  FeedRow(_s.popularMovies, false),
  FeedRow(_s.moviesAction, false, genre: 'action'),
  FeedRow(_s.moviesComedy, false, genre: 'comedy'),
];

List<FeedRow> tvHomeRows() => [
  FeedRow(_s.trendingNow, false, sort: 'popularity'),
  FeedRow(_s.top10Movies, false),
  FeedRow(_s.popularSeries, true, sort: 'popularity'),
  FeedRow(_s.moviesAction, false, genre: 'action'),
];

List<FeedRow> tvMovieRows() => [
  FeedRow(_s.popularMoviesIndonesia, false),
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
