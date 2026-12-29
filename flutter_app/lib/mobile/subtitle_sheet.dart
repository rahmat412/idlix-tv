import 'package:material_ui/material_ui.dart';

import '../core/models/playback.dart';
import '../core/models/subdl.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';
import '../playback/playback_session.dart';
import '../ui/app_colors.dart';
import 'appearance_controls.dart';
import 'player_sheets.dart';

Future<void> showSubtitleSheet(
  BuildContext context, PlaybackSession session, VoidCallback onEditPosition) {
  session.subdl.ensureSearched();
  return showPlayerPanel(context, (_) => _SubtitleSheet(session, onEditPosition));
}

String subtitleLabel(SubtitleTrack t) => t.label.orNull ??
    (t.lang.toLowerCase() == 'id' ? S.current.indonesian : t.lang.toUpperCase());

class _SubtitleSheet extends StatefulWidget {
  const _SubtitleSheet(this.session, this.onEditPosition);
  final PlaybackSession session;
  final VoidCallback onEditPosition;

  @override
  State<_SubtitleSheet> createState() => _SubtitleSheetState();
}

class _SubtitleSheetState extends State<_SubtitleSheet> {
  bool _manual = false;
  PlaybackSession get _session => widget.session;
  SubdlSearch get _subdl => _session.subdl;

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return DefaultTabController(
      length: 2,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TabBar(
          indicatorColor: AppColors.red,
          labelColor: AppColors.red,
          unselectedLabelColor: AppColors.textMuted,
          labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          dividerColor: Colors.white10,
          tabs: [
            Tab(text: s.audioAndSubtitles),
            Tab(text: s.playerAppearanceHeader),
          ],
        ),
        Flexible(
          child: SizedBox(
            height: 460,
            child: TabBarView(children: [
              ListenableBuilder(
                listenable: _session,
                builder: (_, _) => _manual
                    ? _ManualSearch(_subdl, onClose: () => setState(() => _manual = false))
                    : _tracks(),
              ),
              ListView(padding: const EdgeInsets.all(20), children: [
                const AppearanceControls(showBackground: false),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onEditPosition();
                  },
                  icon: const Icon(Icons.open_with, size: 18),
                  label: Text(s.adjustPositionOnVideo)),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _tracks() {
    final s = S.current;
    final active = _session.activeSubtitle;
    final failure = _subdl.failure;
    return ListView(padding: const EdgeInsets.only(bottom: 20), children: [
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        activeTrackColor: AppColors.red,
        title: Text(active != null ? s.subtitleOn : s.subtitleOff,
          style: TextStyle(
            fontSize: 13, color: active != null ? AppColors.red : AppColors.textMuted)),
        value: active != null,
        onChanged: (_) => _session.toggleSubtitle(),
      ),
      const Divider(height: 1, color: Colors.white10),
      _Option(
        title: s.subtitlesOff,
        selected: active == null,
        onTap: () => _session.selectSubtitle(null)),
      if (_session.stream?.subtitles.isNotEmpty ?? false) SheetHeader(s.defaultSubtitle),
      for (final t in _session.stream?.subtitles ?? const <SubtitleTrack>[])
        _Option(
          title: subtitleLabel(t),
          detail: t.lang.toLowerCase() == 'id' ? s.indonesian : t.lang,
          selected: active?.path == t.path,
          onTap: () => _session.selectSubtitle(t)),
      Row(children: [
        Expanded(child: SheetHeader(s.subdlSubtitlesHeader)),
        IconButton(
          tooltip: s.subdlManualSearch,
          onPressed: () => setState(() => _manual = true),
          icon: const Icon(Icons.edit, size: 18)),
        IconButton(
          tooltip: s.retry,
          onPressed: _subdl.searching ? null : _subdl.searchCurrent,
          icon: const Icon(Icons.refresh, size: 18)),
        const SizedBox(width: 12),
      ]),
      if (_subdl.activeQuery?.filmName != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(s.subdlResultsFor([
            _subdl.activeQuery!.filmName!,
            if (_subdl.activeQuery!.year != null) '(${_subdl.activeQuery!.year})',
          ].join(' ')), style: const TextStyle(fontSize: 11, color: AppColors.textDim))),
      if (_subdl.searching || _subdl.downloading)
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 12, children: [
            const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.red)),
            Text(s.searchingSubdl,
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ]))
      else if (failure != null)
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: const Icon(Icons.warning_amber, color: AppColors.red),
          title: Text(_subdl.errorText(failure),
            style: const TextStyle(fontSize: 12, color: AppColors.red)))
      else if (_subdl.candidates.isNotEmpty) ...[
        SheetHeader(s.subdlPickTitle),
        for (final c in _subdl.candidates)
          _Option(
            title: c.name ?? '-',
            detail: [c.type, c.year].nonNulls.join(' • '),
            onTap: () => _subdl.selectCandidate(c)),
      ] else if (_subdl.results.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Text(s.noSubdlFound,
              style: const TextStyle(fontSize: 13, color: AppColors.textDim)),
            TextButton.icon(
              onPressed: () => setState(() => _manual = true),
              icon: const Icon(Icons.edit, size: 14, color: AppColors.red),
              label: Text(s.subdlTypeTitleBtn, style: const TextStyle(color: AppColors.red))),
          ])),
      for (final sub in _subdl.results)
        _Option(
          title: subdlTitle(sub),
          detail: '${sub.language ?? sub.lang ?? 'ID'} • ${sub.author.orNull ?? 'SubDL'}',
          trailing: Icons.download,
          onTap: () async {
            final messenger = ScaffoldMessenger.maybeOf(context);
            final navigator = Navigator.of(context);
            if (await _subdl.select(sub)) {
              if (mounted) navigator.pop();
            } else {
              messenger?.showSnackBar(SnackBar(content: Text(s.subdlErrorNetwork)));
            }
          }),
    ]);
  }
}

