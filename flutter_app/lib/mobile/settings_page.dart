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
import '../ui/update_dialog.dart';
import 'account_page.dart';
import 'appearance_controls.dart';
import 'position_editor_layer.dart';
import 'setting_rows.dart';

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
        builder: (context, _) {
          final appearance = AppearanceCard(
            onEditPosition: () => _push(const PositionEditorPage()));
          Widget column(List<Widget> cards) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: cards);
          final wide = MediaQuery.sizeOf(context).width >= 840;
          return ListView(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 16 + MediaQuery.paddingOf(context).bottom),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 1040 : 600),
                  child: wide
                      ? Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
                          Expanded(child: column([_account(s), const _PlayerCard(), _app(s)])),
                          Expanded(child: column([appearance, _connection(s)])),
                        ])
                      : column([
                          _account(s), const _PlayerCard(), appearance, _connection(s), _app(s),
                        ]))),
            ]);
        }));
  }

  Widget _account(S s) => ValueListenableBuilder(
    valueListenable: AuthSessionStore.instance,
    builder: (_, user, _) => SettingsCard(title: s.accountHeader, children: [
      SettingRow(
        user?.effectiveName ?? s.accountGuestTitle,
        control: SmallButton(
          user == null ? s.accountSignInBtn : s.accountManageBtn,
          () => _push(const AccountPage()), primary: user == null)),
    ]));

  Widget _connection(S s) => SettingsCard(title: s.connectionHeader, children: [
    SettingRow(s.secureDns,
      detail: _c.dnsResult?.text ?? dnsDescription(_c.dnsProvider),
      good: _c.dnsResult?.ok,
      control: Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 4, children: [
        SmallButton(s.test, _c.testDns, busy: _c.testingDns),
        ChoiceButton(_c.dnsProvider, DnsProvider.values, label: dnsTitle,
          // Without "(Recommended)", which only helps to choose.
          current: dnsTitle(_c.dnsProvider).split(' (').first, (p) {
          _c.selectDns(p);
          _c.saveDns();
        }),
      ])),
    SettingRow(s.subtitleSearch,
      detail: _c.subdlResult?.text,
      good: _c.subdlResult?.ok,
      control: Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 4, children: [
        SmallButton(s.test, _c.testSubdl, busy: _c.testingSubdl),
        ChoiceButton(_c.useDefaultKey, const [true, false],
          label: (builtIn) => builtIn ? s.builtInKey : s.ownKey, (builtIn) {
            _c.selectKeyMode(useDefault: builtIn);
            // A key of one's own is saved once it has been typed.
            if (builtIn) _c.saveSubdl();
          }),
      ])),
    if (!_c.useDefaultKey)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(spacing: 8, children: [
          Expanded(
            child: TextField(
              controller: _key,
              obscureText: !_showKey,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: _c.setSubdlKey,
              onSubmitted: (_) => _c.saveSubdl(),
              decoration: InputDecoration(
                isDense: true,
                hintText: s.apiKeyLabel,
                suffixIcon: IconButton(
                  tooltip: _showKey ? s.hideApiKey : s.showApiKey,
                  onPressed: () => setState(() => _showKey = !_showKey),
                  icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility, size: 18))))),
          SmallButton(s.save, _c.saveSubdl, primary: true),
        ])),
  ]);

  Widget _app(S s) => SettingsCard(title: s.appHeader, children: [
    ValueListenableBuilder(
      valueListenable: UpdateManager.instance,
      builder: (context, state, _) {
        final m = UpdateManager.instance, found = updateFound(state);
        return SettingRow('${s.versionLabel} ${AppInfo.version}',
          detail: state is UpToDate ? s.updateUpToDate : updateStatus(state),
          good: switch (state) {
            UpdateFailed() => false,
            UpToDate() || UpdateAvailable() => true,
            _ => null,
          },
          control: found
              ? SmallButton(s.updateNow, () => showUpdate(context, updateButton), primary: true)
              : SmallButton(s.updateCheckBtn, m.check, busy: state is UpdateChecking));
      }),
    SettingRow(s.imageCache,
      detail: _c.cacheCleared ? s.cacheCleared : null,
      good: _c.cacheCleared ? true : null,
      control: SmallButton(s.clear, _c.cacheCleared ? null : _c.clearImageCache)),
  ]);
}

Widget updateButton(String label, VoidCallback onPressed, {required bool primary}) => primary
    ? FilledButton(onPressed: onPressed, child: Text(label))
    : TextButton(onPressed: onPressed, child: Text(label));

class _PlayerCard extends StatelessWidget {
  const _PlayerCard();

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    final p = PlayerSettingsStore.instance;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => SettingsCard(title: s.playerSettings, children: [
        SettingRow(s.playbackSpeed, control: ChoiceButton(
          p.playbackSpeed, PlaybackSpeed.presets, p.setPlaybackSpeed,
          label: PlaybackSpeed.format)),
        if (VolumeBoost.supported)
          SettingRow(s.volumeBoost, control: ChoiceButton(
            p.volumeBoost, PlayerSettingsStore.volumeBoostOptions, p.setVolumeBoost,
            label: s.volumeBoostLabel)),
        SettingRow(s.autoHideDelay, control: ChoiceButton(
          p.autoHideDelayMs, PlayerSettingsStore.autoHideOptionsMs, p.setAutoHideDelayMs,
          label: (ms) => s.autoHideSeconds(ms ~/ 1000))),
        SettingRow(s.doubleTapInterval, control: ChoiceButton(
          p.doubleTapIntervalSec, PlayerSettingsStore.doubleTapOptionsSec,
          p.setDoubleTapIntervalSec, label: s.doubleTapSeconds)),
        SwitchRow(s.backgroundPlay, s.backgroundPlayDesc,
          p.backgroundPlayEnabled, p.setBackgroundPlayEnabled),
        SwitchRow(s.showPipButton, s.showPipButtonDesc,
          p.pipButtonEnabled, p.setPipButtonEnabled),
        SwitchRow(s.matchRefreshRate, s.matchRefreshRateDesc,
          p.matchRefreshRate, p.setMatchRefreshRate),
      ]));
  }
}
