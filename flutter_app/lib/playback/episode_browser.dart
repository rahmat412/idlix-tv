import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/util/text.dart';
import '../downloads/download_store.dart';
import 'playback_session.dart';

/// The seasons and episodes of the series that is playing, online or downloaded.
class EpisodeBrowser extends ChangeNotifier {
  EpisodeBrowser(this._session);
  final PlaybackSession _session;

  String? _slug;
  SeriesDetail? _detail;
  final _loaded = <int, List<Episode>>{};
  int _request = 0;
  bool _disposed = false;

  bool loading = false;
  int? season;
  List<Season> seasons = const [];
  List<Episode> episodes = const [];

  bool get available =>
      (_session.target?.isEpisode ?? false) && _session.target!.slug.isNotBlank;

  bool isCurrent(Episode e) => e.id == _session.target?.contentId;

  String? pictureOf(Episode e) => e.stillUrl.orNull ?? _detail?.backdropUrl;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Saves asking again when the list is opened.
  void remember(String slug, SeriesDetail detail) {
    if (_disposed || loading || slug == _slug && _detail != null) return;
    _slug = slug;
    _detail = detail;
    _loaded.clear();
    seasons = detail.seasons;
  }

  /// Shows the season that is playing.
  Future<void> open() async {
    final target = _session.target;
    if (!available) return;
    final slug = target!.slug!;
    if (slug != _slug) {
      _slug = slug;
      _detail = null;
      _loaded.clear();
    }
    if (_detail == null) {
      final request = _begin();
      seasons = const [];
      final detail = await _session.sources.seriesDetail(slug);
      if (request != _request || _disposed) return;
      _detail = detail;
      seasons = detail?.seasons ?? [
        for (final n in {
          for (final d in DownloadStore.instance.playableEpisodes(slug)) d.seasonNumber ?? 1,
        }) Season(seasonNumber: n),
      ];
    }
    await select(target.season ?? _detail?.defaultSeason?.seasonNumber ??
        seasons.firstOrNull?.seasonNumber ?? 1);
  }

  Future<void> select(int number) async {
    final request = _begin(number);
    final list = _loaded[number] ?? await _load(number);
    if (request != _request || _disposed) return;
    if (list.isNotEmpty) _loaded[number] = list;
    episodes = list;
    loading = false;
    notifyListeners();
  }

  int _begin([int? number]) {
    season = number;
    episodes = const [];
    loading = true;
    notifyListeners();
    return ++_request;
  }

  Future<List<Episode>> _load(int number) async {
    final initial = _detail?.defaultSeason;
    if (initial != null && initial.seasonNumber == number && initial.episodes.isNotEmpty) {
      return initial.episodes;
    }
    final online = _detail == null
        ? null
        : (await _session.sources.episodeDetail(_slug!, number, 1))?.season?.episodes;
    if (online != null && online.isNotEmpty) return online;
    return [
      for (final d in DownloadStore.instance.playableEpisodes(_slug!))
        if ((d.seasonNumber ?? 1) == number) d.toEpisode(),
    ];
  }

  /// Does nothing for the episode that is already playing.
  void play(Episode e) {
    final playing = _session.target;
    if (playing == null || season == null) return;
    if (isCurrent(e) && _session.error == null) return;
    _session.play(PlaybackTarget.episode(
      seriesTitle: _detail?.title.orNull ?? playing.historyTitle ?? playing.title,
      seriesSlug: _slug!, season: season!, episode: e,
      posterUrl: _detail?.posterUrl ?? playing.posterUrl,
      backdropUrl: _detail?.backdropUrl ?? playing.backdropUrl));
  }
}
