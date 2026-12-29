import '../config.dart';
import '../../l10n/strings.dart';
import '../util/json.dart';
import '../util/text.dart';

const _tmdb = 'https://image.tmdb.org/t/p/';

String? avatarUrlOf(Object? path) => switch (asStringOrNull(path).orNull) {
  null => null,
  final path => AppConfig.backendUri.resolve(path).toString(),
};

/// Resolves a TMDB path. Absolute and `file://` URLs (offline posters) pass
/// through, except full-size TMDB images, which are far too large.
String tmdbImage(String? path, String size) {
  if (path.isBlank) return '';
  if (path!.startsWith('${_tmdb}original/')) {
    return path.replaceFirst('/original/', '/$size/');
  }
  if (path.startsWith('http') || path.startsWith('file:')) return path;
  return '$_tmdb$size$path';
}

/// The app opens these outside itself.
String? _httpsUrl(Object? url) {
  final text = asStringOrNull(url);
  return Uri.tryParse(text ?? '')?.isScheme('https') ?? false ? text : null;
}

String formatRating(String? vote) =>
    double.tryParse(vote ?? '')?.toStringAsFixed(1) ?? 'N/A';

bool isSeriesType(String? type) {
  final t = type?.toLowerCase() ?? '';
  return t.contains('series') || t == 'tv' || t == 'episode';
}

class Genre {
  const Genre({this.id = '', this.name = '', this.slug = ''});
  factory Genre.fromJson(Json j) => Genre(
    id: asString(j['id']),
    name: asString(j['name']),
    slug: asString(j['slug']),
  );
  final String id, name, slug;
}

/// Someone who made or acts in a title. [id] opens their other titles.
class Person {
  const Person(this.name, [this.id]);
  final String name;
  final int? id;
}

class CastMember {
  const CastMember({
    this.id = '', this.name = '', this.character, this.profilePath, this.personId,
  });
  factory CastMember.fromJson(Json j) => CastMember(
    id: asString(j['id']),
    name: asString(j['name']),
    character: asStringOrNull(j['character']),
    profilePath: asStringOrNull(j['profilePath']),
    personId: asIntOrNull(j['tmdbPersonId']),
  );
  final String id, name;
  final String? character, profilePath;
  final int? personId;
  Person get person => Person(name, personId);
  String get profileUrl => tmdbImage(profilePath, 'w342');
}

/// A poster-card entry: movie, series or search result.
class MediaItem {
  const MediaItem({
    this.id = '',
    this.title = '',
    this.slug = '',
    this.posterPath,
    this.backdropPath,
    this.logoPath,
    this.releaseDate,
    this.voteAverage,
    this.viewCount = 0,
    this.quality,
    this.country,
    this.runtime,
    this.overview,
    this.numberOfSeasons,
    this.contentType = 'movie',
    this.genres = const [],
    this.hasVideo = true,
    this.season,
    this.episode,
  });

  factory MediaItem.fromJson(Json j, {String defaultType = 'movie'}) {
    final rawGenres = j['genres'];
    return MediaItem(
      id: asString(j['id']),
      title: asString(j['title']),
      slug: asString(j['slug']),
      posterPath: asStringOrNull(j['posterPath']),
      backdropPath: asStringOrNull(j['backdropPath']),
      logoPath: asStringOrNull(j['logoPath']),
      releaseDate: asStringOrNull(j['releaseDate']) ?? asStringOrNull(j['firstAirDate']),
      voteAverage: asStringOrNull(j['voteAverage']),
      viewCount: asInt(j['viewCount']),
      quality: asStringOrNull(j['quality']),
      country: asStringOrNull(j['country']),
      runtime: asIntOrNull(j['runtime']),
      overview: asStringOrNull(j['overview']),
      numberOfSeasons: asIntOrNull(j['numberOfSeasons']),
      contentType: asString(j['contentType'], defaultType),
      // Search returns plain strings, lists return objects.
      genres: rawGenres is List
          ? [
              for (final g in rawGenres)
                if (g is Map) Genre.fromJson(g.cast()) else Genre(name: '$g'),
            ]
          : const [],
      hasVideo: asBool(j['hasVideo'], true),
    );
  }

