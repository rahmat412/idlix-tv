import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../core/net/dns.dart';
import '../core/player/player_helpers.dart';
import '../core/store/auth_session_store.dart';
import '../core/store/player_settings_store.dart';
import '../core/update/update_manager.dart';
import '../features/settings_controller.dart';
import '../l10n/strings.dart';
import '../playback/volume_boost.dart';
import '../ui/app_colors.dart';
import 'account_page.dart';
import 'appearance_controls.dart';
import 'position_editor_layer.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _c = SettingsController();
  late final _key = TextEditingController(text: _c.subdlKey);
  bool _showKey = false;

  @override
  void dispose() {
    _c.dispose();
    _key.dispose();
    super.dispose();
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            for (final card in [
              _account(s),
              _subdl(s),
              AppearanceCard(onEditPosition: () => _push(const PositionEditorPage())),
              const _PlayerCard(),
              _dns(s),
              _storage(s),
              if (UpdateManager.instance.isSupported) const _UpdateCard(),
              SettingsCard(title: s.aboutIdlixHeader, children: [
                Text(s.aboutIdlixVersionFormat(AppInfo.version), style: _detail),
              ]),
            ])
              Padding(padding: const EdgeInsets.only(bottom: 20), child: card),
          ],
        ),
      ),
    );
  }

  Widget _account(S s) => ValueListenableBuilder(
    valueListenable: AuthSessionStore.instance,
    builder: (_, user, _) => Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const Icon(Icons.person),
        title: Text(s.accountHeader,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        subtitle: Text(
          user == null ? s.accountGuestTitle : s.accountSignedInAs(user.effectiveName),
          style: TextStyle(
            fontSize: 12, color: user == null ? AppColors.textDim : AppColors.green)),
        trailing: FilledButton(
          style: user == null
              ? null
              : FilledButton.styleFrom(
                  backgroundColor: AppColors.surfaceVariant, foregroundColor: Colors.white),
          onPressed: () => _push(const AccountPage()),
          child: Text(user == null ? s.accountSignInBtn : s.accountManageBtn,
            style: const TextStyle(fontSize: 12))))));

  Widget _subdl(S s) => SettingsCard(
    title: s.subdlApiHeader,
    detail: s.subdlApiDesc,
    children: [
      Text(_c.activeDefaultKey ? s.subdlActiveDefault : s.subdlActiveCustom,
        style: TextStyle(
          fontSize: 11, color: _c.activeDefaultKey ? AppColors.green : AppColors.textDim)),
      RadioGroup<bool>(
        groupValue: _c.useDefaultKey,
        onChanged: (v) => _c.selectKeyMode(useDefault: v!),
        child: Column(children: [
          _RadioRow(true, s.subdlModeDefault, s.subdlModeDefaultDesc),
          _RadioRow(false, s.subdlModeCustom, s.subdlModeCustomDesc),
        ])),
      if (!_c.useDefaultKey)
        TextField(
          controller: _key,
          obscureText: !_showKey,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: _c.setSubdlKey,
          decoration: InputDecoration(
            labelText: s.apiKeyLabel,
            suffixIcon: IconButton(
              tooltip: _showKey ? s.hideApiKey : s.showApiKey,
              onPressed: () => setState(() => _showKey = !_showKey),
              icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility)))),
      OutcomeText(_c.subdlResult),
      _TestSave(
        testing: _c.testingSubdl,
        testLabel: _c.useDefaultKey ? s.subdlTestConnection : s.testKey,
        saveLabel: _c.useDefaultKey ? s.save : s.saveKey,
        onTest: _c.testSubdl,
        onSave: _c.saveSubdl),
    ]);

  Widget _dns(S s) => SettingsCard(title: s.dohHeader, detail: s.dohDesc, children: [
    RadioGroup<DnsProvider>(
      groupValue: _c.dnsProvider,
      onChanged: (v) => _c.selectDns(v!),
      child: Column(children: [
        for (final p in DnsProvider.values) _RadioRow(p, dnsTitle(p), dnsDescription(p)),
      ])),
    OutcomeText(_c.dnsResult),
    _TestSave(
      testing: _c.testingDns,
      testLabel: s.testDns,
      saveLabel: s.saveDns,
      onTest: _c.testDns,
      onSave: _c.saveDns),
    TextButton.icon(
      onPressed: _c.resetDns,
      icon: const Icon(Icons.refresh, size: 16),
      label: Text(s.resetToDefault, style: const TextStyle(fontSize: 12))),
  ]);

  Widget _storage(S s) => SettingsCard(
    title: s.storageCacheHeader,
    detail: s.storageCacheDesc,
    children: [
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _c.cacheCleared ? null : _c.clearImageCache,
          icon: Icon(_c.cacheCleared ? Icons.check : Icons.cleaning_services_outlined, size: 18),
          label: Text(_c.cacheCleared ? s.cacheCleared : s.clearImageCache))),
    ]);
}

const _detail = TextStyle(fontSize: 12, color: AppColors.textDim);

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.title, this.detail, required this.children});
  final String title;
  final String? detail;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          if (detail != null) Text(detail!, style: _detail),
        ]),
        ...children,
      ])));
}

class OutcomeText extends StatelessWidget {
  const OutcomeText(this.outcome, {super.key});
  final Outcome? outcome;

  @override
  Widget build(BuildContext context) => outcome == null
      ? const SizedBox.shrink()
      : Text(outcome!.text,
          style: TextStyle(
            fontSize: 12, color: outcome!.ok ? AppColors.green : AppColors.red));
}

