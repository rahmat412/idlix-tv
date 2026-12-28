import 'dart:math' as math;

import '../util/json.dart';
import '../util/text.dart';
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
    this.synced = false,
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
    synced: asBool(j['synced']),
  );

  /// An entry of the account's history. Its times are in seconds.
  factory WatchHistoryItem.fromServer(Json j) {
    final type = asString(j['contentType'], 'movie');
    final series = asMap(j['series']);
    final season = asIntOrNull(asMap(j['season'])?['seasonNumber']);
    final episode = asIntOrNull(j['episodeNumber']);
    final isEpisode = type == 'episode';
    final name = asStringOrNull(j['title']).orNull ?? asString(j['name']);
    return WatchHistoryItem(
      contentId: asString(j['id']),
      contentType: type,
      title: isEpisode ? asStringOrNull(series?['title']).orNull ?? name : name,
      posterUrl: asStringOrNull((isEpisode ? series : j)?['posterPath']),
      backdropUrl: isEpisode
          ? asStringOrNull(j['stillPath']).orNull ?? asStringOrNull(series?['backdropPath'])
          : asStringOrNull(j['backdropPath']),
      slug: asStringOrNull((isEpisode ? series : j)?['slug']),
      episodeTitle: isEpisode ? 'S${season ?? 1}E${episode ?? 1}: $name' : null,
      seasonNumber: isEpisode ? season : null,
      episodeNumber: isEpisode ? episode : null,
      positionMs: asInt(j['progress']) * 1000,
      durationMs: asInt(j['duration']) * 1000,
      synced: true,
    );
  }

  final String contentId, contentType, title;
  final String? posterUrl, backdropUrl, slug, episodeTitle;
  final int? seasonNumber, episodeNumber;
  final int positionMs, durationMs, lastWatchedTime;

  /// The account has this position. Always false for a guest.
  final bool synced;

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
    'synced': synced ? true : null,
  });

  WatchHistoryItem withProgress(
    int positionMs, int durationMs, int now, {bool synced = false}) => WatchHistoryItem(
    contentId: contentId, contentType: contentType, title: title,
    posterUrl: posterUrl, backdropUrl: backdropUrl, slug: slug,
    episodeTitle: episodeTitle, seasonNumber: seasonNumber,
    episodeNumber: episodeNumber, positionMs: positionMs,
    durationMs: durationMs, lastWatchedTime: now, synced: synced,
  );

  WatchHistoryItem get asSynced =>
      withProgress(positionMs, durationMs, lastWatchedTime, synced: true);

  /// Landscape art first; cards are 16:9.
  String get thumbnailUrl {
    final b = tmdbImage(backdropUrl, 'w780');
    return b.isNotEmpty ? b : tmdbImage(posterUrl, 'w342');
  }

  double get progress => durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);

  int get minutesLeft => math.max(1, (durationMs - positionMs) ~/ 60000);

  /// In the last minute, or for a short video in the last tenth. This and
  /// [isUnfinished] are the website's rules, so that both list the same titles.
  bool get isFinished =>
      durationMs > 0 && positionMs >= math.max(durationMs - 60000, durationMs * 0.9);

  /// At least 30 s in, and not finished.
  bool get isUnfinished => positionMs >= 30000 && !isFinished;
}