String subdlTitle(SubdlSubtitle s) => s.releaseName.orNull ?? s.name.orNull ?? 'Subtitle';

class _Option extends StatelessWidget {
  const _Option({
    required this.title, required this.onTap, this.detail, this.selected = false, this.trailing,
  });
  final String title;
  final String? detail;
  final bool selected;
  final IconData? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        color: selected ? AppColors.red : AppColors.text)),
    subtitle: detail.isBlank
        ? null
        : Text(detail!, style: const TextStyle(fontSize: 11, color: AppColors.textDim)),
    trailing: selected
        ? const Icon(Icons.check, color: AppColors.red, size: 18)
        : trailing == null
        ? null
        : Icon(trailing, color: AppColors.textDim, size: 18),
    selected: selected,
    onTap: onTap,
  );
}

class _ManualSearch extends StatefulWidget {
  const _ManualSearch(this.subdl, {required this.onClose});
  final SubdlSearch subdl;
  final VoidCallback onClose;

  @override
  State<_ManualSearch> createState() => _ManualSearchState();
}

class _ManualSearchState extends State<_ManualSearch> {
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

  Widget _number(TextEditingController c, String label) => Expanded(
    child: TextField(
      controller: c,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label)));

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
      Row(children: [
        IconButton(
          tooltip: s.backToList, onPressed: widget.onClose, icon: const Icon(Icons.arrow_back)),
        Text(s.subdlManualSearch,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 8),
      TextField(
        controller: _title,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(labelText: s.subdlTitleLabel)),
      const SizedBox(height: 12),
      Row(spacing: 8, children: [
        _number(_year, s.subdlYearLabel),
        if (widget.subdl.isEpisode) ...[
          _number(_season, s.subdlSeasonLabel),
          _number(_episode, s.subdlEpisodeLabel),
        ],
      ]),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _submit,
        icon: const Icon(Icons.search, size: 18),
        label: Text(s.subdlSearchAction)),
      if (widget.subdl.override != null)
        TextButton.icon(
          onPressed: () {
            widget.subdl.restoreOriginal();
            widget.onClose();
          },
          icon: const Icon(Icons.restore, size: 16),
          label: Text(s.subdlRestoreOriginal)),
    ]);
  }
}