  /// A single episode, shown as its series.
  factory MediaItem.fromEpisode(Json j) {
    final series = asMap(j['series']) ?? const {};
    return MediaItem(
      id: asString(j['id']),
      title: asString(series['title']),
      slug: asString(series['slug']),
      posterPath: asStringOrNull(series['posterPath']),
      releaseDate: asStringOrNull(series['firstAirDate']),
      contentType: 'tv_series',
      season: asInt(asMap(j['season'])?['seasonNumber'], 1),
      episode: asIntOrNull(j['episodeNumber']),
    );
  }

  /// An entry of the account's own lists, which name some fields differently.
  factory MediaItem.fromLibrary(Json j) => MediaItem(
    id: asString(j['id']),
    title: asString(j['title']),
    slug: asString(j['slug']),
    posterPath: asStringOrNull(j['posterPath']),
    releaseDate: asStringOrNull(j['year']),
    voteAverage: asStringOrNull(j['voteAverage']),
    quality: asStringOrNull(j['quality']),
    contentType: asString(j['type'], 'movie'),
  );

  Json toLibrary() => withoutNulls({
    'id': id, 'title': title, 'slug': slug, 'posterPath': posterPath, 'year': year,
    'voteAverage': voteAverage, 'quality': quality, 'type': contentType,
  });

  final String id, title, slug, contentType;
  final String? posterPath, backdropPath, logoPath, releaseDate;
  final String? voteAverage, quality, country, overview;
  final int viewCount;
  final int? runtime, numberOfSeasons;
  final List<Genre> genres;
  final bool hasVideo;

  /// Set for a single episode; [id] is then the episode's.
  final int? season, episode;

  bool get isSeries => isSeriesType(contentType);
  String? get badge => episode == null ? quality.orNull : 'S$season E$episode';
  String get posterUrl => tmdbImage(posterPath, 'w342');
  String get backdropUrl => tmdbImage(backdropPath, 'w1280');
  String get logoUrl => tmdbImage(logoPath, 'w500');
  String get rating => formatRating(voteAverage);
  String get year => (releaseDate?.length ?? 0) >= 4 ? releaseDate!.substring(0, 4) : '';
}

class MediaPage {
  const MediaPage({this.items = const [], this.page = 1, this.totalPages = 1});
  factory MediaPage.fromJson(Json j, {String defaultType = 'movie'}) {
    final p = asMap(j['pagination']) ?? const {};
    return MediaPage(
      items: asList(j['data'], (e) => MediaItem.fromJson(e, defaultType: defaultType)),
      page: asInt(p['page'], 1),
      totalPages: asInt(p['totalPages'], 1),
    );
  }

  /// What a person made, then what they act in, or the other way round. Each
  /// part starts with the newest.
  factory MediaPage.fromPerson(Json j, {required bool madeFirst}) {
    List<MediaItem> both(String films, String series) => [
      ...asList(j[films], MediaItem.fromJson),
      ...asList(j[series], (i) => MediaItem.fromJson(i, defaultType: 'tv_series')),
    ]..sort((a, b) => (b.releaseDate ?? '').compareTo(a.releaseDate ?? ''));
    final made = both('directedMovies', 'createdSeries');
    final acted = both('castMovies', 'castSeries');
    return MediaPage(items: madeFirst ? [...made, ...acted] : [...acted, ...made]);
  }

  final List<MediaItem> items;
  final int page, totalPages;
}

/// One value of a filter, as the website knows it and as the viewer reads it.
class FilterChoice {
  const FilterChoice(this.value, this.label);
  final String value, label;
}

/// How often people saved or shared a title.
class TitleCounts {
  const TitleCounts({this.saved = 0, this.favourites = 0, this.shares = 0});
  factory TitleCounts.fromJson(Json j) => TitleCounts(
    saved: asInt(j['watchlistCount']),
    favourites: asInt(j['favouriteCount']),
    shares: asInt(j['shareCount']),
  );
  final int saved, favourites, shares;
  bool get isEmpty => saved + favourites + shares == 0;
}

