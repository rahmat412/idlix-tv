import 'dart:async';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'core/config.dart';
import 'core/net/api_client.dart';
import 'core/repository/auth_repository.dart';
import 'core/repository/my_list.dart';
import 'core/repository/notifications.dart';
import 'core/repository/watch_history_sync.dart';
import 'core/store/auth_session_store.dart';
import 'core/store/player_appearance_store.dart';
import 'core/store/player_settings_store.dart';
import 'core/store/prefs.dart';
import 'core/store/recent_searches.dart';
import 'core/store/watch_history_store.dart';
import 'core/update/update_manager.dart';
import 'downloads/download_manager.dart';
import 'downloads/download_store.dart';
import 'l10n/strings.dart';
import 'mobile/mobile_shell.dart';
import 'platform/desktop_web_view.dart';
import 'platform/mac_window.dart';
import 'tv/tv_shell.dart';
import 'ui/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.init();
  await Future.wait([
    AppInfo.load(),
    ApiClient.instance.init(
      userAgent: AppInfo.isTv
          ? 'IdlixTV-Client/1.0 (Android TV)'
          : 'IdlixMobile-Client/1.0 (Android)'),
  ]);
  ApiClient.instance.dns.load();
  AuthSessionStore.instance.load();
  PlayerSettingsStore.instance.load();
  PlayerAppearanceStore.instance.load();
  WatchHistoryStore.instance.load();
  RecentSearches.instance.load();
  WatchHistorySync.instance.start();
  MyList.instance.start();
  Favourites.instance.start();
  Notifications.instance.start();
  if (!AppInfo.isTv) {
    await DownloadStore.instance.load();
    DownloadManager.instance.init();
  }
  if (AppInfo.isTv) {
    SystemChrome.setPreferredOrientations(
      const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  }
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(const IdlixApp());

  // None of these may delay the first frame.
  unawaited(prepareWindowsWebView(AppConfig.backendUri.host, ApiClient.instance.dns.lookup));
  unawaited(AuthRepository.instance.bootstrap());
  unawaited(UpdateManager.instance.checkOnStartup(AppInfo.platform, AppInfo.version));
}

/// Lets a mouse drag the poster rows too, for wheels that only scroll up and down.
class _Scrolling extends MaterialScrollBehavior {
  const _Scrolling();

  @override
  Set<PointerDeviceKind> get dragDevices => {...super.dragDevices, PointerDeviceKind.mouse};
}

class IdlixApp extends StatelessWidget {
  const IdlixApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppInfo.isTv ? S.current.appNameTv : S.current.appName,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(tv: AppInfo.isTv),
    scrollBehavior: const _Scrolling(),
    builder: Platform.isMacOS ? (_, app) => MacWindow(child: app!) : null,
    home: AppInfo.isTv ? const TvShell() : const MobileShell());
}