class _RadioRow<T> extends StatelessWidget {
  const _RadioRow(this.value, this.title, [this.detail]);
  final T value;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => RadioListTile<T>(
    value: value,
    dense: true,
    contentPadding: EdgeInsets.zero,
    activeColor: AppColors.red,
    title: Text(title, style: const TextStyle(fontSize: 14)),
    subtitle: detail == null ? null : Text(detail!, style: _detail.copyWith(fontSize: 11)));
}

class _TestSave extends StatelessWidget {
  const _TestSave({
    required this.testing, required this.testLabel, required this.saveLabel,
    required this.onTest, required this.onSave,
  });
  final bool testing;
  final String testLabel, saveLabel;
  final VoidCallback onTest, onSave;

  @override
  Widget build(BuildContext context) => Row(spacing: 8, children: [
    Expanded(
      child: OutlinedButton(
        onPressed: testing ? null : onTest,
        child: testing
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.red))
            : Text(testLabel, maxLines: 1, overflow: TextOverflow.ellipsis))),
    Expanded(
      child: FilledButton(
        onPressed: onSave,
        child: Text(saveLabel, maxLines: 1, overflow: TextOverflow.ellipsis))),
  ]);
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard();

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    final p = PlayerSettingsStore.instance;
    Widget heading(String t) =>
        Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600));
    Widget toggle(String title, String detail, bool value, ValueChanged<bool> set) =>
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          activeTrackColor: AppColors.red,
          title: Text(title, style: const TextStyle(fontSize: 14)),
          subtitle: Text(detail, style: _detail.copyWith(fontSize: 11)),
          value: value,
          onChanged: set);
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => SettingsCard(
        title: s.playerSettings,
        detail: s.playerSettingsDesc,
        children: [
          heading(s.playbackSpeed),
          RadioGroup<double>(
            groupValue: p.playbackSpeed,
            onChanged: (v) => p.setPlaybackSpeed(v!),
            child: Column(children: [
              for (final v in PlaybackSpeed.presets) _RadioRow(v, PlaybackSpeed.format(v)),
            ])),
          if (VolumeBoost.supported) ...[
            heading(s.volumeBoost),
            RadioGroup<int>(
              groupValue: p.volumeBoost,
              onChanged: (v) => p.setVolumeBoost(v!),
              child: Column(children: [
                for (final v in PlayerSettingsStore.volumeBoostOptions)
                  _RadioRow(v, s.volumeBoostLabel(v)),
              ])),
          ],
          heading(s.autoHideDelay),
          RadioGroup<int>(
            groupValue: p.autoHideDelayMs,
            onChanged: (v) => p.setAutoHideDelayMs(v!),
            child: Column(children: [
              for (final v in PlayerSettingsStore.autoHideOptionsMs)
                _RadioRow(v, s.autoHideSeconds(v ~/ 1000)),
            ])),
          heading(s.doubleTapInterval),
          RadioGroup<int>(
            groupValue: p.doubleTapIntervalSec,
            onChanged: (v) => p.setDoubleTapIntervalSec(v!),
            child: Column(children: [
              for (final v in PlayerSettingsStore.doubleTapOptionsSec)
                _RadioRow(v, s.doubleTapSeconds(v)),
            ])),
          toggle(s.backgroundPlay, s.backgroundPlayDesc,
            p.backgroundPlayEnabled, p.setBackgroundPlayEnabled),
          toggle(s.showPipButton, s.showPipButtonDesc, p.pipButtonEnabled, p.setPipButtonEnabled),
          toggle(s.matchRefreshRate, s.matchRefreshRateDesc,
            p.matchRefreshRate, p.setMatchRefreshRate),
        ]));
  }
}

class _UpdateCard extends StatelessWidget {
  const _UpdateCard();

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    final m = UpdateManager.instance;
    void check() => m.check(AppInfo.platform, AppInfo.version);
    Widget status(String text, {bool ok = true}) => Text(text,
      style: TextStyle(fontSize: 12, color: ok ? AppColors.green : AppColors.red));
    return ValueListenableBuilder(
      valueListenable: m,
      builder: (context, state, _) => SettingsCard(
        title: s.updateSectionHeader,
        detail: s.updateSectionDesc,
        children: [
          Text(s.updateCurrentVersion(AppInfo.version), style: const TextStyle(fontSize: 12)),
          ...switch (state) {
            UpdateDownloading() => [
              Text(s.updateDownloadingProgress(state.version, state.percent),
                style: const TextStyle(fontSize: 12)),
              if (state.total > 0)
                Text(s.updateDownloadingBytes(state.received / 1048576, state.total / 1048576),
                  style: _detail),
              LinearProgressIndicator(
                value: state.percent / 100,
                color: AppColors.red, backgroundColor: AppColors.surfaceVariant),
            ],
            UpdateReady(:final version) => [
              status(s.updateReadyStatus(version)),
              Row(spacing: 8, children: [
                Expanded(
                  child: OutlinedButton(onPressed: check, child: Text(s.updateRecheckBtn))),
                Expanded(
                  child: FilledButton(
                    onPressed: m.install, child: Text(s.updateInstallBtn(version)))),
              ]),
            ],
            _ => [
              if (state case UpToDate(:final version)) status(s.updateUpToDate(version)),
              if (state is UpdateFailed) status(updateErrorText(state), ok: false),
              FilledButton.icon(
                onPressed: state is UpdateChecking ? null : check,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(state is UpdateChecking ? s.updateChecking : s.updateCheckBtn)),
            ],
          },
        ]));
  }
}