class MovieDetail {
  const MovieDetail({
    this.id = '',
    this.tmdbId,
    this.imdbId,
    this.title = '',
    this.slug = '',
    this.overview,
    this.tagline,
    this.posterPath,
    this.backdropPath,
    this.logoPath,
    this.releaseDate,
    this.runtime,
    this.voteAverage,
    this.viewCount = 0,
    this.quality,
    this.country,
    this.language,
    this.genres = const [],
    this.cast = const [],
    this.trailerUrl,
    this.director,
  });
  factory MovieDetail.fromJson(Json j) => MovieDetail(
    id: asString(j['id']),
    tmdbId: asIntOrNull(j['tmdbId']),
    imdbId: asStringOrNull(j['imdbId']),
    title: asString(j['title']),
    slug: asString(j['slug']),
    overview: asStringOrNull(j['overview']),
    tagline: asStringOrNull(j['tagline']),
    posterPath: asStringOrNull(j['posterPath']),
    backdropPath: asStringOrNull(j['backdropPath']),
    logoPath: asStringOrNull(j['logoPath']),
    releaseDate: asStringOrNull(j['releaseDate']),
    runtime: asIntOrNull(j['runtime']) ?? asIntOrNull(j['duration']),
    voteAverage: asStringOrNull(j['voteAverage']),
    viewCount: asInt(j['viewCount']),
    quality: asStringOrNull(j['quality']),
    country: asStringOrNull(j['country']),
    language: asStringOrNull(j['originalLanguage']),
    genres: asList(j['genres'], Genre.fromJson),
    cast: asList(j['cast'], CastMember.fromJson),
    trailerUrl: _httpsUrl(j['trailerUrl']),
    director: switch (asString(j['director'])) {
      '' => null,
      final name => Person(name, asIntOrNull(j['directorTmdbId'])),
    },
  );

  MovieDetail withSlug(String slug) => MovieDetail(
    id: id, tmdbId: tmdbId, imdbId: imdbId, title: title, slug: slug,
    overview: overview, tagline: tagline, posterPath: posterPath,
    backdropPath: backdropPath, logoPath: logoPath, releaseDate: releaseDate, runtime: runtime,
    voteAverage: voteAverage, viewCount: viewCount, quality: quality,
    country: country, language: language, genres: genres, cast: cast, trailerUrl: trailerUrl,
    director: director,
  );

  final String id, title, slug;
  final int? tmdbId, runtime;
  final int viewCount;
  final String? imdbId, overview, tagline, posterPath, backdropPath, logoPath;
  final String? releaseDate, voteAverage, quality, country, language, trailerUrl;
  final Person? director;
  final List<Genre> genres;
  final List<CastMember> cast;

  String get posterUrl => tmdbImage(posterPath, 'w342');
  String get backdropUrl => tmdbImage(backdropPath, 'w1280');
  String get logoUrl => tmdbImage(logoPath, 'w500');
}

class Season {
  const Season({
    this.id = '',
    this.seasonNumber = 1,
    this.name = '',
    this.episodeCount = 0,
    this.episodes = const [],
  });
  factory Season.fromJson(Json j) => Season(
    id: asString(j['id']),
    seasonNumber: asInt(j['seasonNumber'], 1),
    name: asString(j['name']),
    episodeCount: asInt(j['episodeCount']),
    episodes: asList(j['episodes'], Episode.fromJson),
  );
  final String id, name;
  final int seasonNumber, episodeCount;

  /// Only populated for the default season and episode-detail responses.
  final List<Episode> episodes;

  String get label => name.isBlank ? 'Season $seasonNumber' : name;
}

class Episode {
  const Episode({
    this.id = '',
    this.episodeNumber = 1,
    this.name = '',
    this.overview,
    this.stillPath,
    this.airDate,
    this.runtime,
    this.voteAverage,
    this.hasVideo = true,
  });
  factory Episode.fromJson(Json j) => Episode(
    id: asString(j['id']),
    episodeNumber: asInt(j['episodeNumber'], 1),
    name: asString(j['name']),
    overview: asStringOrNull(j['overview']),
    stillPath: asStringOrNull(j['stillPath']),
    airDate: asStringOrNull(j['airDate']),
    runtime: asIntOrNull(j['runtime']),
    voteAverage: asStringOrNull(j['voteAverage']),
    hasVideo: asBool(j['hasVideo'], true),
  );
  final String id, name;
  final int episodeNumber;
  final int? runtime;
  final String? overview, stillPath, airDate, voteAverage;
  final bool hasVideo;
  String get stillUrl => tmdbImage(stillPath, 'w500');

