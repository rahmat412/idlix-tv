import 'package:material_ui/material_ui.dart';

import '../core/models/playback.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';
import '../mobile/subtitle_sheet.dart' show subdlTitle, subtitleLabel;
import '../playback/playback_session.dart';
import '../ui/app_colors.dart';
import 'tv_appearance.dart';
import 'tv_widgets.dart';

/// Panel on the right side of the player.
class TvSidePanel extends StatelessWidget {
  const TvSidePanel({super.key, required this.width, required this.child});
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      width: width,
      height: double.infinity,
      color: const Color(0xF2141414),
      padding: const EdgeInsets.all(20),
      // Its own scope: the arrows cannot wander back to the player.
      child: FocusScope(child: child)));
}

enum _View { tracks, manual, appearance }

class TvSubtitlePanel extends StatefulWidget {
  const TvSubtitlePanel({
    super.key, required this.session, required this.onClose, required this.onEditPosition,
  });
  final PlaybackSession session;
  final VoidCallback onClose, onEditPosition;

  @override
  State<TvSubtitlePanel> createState() => TvSubtitlePanelState();
}

class TvSubtitlePanelState extends State<TvSubtitlePanel> {
  _View _view = _View.tracks;
  bool _downloadFailed = false;
  PlaybackSession get _session => widget.session;
  SubdlSearch get _subdl => _session.subdl;

  /// Leaves a sub-view; false when already at the track list.
  bool back() {
    if (_view == _View.tracks) return false;
    setState(() => _view = _View.tracks);
    return true;
  }

  @override
  Widget build(BuildContext context) => TvSidePanel(
    width: 400,
    child: ListenableBuilder(
      listenable: _session,
      builder: (context, _) => FocusScope(
        // A new scope per view, so that each view's autofocus applies.
        key: ValueKey(_view),
        child: SingleChildScrollView(
          child: switch (_view) {
            _View.tracks => _tracks(),
            _View.manual => _TvManualSearch(_subdl, onClose: back),
            _View.appearance => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                TvButton(
                  label: S.current.backToList, icon: Icons.arrow_back,
                  style: TvButtonStyle.ghost, onPressed: back),
                TvButton(
                  label: S.current.adjustPositionOnVideo, icon: Icons.tune, autofocus: true,
                  style: TvButtonStyle.primary, onPressed: widget.onEditPosition),
                const TvAppearanceControls(),
              ]),
          }))));

  Widget _heading(String text) => Text(text,
    style: const TextStyle(
      fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textMuted));

  Widget _tracks() {
    final s = S.current;
    final active = _session.activeSubtitle;
    final failure = _subdl.failure;
    final busy = _subdl.searching || _subdl.downloading;
    final query = _subdl.activeQuery;
    void manual() => setState(() => _view = _View.manual);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
      Row(children: [
        Expanded(
          child: Text(s.audioAndSubtitles,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        TvButton(
          label: s.subtitleAppearanceShortcut, icon: Icons.palette, compact: true,
          onPressed: () => setState(() => _view = _View.appearance)),
      ]),
      _Option(
        title: s.subtitlesOff, selected: active == null, autofocus: true,
        onPressed: () {
          _session.selectSubtitle(null);
          widget.onClose();
        }),
      if (_session.stream?.subtitles.isNotEmpty ?? false) _heading(s.defaultSubtitle),
      for (final t in _session.stream?.subtitles ?? const <SubtitleTrack>[])
        _Option(
          key: ValueKey(t.path),
          title: subtitleLabel(t), badge: t.lang.toUpperCase(), selected: active?.path == t.path,
          onPressed: () {
            _session.selectSubtitle(t);
            widget.onClose();
          }),
      const SizedBox(height: 4),
      Row(spacing: 4, children: [
        Expanded(child: _heading(s.subdlSubtitlesHeader)),
        TvButton(
          label: s.subdlManualSearch, icon: Icons.edit, compact: true, onPressed: manual),
        TvButton(
          label: s.retry, icon: Icons.refresh, compact: true, iconOnly: true,
          onPressed: busy ? null : _subdl.searchCurrent),
      ]),
      if (query?.filmName != null)
        Text(
          s.subdlResultsFor([
            query!.filmName!, if (query.year != null) '(${query.year})',
          ].join(' ')),
          style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
      if (_downloadFailed) TvStatus(s.subdlErrorNetwork, ok: false),
      if (busy)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(s.searchingSubdl,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted)))
      else if (failure != null)
        TvStatus(_subdl.errorText(failure), ok: false)
      else if (_subdl.candidates.isNotEmpty && _subdl.results.isEmpty) ...[
        _heading(s.subdlPickTitle),
        for (final c in _subdl.candidates)
          _Option(
            title: [c.name ?? '-', if (c.year != null) '(${c.year})'].join(' '),
            badge: (c.type ?? 'movie').toUpperCase(),
            onPressed: () => _subdl.selectCandidate(c)),
      ] else if (_subdl.results.isEmpty) ...[
        Text(s.subdlNotFoundHint(query?.filmName ?? ''),
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        TvButton(
          label: s.subdlTypeTitleBtn, icon: Icons.edit,
          style: TvButtonStyle.primary, onPressed: manual),
      ],
      for (final sub in _subdl.results)
        _Option(
          title: subdlTitle(sub),
          detail: sub.author.isBlank ? null : 'by ${sub.author}',
          badge: (sub.language ?? 'ID').toUpperCase(),
          onPressed: () async {
            setState(() => _downloadFailed = false);
            final ok = await _subdl.select(sub);
            if (!mounted) return;
            ok ? widget.onClose() : setState(() => _downloadFailed = true);
          }),
    ]);
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key, required this.title, required this.onPressed, this.detail, this.badge,
    this.selected = false, this.autofocus = false,
  });
  final String title;
  final String? detail, badge;
  final bool selected, autofocus;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TvCard(
    onPressed: onPressed,
    selected: selected,
    autofocus: autofocus,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(spacing: 10, children: [
        if (badge.isNotBlank)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: badge == 'ID' ? AppColors.red : const Color(0x66FFFFFF),
              borderRadius: BorderRadius.circular(4)),
            child: Text(badge!,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12)),
            if (detail != null)
              Text(detail!, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
          ])),
        if (selected) const Icon(Icons.check, size: 18, color: AppColors.red),
      ])));
}

