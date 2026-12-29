import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/models/watch_history_item.dart';
import '../core/repository/idlix_repository.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';
import 'site_home.dart';

/// What the top of the TV's home screens says about a title or a tile.
class Spotlight {
  const Spotlight({
    required this.title, this.slug = '', this.series = false, this.note,
    this.imageUrl = '', this.logoUrl = '', this.overview, this.rating, this.quality,
    this.facts = const [],
  });

  factory Spotlight.title(MediaItem m) => Spotlight(
    title: m.title, slug: m.slug, series: m.isSeries,
    note: m.episode == null ? null : m.badge,
    imageUrl: m.backdropUrl, logoUrl: m.logoUrl, overview: m.overview.orNull,
    rating: _rating(m.voteAverage), quality: m.quality.orNull,
    facts: _facts(m.year, m.numberOfSeasons, m.runtime, m.genres));

  factory Spotlight.history(WatchHistoryItem i) => Spotlight(
    title: i.title, slug: i.slug ?? '', series: isSeriesType(i.contentType),
    note: [
      ?i.episodeTitle.orNull,
      if (i.durationMs > i.positionMs) S.current.remainingMinutes(i.minutesLeft),
    ].join(' • ').orNull,
    imageUrl: tmdbImage(i.backdropUrl, 'w1280'));

  factory Spotlight.tile(HomeTile t) => Spotlight(
    title: t.listing.title, imageUrl: t.imageUrl?.replaceFirst('/w500/', '/w1280/') ?? '');

  factory Spotlight._movie(MovieDetail d) => Spotlight(
    title: d.title, imageUrl: d.backdropUrl, logoUrl: d.logoUrl, overview: d.overview.orNull,
    rating: _rating(d.voteAverage), quality: d.quality.orNull,
    facts: _facts(_year(d.releaseDate), null, d.runtime, d.genres));

  factory Spotlight._series(SeriesDetail d) => Spotlight(
    title: d.title, imageUrl: d.backdropUrl, logoUrl: d.logoUrl, overview: d.overview.orNull,
    rating: _rating(d.voteAverage),
    facts: _facts(_year(d.firstAirDate), d.numberOfSeasons, null, d.genres));

  final String title, slug, imageUrl, logoUrl;
  final bool series;

  /// Which episode this is, or how much of it is left.
  final String? note;
  final String? overview, rating, quality;
  final List<String> facts;

  String get _key => '$series/$slug';
  bool get _complete => slug.isEmpty || overview != null && imageUrl.isNotEmpty;

  Spotlight _filledFrom(Spotlight d) => Spotlight(
    title: title, slug: slug, series: series, note: note,
    imageUrl: imageUrl.orNull ?? d.imageUrl, logoUrl: logoUrl.orNull ?? d.logoUrl,
    overview: overview ?? d.overview, rating: rating ?? d.rating, quality: quality ?? d.quality,
    facts: d.facts.isEmpty ? facts : d.facts);

  static String? _rating(String? vote) =>
      (double.tryParse(vote ?? '') ?? 0) > 0 ? formatRating(vote) : null;

  static String _year(String? date) => (date?.length ?? 0) >= 4 ? date!.substring(0, 4) : '';

  static List<String> _facts(String year, int? seasons, int? minutes, List<Genre> genres) => [
    if (year.isNotEmpty) year,
    if ((seasons ?? 0) > 0) S.current.seasonCount(seasons!),
    if ((minutes ?? 0) > 0) S.current.minutes(minutes!),
    if (genres.isNotEmpty) genres.take(3).map((g) => g.name).join(', '),
  ];
}

/// Follows the viewer from title to title. Most lists leave out the description,
/// so it is looked up, but only for a title that the viewer rests on.
class SpotlightFeed extends ValueNotifier<Spotlight?> {
  SpotlightFeed({IdlixRepository? repository, this._rest = rest})
    : _repo = repository ?? IdlixRepository.instance, super(null);

  final IdlixRepository _repo;
  final Duration _rest;
  static const rest = Duration(milliseconds: 300);
  static const _patience = Duration(milliseconds: 700);

  final _details = <String, Spotlight>{};
  Timer? _timer;
  int _generation = 0;

  void show(Spotlight next) {
    _timer?.cancel();
    final generation = ++_generation;
    _timer = Timer(_rest, () => _reveal(next, generation));
  }

  void clear() {
    _timer?.cancel();
    _generation++;
    value = null;
  }

  Future<void> _reveal(Spotlight next, int generation) async {
    final known = _details[next._key];
    if (next._complete || known != null) {
      value = known == null ? next : next._filledFrom(known);
      return;
    }
    final lookup = _lookUp(next);
    // Everything appears at once, unless the website is slow.
    final soon = await lookup.timeout(_patience, onTimeout: () => null);
    if (generation != _generation) return;
    value = soon == null ? next : next._filledFrom(soon);
    if (soon != null) return;
    final late = await lookup;
    if (generation == _generation && late != null) value = next._filledFrom(late);
  }

  Future<Spotlight?> _lookUp(Spotlight s) async {
    final found = s.series
        ? switch (await _repo.seriesDetail(s.slug)) {
            null => null, final d => Spotlight._series(d),
          }
        : switch (await _repo.movieDetail(s.slug)) {
            null => null, final d => Spotlight._movie(d),
          };
    if (found != null) _details[s._key] = found;
    return found;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _generation++;
    super.dispose();
  }
}