  /// Length, first broadcast and rating, as far as they are known.
  List<String> get facts {
    final s = S.current, date = DateTime.tryParse(airDate ?? ''), vote = formatRating(voteAverage);
    return [
      if ((runtime ?? 0) > 0) s.minutes(runtime!),
      if (date != null) s.date(date),
      if (vote != 'N/A' && vote != '0.0') '★ $vote',
    ];
  }
}

class SeriesDetail {
  const SeriesDetail({
    this.id = '',
    this.tmdbId,
    this.imdbId,
    this.title = '',
    this.slug = '',
    this.overview,
    this.tagline,
    this.posterPath,
    this.backdropPath,
    this.logoPath,
    this.firstAirDate,
    this.numberOfSeasons = 1,
    this.numberOfEpisodes = 1,
    this.voteAverage,
    this.country,
    this.language,
    this.status,
    this.genres = const [],
    this.seasons = const [],
    this.cast = const [],
    this.defaultSeason,
    this.trailerUrl,
    this.creators = const [],
  });
  factory SeriesDetail.fromJson(Json j) {
    final ds = asMap(j['defaultSeason']);
    return SeriesDetail(
      id: asString(j['id']),
      tmdbId: asIntOrNull(j['tmdbId']),
      imdbId: asStringOrNull(j['imdbId']),
      title: asString(j['title']),
      slug: asString(j['slug']),
      overview: asStringOrNull(j['overview']),
      tagline: asStringOrNull(j['tagline']),
      posterPath: asStringOrNull(j['posterPath']),
      backdropPath: asStringOrNull(j['backdropPath']),
      logoPath: asStringOrNull(j['logoPath']),
      firstAirDate: asStringOrNull(j['firstAirDate']),
      numberOfSeasons: asInt(j['numberOfSeasons'], 1),
      numberOfEpisodes: asInt(j['numberOfEpisodes'], 1),
      voteAverage: asStringOrNull(j['voteAverage']),
      country: asStringOrNull(j['country']),
      language: asStringOrNull(j['originalLanguage']),
      status: asStringOrNull(j['status']),
      genres: asList(j['genres'], Genre.fromJson),
      seasons: asList(j['seasons'], Season.fromJson),
      cast: asList(j['cast'], CastMember.fromJson),
      defaultSeason: ds == null ? null : Season.fromJson(ds),
      trailerUrl: _httpsUrl(j['trailerUrl']),
      creators: [
        for (final p in asList(j['createdBy'], (c) => Person(asString(c['name']), asIntOrNull(c['id']))))
          if (p.name.isNotBlank) p,
      ],
    );
  }

  SeriesDetail withSlug(String slug) => SeriesDetail(
    id: id, tmdbId: tmdbId, imdbId: imdbId, title: title, slug: slug,
    overview: overview, tagline: tagline, posterPath: posterPath,
    backdropPath: backdropPath, logoPath: logoPath, firstAirDate: firstAirDate,
    numberOfSeasons: numberOfSeasons, numberOfEpisodes: numberOfEpisodes,
    voteAverage: voteAverage, country: country, language: language, status: status,
    genres: genres, seasons: seasons, cast: cast, defaultSeason: defaultSeason,
    trailerUrl: trailerUrl, creators: creators,
  );

  final String id, title, slug;
  final int? tmdbId;
  final int numberOfSeasons, numberOfEpisodes;
  final String? imdbId, overview, tagline, posterPath, backdropPath, logoPath;
  final String? firstAirDate, voteAverage, country, language, status, trailerUrl;
  final List<Person> creators;
  final List<Genre> genres;
  final List<Season> seasons;
  final List<CastMember> cast;
  final Season? defaultSeason;

  String get posterUrl => tmdbImage(posterPath, 'w342');
  String get backdropUrl => tmdbImage(backdropPath, 'w1280');
  String get logoUrl => tmdbImage(logoPath, 'w500');
}

class EpisodeResponse {
  const EpisodeResponse({this.season, this.episode});
  factory EpisodeResponse.fromJson(Json j) {
    final s = asMap(j['season']), e = asMap(j['episode']);
    return EpisodeResponse(
      season: s == null ? null : Season.fromJson(s),
      episode: e == null ? null : Episode.fromJson(e),
    );
  }
  final Season? season;
  final Episode? episode;
}
