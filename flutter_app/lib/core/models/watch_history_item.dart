import '../util/json.dart';
import 'catalog.dart';

class WatchHistoryItem {
  const WatchHistoryItem({
    required this.contentId,
    required this.title,
    this.contentType = 'movie',
    this.posterUrl,
    this.backdropUrl,
    this.slug,
    this.episodeTitle,
    this.seasonNumber,
    this.episodeNumber,
    this.positionMs = 0,
    this.durationMs = 0,
    this.lastWatchedTime = 0,
  });
  factory WatchHistoryItem.fromJson(Json j) => WatchHistoryItem(
    contentId: asString(j['contentId']),
    contentType: asString(j['contentType'], 'movie'),
    title: asString(j['title']),
    posterUrl: asStringOrNull(j['posterUrl']),
    backdropUrl: asStringOrNull(j['backdropUrl']),
    slug: asStringOrNull(j['slug']),
    episodeTitle: asStringOrNull(j['episodeTitle']),
    seasonNumber: asIntOrNull(j['seasonNumber']),
    episodeNumber: asIntOrNull(j['episodeNumber']),
    positionMs: asInt(j['positionMs']),
    durationMs: asInt(j['durationMs']),
    lastWatchedTime: asInt(j['lastWatchedTime']),
  );

  final String contentId, contentType, title;
  final String? posterUrl, backdropUrl, slug, episodeTitle;
  final int? seasonNumber, episodeNumber;
  final int positionMs, durationMs, lastWatchedTime;

  Json toJson() => withoutNulls({
    'contentId': contentId,
    'contentType': contentType,
    'title': title,
    'posterUrl': posterUrl,
    'backdropUrl': backdropUrl,
    'slug': slug,
    'episodeTitle': episodeTitle,
    'seasonNumber': seasonNumber,
    'episodeNumber': episodeNumber,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'lastWatchedTime': lastWatchedTime,
  });

  WatchHistoryItem withProgress(int positionMs, int durationMs, int now) => WatchHistoryItem(
    contentId: contentId, contentType: contentType, title: title,
    posterUrl: posterUrl, backdropUrl: backdropUrl, slug: slug,
    episodeTitle: episodeTitle, seasonNumber: seasonNumber,
    episodeNumber: episodeNumber, positionMs: positionMs,
    durationMs: durationMs, lastWatchedTime: now,
  );

  /// Landscape art first; cards are 16:9.
  String get thumbnailUrl {
    final b = tmdbImage(backdropUrl, 'w780');
    return b.isNotEmpty ? b : tmdbImage(posterUrl, 'w342');
  }

  double get progress => durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);

  /// At least 10 s in, and not past 95 %.
  bool get isUnfinished =>
      positionMs >= 10000 && (durationMs <= 0 || positionMs < durationMs * 0.95);
}
