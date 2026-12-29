import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../platform/native_bridge.dart';
import '../config.dart';
import '../net/api_client.dart';
import '../store/prefs.dart';
import 'app_swap.dart';
import 'release_ini.dart';

enum UpdateError { network, http, invalidResponse, download, invalidFile, install }

sealed class UpdateState {
  const UpdateState();
}

class UpdateIdle extends UpdateState {
  const UpdateIdle();
}

class UpdateChecking extends UpdateState {
  const UpdateChecking();
}

class UpToDate extends UpdateState {
  const UpToDate(this.version);
  final String version;
}

class UpdateAvailable extends UpdateState {
  const UpdateAvailable(this.release);
  final Release release;
}

class UpdateDownloading extends UpdateState {
  const UpdateDownloading(this.release, this.received, this.total);
  final Release release;
  final int received, total;
  int get percent => total <= 0 ? 0 : (received * 100 ~/ total).clamp(0, 100);
}

/// Handed over to the system, which may still ask the viewer.
class UpdateInstalling extends UpdateState {
  const UpdateInstalling(this.release);
  final Release release;
}

class UpdateFailed extends UpdateState {
  const UpdateFailed(this.error, {this.httpCode, this.release});
  final UpdateError error;
  final int? httpCode;

  /// Set when it was found but could not be installed.
  final Release? release;
}

/// Finds newer releases of this app and installs them.
class UpdateManager extends ValueNotifier<UpdateState> {
  UpdateManager({
    this.platform = AppPlatform.mobile, this.current = '',
    Future<String> Function(Uri)? fetch,
    Future<HttpClientResponse> Function(Uri)? open,
    Future<Directory> Function()? folder,
    Future<bool> Function(File)? hand,
  }) : _fetch = fetch ?? ApiClient.instance.fetchText,
       _open = open ?? ApiClient.instance.openStream,
       _folder = folder ?? getTemporaryDirectory,
       _customHand = hand,
       super(const UpdateIdle());

  /// Replaced in tests.
  static UpdateManager instance = UpdateManager();

  AppPlatform platform;
  String current;
  final Future<String> Function(Uri) _fetch;
  final Future<HttpClientResponse> Function(Uri) _open;
  final Future<Directory> Function() _folder;
  final Future<bool> Function(File)? _customHand;

  final showPrompt = ValueNotifier(false);

  /// iPhones only take apps that were signed for them.
  bool get canInstall => platform != AppPlatform.ios;

  bool get isBusy => value is UpdateChecking || value is UpdateDownloading;

  Future<void> checkOnStartup(AppPlatform platform, String current) async {
    this.platform = platform;
    this.current = current;
    await check();
    if (value case UpdateAvailable(:final release)) {
      if (Prefs.instance.getString(_offeredKey) == release.version) return;
      Prefs.instance.setString(_offeredKey, release.version);
      showPrompt.value = true;
    } else if (value is UpdateFailed) {
      // Nobody asked for this check.
      value = const UpdateIdle();
    }
  }

  static const _offeredKey = 'update_offered';

  Future<void> check() async {
    if (isBusy) return;
    value = const UpdateChecking();
    try {
      final release = ReleaseIni.parse(
        await _fetch(Uri.parse(AppConfig.releasesIniUrl)), platform);
      value = release == null
          ? const UpdateFailed(UpdateError.invalidResponse)
          : ReleaseIni.isUpdateRequired(current, release.version)
          ? UpdateAvailable(release)
          : UpToDate(ReleaseIni.normalize(current));
    } on HttpStatusException catch (e) {
      value = UpdateFailed(UpdateError.http, httpCode: e.status);
    } catch (e) {
      debugPrint('Update not checked: ${e.runtimeType}');
      value = const UpdateFailed(UpdateError.network);
    }
  }

  Future<void> openDownloadPage() async {
    await launchUrl(Uri.parse(AppConfig.releasesUrl), mode: LaunchMode.externalApplication);
  }

  /// Downloads what was found and hands it to the system.
  Future<void> install() async {
    final release = switch (value) {
      UpdateAvailable(:final release) || UpdateInstalling(:final release) => release,
      UpdateFailed(:final release) => release,
      _ => null,
    };
    if (release == null) return;
    if (!canInstall) return openDownloadPage();
    var error = UpdateError.download;
    try {
      final file = await _download(release);
      error = UpdateError.invalidFile;
      if (!await _isWhole(file, release)) {
        await file.delete();
        throw const FormatException('Damaged download');
      }
      error = UpdateError.install;
      value = UpdateInstalling(release);
      if (!await (_customHand ?? _hand)(file)) throw const FileSystemException('Refused');
    } catch (e) {
      debugPrint('Update not installed: ${error.name} ${e.runtimeType}');
      value = UpdateFailed(error, release: release);
    }
  }

  Future<File> _download(Release release) async {
    final dir = Directory(p.join((await _folder()).path, 'updates'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, p.basename(Uri.parse(release.link).path)));
    if (await file.exists() && await _isWhole(file, release)) return file;
    await for (final old in dir.list()) {
      if (old is File) await old.delete();
    }
    value = UpdateDownloading(release, 0, 0);
    final res = await _open(Uri.parse(release.link));
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpStatusException(res.statusCode);
    }
    final sink = file.openWrite();
    var received = 0, percent = 0;
    try {
      await for (final chunk in res.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        received += chunk.length;
        final next = UpdateDownloading(release, received, res.contentLength);
        if (next.percent == percent) continue;
        percent = next.percent;
        value = next;
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return file;
  }

  static Future<bool> _isWhole(File file, Release release) async =>
      '${await sha256.bind(file.openRead()).first}' == release.sha256;

  Future<bool> _hand(File file) async {
    switch (platform) {
      case AppPlatform.tv || AppPlatform.mobile:
        return NativeBridge.instance.installApk(file.path);
      case AppPlatform.windows || AppPlatform.linux:
        await AppSwap.prepare(file.path);
      case AppPlatform.macos:
        // The app may not change itself; the viewer drags the new one over it.
        if (!await launchUrl(Uri.file(file.path))) return false;
        await Future<void>.delayed(const Duration(seconds: 1));
      case AppPlatform.ios:
        return false;
    }
    exit(0);
  }
}