class _TvManualSearch extends StatefulWidget {
  const _TvManualSearch(this.subdl, {required this.onClose});
  final SubdlSearch subdl;
  final VoidCallback onClose;

  @override
  State<_TvManualSearch> createState() => _TvManualSearchState();
}

class _TvManualSearchState extends State<_TvManualSearch> {
  late final _form = widget.subdl.initialForm;
  late final _title = TextEditingController(text: _form.title);
  late final _year = TextEditingController(text: _form.year);
  late final _season = TextEditingController(text: _form.season);
  late final _episode = TextEditingController(text: _form.episode);

  @override
  void dispose() {
    for (final c in [_title, _year, _season, _episode]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (_title.text.trim().length < 2) return;
    widget.subdl.searchManual(SubdlForm(
      title: _title.text, year: _year.text, season: _season.text, episode: _episode.text));
    widget.onClose();
  }

  Widget _field(TextEditingController c, String label, {bool number = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [
      Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
      TvTextField(
        controller: c, hint: label, autofocus: c == _title,
        keyboardType: number ? TextInputType.number : null,
        onSubmitted: (_) => _submit()),
    ]);

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      Text(s.subdlManualSearch,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      if (widget.subdl.override != null) TvStatus(s.subdlUsingOverride, ok: true),
      _field(_title, s.subdlTitleLabel),
      _field(_year, s.subdlYearLabel, number: true),
      if (widget.subdl.isEpisode)
        Row(spacing: 10, children: [
          Expanded(child: _field(_season, s.subdlSeasonLabel, number: true)),
          Expanded(child: _field(_episode, s.subdlEpisodeLabel, number: true)),
        ]),
      TvButton(
        label: s.subdlSearchAction, icon: Icons.search,
        style: TvButtonStyle.primary, onPressed: _submit),
      if (widget.subdl.override != null)
        TvButton(
          label: s.subdlRestoreOriginal, icon: Icons.restore,
          onPressed: () {
            widget.subdl.restoreOriginal();
            widget.onClose();
          }),
      TvButton(label: s.cancel, onPressed: widget.onClose),
    ]);
  }
}
