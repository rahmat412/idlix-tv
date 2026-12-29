import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/player_appearance.dart';
import 'package:idlix/core/store/player_appearance_store.dart';
import 'package:idlix/core/store/player_settings_store.dart';
import 'package:idlix/core/update/release_ini.dart';
import 'package:idlix/core/update/update_manager.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/settings_page.dart';
import 'package:idlix/tv/tv_settings_page.dart';
import 'package:idlix/tv/tv_widgets.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:idlix/ui/update_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart';

void main() {
  final s = S.current;
  const release = (version: '2.0.0', link: 'https://a.invalid/x', sha256: '');

  UpdateManager manager(AppPlatform platform) => UpdateManager.instance = UpdateManager(
    platform: platform, current: '1.0.24',
    folder: () async => throw const FileSystemException('Full'),
    fetch: (_) async => '[${platform.section}]\nversion=2.0.0\n'
        'link=${release.link}\nsha256=ab');

  Future<void> open(WidgetTester t, Size size, {double textScale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: w!),
      home: const SettingsPage()));
    await t.pump();
  }

  setUp(resetStores);

  testWidgets('a computer shows all settings at once', (t) async {
    manager(AppPlatform.macos);
    await open(t, const Size(1280, 800));
    for (final text in [
      s.accountHeader, s.playbackSpeed, s.subtitleTextColor, s.secureDns, s.imageCache,
    ]) {
      expect(find.text(text).hitTestable(), findsOneWidget, reason: text);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('a choice is made from a list and kept', (t) async {
    manager(AppPlatform.mobile);
    await open(t, const Size(390, 900));
    await t.tap(find.text('1.00x'));
    await t.pumpAndSettle();
    await t.tap(find.text('1.50x').last);
    await t.pumpAndSettle();
    expect(PlayerSettingsStore.instance.playbackSpeed, 1.5);
    expect(find.text('1.50x'), findsOneWidget);

    await t.scrollUntilVisible(find.text(s.subtitleBoxColor), 200,
      scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text(s.boxTransparent));
    await t.pumpAndSettle();
    await t.tap(find.text(s.boxTransparent));
    await t.pumpAndSettle();
    await t.tap(find.text(s.boxBlackSolid));
    await t.pumpAndSettle();
    expect(PlayerAppearanceStore.instance.value.boxColor, PlayerAppearance.boxPresets.last);
    await t.tap(find.text(s.boxBlackSolid));
    await t.pumpAndSettle();
    await t.tap(find.text('${s.colorCustom}…'));
    await t.pumpAndSettle();
    expect(find.text(s.hexLabel), findsOneWidget);
  });

  testWidgets('an update is found, offered and explains a failure', (t) async {
    final m = manager(AppPlatform.windows);
    await open(t, const Size(1280, 800));
    await t.tap(find.text(s.updateCheckBtn));
    await t.pumpAndSettle();
    expect(find.text(s.updateAvailable('2.0.0')), findsOneWidget);
    await t.tap(find.text(s.updateNow));
    await t.pumpAndSettle();
    expect(find.text(s.updateTitle('2.0.0')), findsOneWidget);
    expect(find.text(s.updateInfoRestart), findsOneWidget);
    m.value = const UpdateDownloading(release, 50, 100);
    await t.pump();
    expect(find.text(s.updateDownloading(50)), findsNWidgets(2));
    expect(find.text(s.retry), findsNothing);
    m.value = const UpdateFailed(UpdateError.download, release: release);
    await t.pump();
    expect(find.text(s.updateErrorDownloadFailed), findsNWidgets(2));
    await t.tap(find.text(s.retry));
    await t.pumpAndSettle();
    expect(find.text(s.downloadPage), findsOneWidget);
    await t.tap(find.text(s.updateLater));
    await t.pumpAndSettle();
    expect(find.text(s.updateTitle('2.0.0')), findsNothing);
  });

  testWidgets('a TV keeps the focus on a button while it updates', (t) async {
    t.view.physicalSize = const Size(960, 540);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final m = manager(AppPlatform.tv);
    await m.check();
    await t.pumpWidget(MaterialApp(theme: buildTheme(tv: true), home: Builder(
      builder: (context) => Center(child: TvButton(
        label: 'open', autofocus: true, onPressed: () => showUpdate(context, tvUpdateButton))))));
    await t.pump();
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    String? focused() => FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<TvButton>()?.label;
    expect(focused(), s.updateNow);
    m.value = const UpdateDownloading(release, 10, 100);
    await t.pumpAndSettle();
    expect(focused(), s.hide);
    m.value = const UpdateFailed(UpdateError.download, release: release);
    await t.pumpAndSettle();
    expect(focused(), s.retry);
    expect(find.text(s.downloadPage), findsNothing);
    expect(t.takeException(), isNull);
  });
}
