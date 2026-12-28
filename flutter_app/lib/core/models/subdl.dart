import '../util/json.dart';

class SubdlItem {
  const SubdlItem({this.sdId, this.type, this.name, this.imdbId, this.tmdbId, this.year});
  factory SubdlItem.fromJson(Json j) => SubdlItem(
    sdId: asIntOrNull(j['sd_id']),
    type: asStringOrNull(j['type']),
    name: asStringOrNull(j['name']),
    imdbId: asStringOrNull(j['imdb_id']),
    tmdbId: asIntOrNull(j['tmdb_id']),
    year: asIntOrNull(j['year']),
  );
  final int? sdId, tmdbId, year;
  final String? type, name, imdbId;
}

class SubdlSubtitle {
  const SubdlSubtitle({
    this.releaseName, this.name, this.lang, this.author, this.url = '',
    this.language, this.season, this.episode,
  });
  factory SubdlSubtitle.fromJson(Json j) => SubdlSubtitle(
    releaseName: asStringOrNull(j['release_name']),
    name: asStringOrNull(j['name']),
    lang: asStringOrNull(j['lang']),
    author: asStringOrNull(j['author']),
    url: asString(j['url']),
    language: asStringOrNull(j['language']),
    season: asIntOrNull(j['season']),
    episode: asIntOrNull(j['episode']),
  );
  final String? releaseName, name, lang, author, language;
  final String url;
  final int? season, episode;

  String get downloadUrl => url.startsWith('http') ? url : 'https://dl.subdl.com$url';
  bool get isIndonesian =>
      language?.toUpperCase() == 'ID' || lang?.toLowerCase() == 'indonesian';
  bool get isEnglish =>
      language?.toUpperCase() == 'EN' || lang?.toLowerCase() == 'english';
}

class SubdlQuery {
  const SubdlQuery({
    this.filmName, this.sdId, this.tmdbId, this.imdbId, this.year,
    this.type = 'movie', this.season, this.episode, this.languages = 'ID,EN',
  });
  final String? filmName, imdbId;
  final int? sdId, tmdbId, year, season, episode;
  final String type, languages;
}

enum SubdlErrorReason { network, invalidKey, quota, http, parse }

sealed class SubdlSearchResult {
  const SubdlSearchResult();
}

class SubdlFound extends SubdlSearchResult {
  const SubdlFound(this.subtitles, [this.candidates = const []]);
  final List<SubdlSubtitle> subtitles;
  final List<SubdlItem> candidates;
}

class SubdlNotFound extends SubdlSearchResult {
  const SubdlNotFound([this.candidates = const []]);
  final List<SubdlItem> candidates;
}

class SubdlFailure extends SubdlSearchResult {
  const SubdlFailure(this.reason, [this.message]);
  final SubdlErrorReason reason;
  final String? message;
}

sealed class SubdlTestResult {
  const SubdlTestResult();
}

class SubdlTestOk extends SubdlTestResult {
  const SubdlTestOk(this.count);
  final int count;
}

class SubdlTestQuota extends SubdlTestResult {
  const SubdlTestQuota();
}

class SubdlTestHttp extends SubdlTestResult {
  const SubdlTestHttp(this.code);
  final int code;
}

class SubdlTestEmptyKey extends SubdlTestResult {
  const SubdlTestEmptyKey();
}

class SubdlTestNetwork extends SubdlTestResult {
  const SubdlTestNetwork(this.message);
  final String? message;
}
