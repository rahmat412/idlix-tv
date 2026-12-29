import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show appFlavor;
import 'package:package_info_plus/package_info_plus.dart';

import 'core/update/release_ini.dart';

/// Which of the two apps this build is.
abstract final class AppInfo {
  static String version = '';
  static String id = 'com.idlix.app';

  /// `--dart-define=APP_FORM=tv` runs the TV interface without the Android
  /// flavor, e.g. on the iOS simulator.
  static const _form = String.fromEnvironment('APP_FORM');
  static final isTv = (_form.isEmpty ? appFlavor : _form) == 'tv';
  static AppPlatform get platform => switch (Platform.operatingSystem) {
    _ when isTv => AppPlatform.tv,
    'ios' => AppPlatform.ios,
    'macos' => AppPlatform.macos,
    'windows' => AppPlatform.windows,
    'linux' => AppPlatform.linux,
    _ => AppPlatform.mobile,
  };

  static Future<void> load() async {
    final info = await PackageInfo.fromPlatform();
    version = info.version;
    if (info.packageName.contains('.')) id = info.packageName;
  }

  @visibleForTesting
  static void setVersion(String v) => version = v;
}
