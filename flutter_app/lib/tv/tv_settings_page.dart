import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../core/models/player_appearance.dart';
import '../core/net/dns.dart';
import '../core/store/auth_session_store.dart';
import '../core/store/player_appearance_store.dart';
import '../core/update/update_manager.dart';
import '../features/settings_controller.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/subtitle_overlay.dart';
import 'tv_appearance.dart';
import 'tv_widgets.dart';

class TvSettingsPage extends StatefulWidget {
  const TvSettingsPage({super.key, required this.onOpenAccount});
  final VoidCallback onOpenAccount;

  @override
  State<TvSettingsPage> createState() => _TvSettingsPageState();
}

class _TvSettingsPageState extends State<TvSettingsPage> {
  final _c = SettingsController();
  late final _key = TextEditingController(text: _c.subdlKey);
  bool _showKey = false, _saved = false;

  @override
  void dispose() {
    _c.dispose();
    _key.dispose();
    super.dispose();
  }

  void _saveAll() {
    _c.saveSubdl();
    _c.saveDns();
    // An empty custom key is refused; its message is shown in that section.
    setState(() => _saved = _c.subdlResult?.ok ?? true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) {
      final s = S.current;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.settings, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          Text(s.settingsDescTv,
            style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
          const SizedBox(height: 20),
          _account(s),
          _subdl(s),
          _appearance(s),
          _dns(s),
          if (UpdateManager.instance.isSupported) const _TvUpdate(),
          Row(spacing: 14, children: [
            TvButton(
              label: s.saveAllSettings, icon: Icons.save,
              style: TvButtonStyle.primary, onPressed: _saveAll),
            if (_saved) Flexible(child: TvStatus(s.settingsSavedSuccess, ok: true)),
          ]),
          const SizedBox(height: 16),
          Text(s.aboutIdlixVersionFormat(AppInfo.version),
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
        ]));
    });

  Widget _outcome(Outcome? o) =>
      o == null ? const SizedBox.shrink() : TvStatus(o.text, ok: o.ok);

  Widget _account(S s) => ValueListenableBuilder(
    valueListenable: AuthSessionStore.instance,
    builder: (_, user, _) => TvPanel(
      title: s.accountHeader,
      detail: user == null ? s.accountGuestTitle : s.accountSignedInAs(user.effectiveName),
      icon: Icons.person,
      children: [
        TvButton(
          label: user == null ? s.accountSignInBtn : s.accountManageBtn,
          onPressed: widget.onOpenAccount),
      ]));

  Widget _subdl(S s) => TvPanel(
    title: s.subdlApiHeaderTv, detail: s.subdlApiDesc, icon: Icons.subtitles,
    children: [
      Wrap(spacing: 10, runSpacing: 10, children: [
        TvButton(
          label: s.subdlModeDefault, selected: _c.useDefaultKey,
          onPressed: () => _c.selectKeyMode(useDefault: true)),
        TvButton(
          label: s.subdlModeCustom, selected: !_c.useDefaultKey,
          onPressed: () => _c.selectKeyMode(useDefault: false)),
      ]),
      if (_c.useDefaultKey)
        Text(s.subdlDefaultHiddenInfo,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted))
      else
        Row(spacing: 10, children: [
          Expanded(
            child: TvTextField(
              controller: _key, hint: s.apiKeyLabel, icon: Icons.key,
              obscure: !_showKey, onChanged: _c.setSubdlKey)),
          TvButton(
            label: _showKey ? s.hideApiKeyTv : s.showApiKeyTv,
            onPressed: () => setState(() => _showKey = !_showKey)),
        ]),
      _outcome(_c.subdlResult),
      TvButton(
        label: _c.testingSubdl
            ? s.subdlTesting
            : _c.useDefaultKey
            ? s.subdlTestConnection
            : s.testKey,
        icon: Icons.wifi_tethering, onPressed: _c.testingSubdl ? null : _c.testSubdl),
    ]);

  Widget _appearance(S s) => TvPanel(
    title: s.playerAppearanceHeader, detail: s.playerAppearanceDesc, icon: Icons.palette,
    children: [
      ValueListenableBuilder(
        valueListenable: PlayerAppearanceStore.instance,
        builder: (context, a, _) {
          final standard = a.posX == PlayerAppearance.defaultPosX &&
              a.posY == PlayerAppearance.defaultPosY;
          return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 18, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 300, height: 169,
                color: Color(a.backgroundColor),
                child: SubtitleOverlay(cues: SubtitleOverlay.sample, appearance: a))),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(s.subtitlePosition,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  Text(
                    standard
                        ? s.positionSummaryDefault
                        : s.positionSummaryCustom((a.posX * 100).round(), (a.posY * 100).round()),
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  TvButton(
                    label: s.adjustSubtitlePosition, icon: Icons.open_with,
                    onPressed: () => Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(builder: (_) => const TvPositionEditorPage()))),
                ])),
          ]);
        }),
      const TvAppearanceControls(),
    ]);

  Widget _dns(S s) => TvPanel(
    title: s.dohHeader, detail: s.dohDescTv, icon: Icons.dns,
    children: [
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final p in DnsProvider.values)
          TvButton(
            label: dnsTitle(p, tv: true), selected: _c.dnsProvider == p,
            onPressed: () => _c.selectDns(p)),
      ]),
      Text(dnsDescription(_c.dnsProvider),
        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      _outcome(_c.dnsResult),
      Wrap(spacing: 10, children: [
        TvButton(
          label: s.testDns, icon: Icons.wifi_tethering,
          onPressed: _c.testingDns ? null : _c.testDns),
        TvButton(label: s.resetDefaultDns, icon: Icons.refresh, onPressed: _c.resetDns),
      ]),
    ]);
}

class _TvUpdate extends StatelessWidget {
  const _TvUpdate();

  @override
  Widget build(BuildContext context) {
    final m = UpdateManager.instance;
    void check() => m.check(AppInfo.platform, AppInfo.version);
    return ValueListenableBuilder(
      valueListenable: m,
      builder: (context, state, _) {
        final s = S.current;
        final busy = state is UpdateChecking || state is UpdateDownloading;
        return TvPanel(
          title: s.updateSectionHeader, detail: s.updateSectionDesc, icon: Icons.system_update,
          children: [
            Text(s.updateCurrentVersion(AppInfo.version), style: const TextStyle(fontSize: 12)),
            ...switch (state) {
              UpdateDownloading(:final version, :final percent) => [
                Text(s.updateDownloadingProgress(version, percent),
                  style: const TextStyle(fontSize: 12)),
                LinearProgressIndicator(
                  value: percent / 100, color: AppColors.red, backgroundColor: AppColors.tvGray),
              ],
              UpdateReady(:final version) => [TvStatus(s.updateReadyStatus(version), ok: true)],
              UpToDate(:final version) => [TvStatus(s.updateUpToDate(version), ok: true)],
              UpdateFailed() => [TvStatus(updateErrorText(state), ok: false)],
              _ => const <Widget>[],
            },
            // One row for every state, so the focused button stays in place.
            Row(spacing: 10, children: [
              TvButton(
                label: state is UpdateChecking
                    ? s.updateChecking
                    : state is UpdateReady
                    ? s.updateRecheckBtn
                    : s.updateCheckBtn,
                icon: Icons.refresh, onPressed: busy ? null : check),
              if (state is UpdateReady)
                TvButton(
                  label: s.updateInstallBtn(state.version),
                  style: TvButtonStyle.primary, onPressed: m.install),
            ]),
          ]);
      });
  }
}
