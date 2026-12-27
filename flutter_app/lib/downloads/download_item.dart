import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/models/catalog.dart';
import '../core/models/playback.dart';
import '../core/util/json.dart';
import '../core/util/text.dart';

enum DownloadStatus { queued, resolving, downloading, paused, completed, failed }

class DownloadItem {
  const DownloadItem({
    required this.contentId,
    required this.contentType,
    required this.slug,
    required this.title,
    this.seriesTitle,
    this.episodeTitle,
    this.seasonNumber,
    this.episodeNumber,
    this.overview,
    this.year,
    this.rating,
    this.runtimeMin,
    this.posterUrl,
    this.backdropUrl,
    this.localPosterPath,
    this.localPlaylistPath,
    this.localSubtitles = const [],
    this.qualityLabel = 'HD',
    this.durationSec = 0,
    this.status = DownloadStatus.queued,
    this.progressPercent = 0,
    this.downloadedSegments = 0,
    this.totalSegments = 0,
    this.downloadedBytes = 0,
    this.errorMessage,
    this.createdAt = 0,
    this.completedAt,
  });

  factory DownloadItem.fromJson(Json j) => DownloadItem(
    contentId: asString(j['contentId']),
    contentType: asString(j['contentType'], 'movie'),
    slug: asString(j['slug']),
    title: asString(j['title']),
    seriesTitle: asStringOrNull(j['seriesTitle']),
    episodeTitle: asStringOrNull(j['episodeTitle']),
    seasonNumber: asIntOrNull(j['seasonNumber']),
    episodeNumber: asIntOrNull(j['episodeNumber']),
    overview: asStringOrNull(j['overview']),
    year: asStringOrNull(j['year']),
    rating: asStringOrNull(j['rating']),
    runtimeMin: asIntOrNull(j['runtimeMin']),
    posterUrl: asStringOrNull(j['posterUrl']),
    backdropUrl: asStringOrNull(j['backdropUrl']),
    localPosterPath: asStringOrNull(j['localPosterPath']),
    localPlaylistPath: asStringOrNull(j['localPlaylistPath']),
    localSubtitles: asList(j['localSubtitles'], SubtitleTrack.fromJson),
    qualityLabel: asString(j['qualityLabel'], 'HD'),
    durationSec: asInt(j['durationSec']),
    status: DownloadStatus.values.asNameMap()[j['status']] ?? DownloadStatus.failed,
    progressPercent: asInt(j['progressPercent']),
    downloadedSegments: asInt(j['downloadedSegments']),
    totalSegments: asInt(j['totalSegments']),
    downloadedBytes: asInt(j['downloadedBytes']),
    errorMessage: asStringOrNull(j['errorMessage']),
    createdAt: asInt(j['createdAt']),
    completedAt: asIntOrNull(j['completedAt']),
  );

  /// Local paths are stored relative to this directory because iOS moves the
  /// app container between updates. Set once at startup.
  static String root = '';

  final String contentId, contentType, slug, title, qualityLabel;
  final String? seriesTitle, episodeTitle, overview, year, rating;
  final String? posterUrl, backdropUrl, localPosterPath, localPlaylistPath, errorMessage;
  final int? seasonNumber, episodeNumber, runtimeMin, completedAt;
  final List<SubtitleTrack> localSubtitles;
  final int durationSec, progressPercent, downloadedSegments, totalSegments;
  final int downloadedBytes, createdAt;
  final DownloadStatus status;

  static const _keep = Object();

  DownloadItem copyWith({
    String? localPosterPath,
    String? localPlaylistPath,
    List<SubtitleTrack>? localSubtitles,
    String? qualityLabel,
    int? durationSec,
    DownloadStatus? status,
    int? progressPercent,
    int? downloadedSegments,
    int? totalSegments,
    int? downloadedBytes,
    Object? errorMessage = _keep,
    int? completedAt,
  }) => DownloadItem(
    contentId: contentId, contentType: contentType, slug: slug, title: title,
    seriesTitle: seriesTitle, episodeTitle: episodeTitle,
    seasonNumber: seasonNumber, episodeNumber: episodeNumber,
    overview: overview, year: year, rating: rating, runtimeMin: runtimeMin,
    posterUrl: posterUrl, backdropUrl: backdropUrl,
    localPosterPath: localPosterPath ?? this.localPosterPath,
    localPlaylistPath: localPlaylistPath ?? this.localPlaylistPath,
    localSubtitles: localSubtitles ?? this.localSubtitles,
    qualityLabel: qualityLabel ?? this.qualityLabel,
    durationSec: durationSec ?? this.durationSec,
    status: status ?? this.status,
    progressPercent: progressPercent ?? this.progressPercent,
    downloadedSegments: downloadedSegments ?? this.downloadedSegments,
    totalSegments: totalSegments ?? this.totalSegments,
    downloadedBytes: downloadedBytes ?? this.downloadedBytes,
    errorMessage: identical(errorMessage, _keep) ? this.errorMessage : errorMessage as String?,
    createdAt: createdAt,
    completedAt: completedAt ?? this.completedAt,
  );

  Json toJson() => withoutNulls({
    'contentId': contentId, 'contentType': contentType, 'slug': slug, 'title': title,
    'seriesTitle': seriesTitle, 'episodeTitle': episodeTitle,
    'seasonNumber': seasonNumber, 'episodeNumber': episodeNumber,
    'overview': overview, 'year': year, 'rating': rating, 'runtimeMin': runtimeMin,
    'posterUrl': posterUrl, 'backdropUrl': backdropUrl,
    'localPosterPath': localPosterPath, 'localPlaylistPath': localPlaylistPath,
    'localSubtitles': [for (final s in localSubtitles) s.toJson()],
    'qualityLabel': qualityLabel, 'durationSec': durationSec, 'status': status.name,
    'progressPercent': progressPercent, 'downloadedSegments': downloadedSegments,
    'totalSegments': totalSegments, 'downloadedBytes': downloadedBytes,
    'errorMessage': errorMessage, 'createdAt': createdAt, 'completedAt': completedAt,
  });

  bool get isActive => const {
    DownloadStatus.queued, DownloadStatus.resolving, DownloadStatus.downloading,
  }.contains(status);

  bool get isPlayableOffline =>
      status == DownloadStatus.completed &&
      localPlaylistPath.isNotBlank &&
      File(p.join(root, localPlaylistPath)).existsSync();

  static String _fileUrl(String path) => Uri.file(p.join(root, path)).toString();

  /// Local poster when cached, remote art otherwise.
  String get posterImage => localPosterPath.isNotBlank
      ? _fileUrl(localPosterPath!)
      : posterUrl.orNull ?? backdropUrl ?? '';

  /// Landscape art for detail pages; falls back to whatever exists offline.
  String get backdropImage =>
      localPosterPath.isNotBlank ? _fileUrl(localPosterPath!) : backdropUrl ?? '';

  ResolvedPlayback toPlayback() => ResolvedPlayback(
    title: title,
    hlsMasterUrl: _fileUrl(localPlaylistPath!),
    subtitles: [
      for (final s in localSubtitles)
        SubtitleTrack(lang: s.lang, label: s.label, path: _fileUrl(s.path)),
    ],
    durationSec: durationSec,
    videoId: contentId,
  );

  Episode toEpisode() {
    final n = episodeNumber ?? 1;
    return Episode(
      id: contentId,
      episodeNumber: n,
      name: episodeTitle?.substringAfter(': ') ?? title.substringAfter(': ', 'Episode $n'),
      overview: overview,
      stillPath: posterImage,
      runtime: runtimeMin,
    );
  }

  String get formattedSize => formatBytes(downloadedBytes);

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(2)} GB';
    return '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB';
  }

  static String folderName(String contentId) =>
      contentId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
}

sealed class CompletedEntry {
  const CompletedEntry();
}

class CompletedFolder extends CompletedEntry {
  const CompletedFolder(this.title, this.items);
  final String title;
  final List<DownloadItem> items;
}

class CompletedSingle extends CompletedEntry {
  const CompletedSingle(this.item);
  final DownloadItem item;
}

/// Episodes of one series share a folder; order of first appearance is kept.
List<CompletedEntry> groupCompleted(List<DownloadItem> completed) {
  final entries = <CompletedEntry>[];
  final folders = <String, List<DownloadItem>>{};
  for (final item in completed) {
    final series = item.seriesTitle.orNull;
    if (item.contentType != 'episode' || series == null) {
      entries.add(CompletedSingle(item));
      continue;
    }
    folders.putIfAbsent(series, () {
      final items = <DownloadItem>[];
      entries.add(CompletedFolder(series, items));
      return items;
    }).add(item);
  }
  const last = 1 << 30;
  for (final items in folders.values) {
    final index = {for (final (i, e) in items.indexed) e.contentId: i};
    items.sort((a, b) {
      final s = (a.seasonNumber ?? last).compareTo(b.seasonNumber ?? last);
      if (s != 0) return s;
      final e = (a.episodeNumber ?? last).compareTo(b.episodeNumber ?? last);
      return e != 0 ? e : index[a.contentId]!.compareTo(index[b.contentId]!);
    });
  }
  return entries;
}

DownloadItem? findPlayableOffline(
  List<DownloadItem> downloads, {
  required String contentId,
  required String contentType,
  String? slug,
  int? seasonNumber,
  int? episodeNumber,
}) =>
    downloads.firstWhereOrNull((d) => d.contentId == contentId && d.isPlayableOffline) ??
    (slug.isBlank
        ? null
        : downloads.firstWhereOrNull((d) =>
              d.contentType == contentType &&
              (d.slug.equalsIgnoreCase(slug) || d.contentId.equalsIgnoreCase(slug)) &&
              (seasonNumber == null || d.seasonNumber == seasonNumber) &&
              (episodeNumber == null || d.episodeNumber == episodeNumber) &&
              d.isPlayableOffline));
