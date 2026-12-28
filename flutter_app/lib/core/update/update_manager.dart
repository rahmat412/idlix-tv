import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../platform/native_bridge.dart';
import '../config.dart';
import '../net/api_client.dart';
import 'release_ini.dart';

enum UpdateError { network, http, invalidResponse, download, invalidApk, install }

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

class UpdateDownloading extends UpdateState {
  const UpdateDownloading(this.version, this.received, this.total);
  final String version;
  final int received, total;
  int get percent => total <= 0 ? 0 : (received * 100 ~/ total).clamp(0, 100);
}

class UpdateReady extends UpdateState {
  const UpdateReady(this.version, this.path);
  final String version, path;
}

class UpdateFailed extends UpdateState {
  const UpdateFailed(this.error, [this.httpCode]);
  final UpdateError error;
  final int? httpCode;
}

/// Self-update for sideloaded Android builds.
class UpdateManager extends ValueNotifier<UpdateState> {
  UpdateManager._() : super(const UpdateIdle());
  static final instance = UpdateManager._();

  final showPrompt = ValueNotifier(false);
  bool _checkedOnStartup = false;

  bool get isSupported => Platform.isAndroid;

  Future<void> checkOnStartup(AppPlatform platform, String current) async {
    if (_checkedOnStartup) return;
    _checkedOnStartup = true;
    await check(platform, current);
  }

  Future<void> check(AppPlatform platform, String current) async {
    if (!isSupported || value is UpdateChecking || value is UpdateDownloading) return;
    value = const UpdateChecking();
    try {
      value = await _run(platform, current);
    } on HttpStatusException catch (e) {
      value = UpdateFailed(UpdateError.http, e.status);
    } catch (_) {
      value = UpdateFailed(
        value is UpdateDownloading ? UpdateError.download : UpdateError.network);
    }
    if (value is UpdateReady) showPrompt.value = true;
  }

  Future<UpdateState> _run(AppPlatform platform, String current) async {
    final ini = await ApiClient.instance.fetchText(Uri.parse(AppConfig.releasesIniUrl)
        .replace(queryParameters: {'ts': '${DateTime.now().millisecondsSinceEpoch}'}));
    final release = ReleaseIni.parse(ini, platform);
    if (release == null) return const UpdateFailed(UpdateError.invalidResponse);
    final version = ReleaseIni.normalize(release.version);
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'updates'));
    await dir.create(recursive: true);

    if (!ReleaseIni.isUpdateRequired(current, version)) {
      await _clean(dir);
      return UpToDate(ReleaseIni.normalize(current));
    }
    final safe = version.replaceAll(RegExp('[^a-zA-Z0-9._-]'), '_');
    final apk = File(p.join(dir.path, 'idlix_${platform.name}_$safe.apk'));
    if (await apk.exists() && await NativeBridge.instance.isValidApk(apk.path)) {
      return UpdateReady(version, apk.path);
    }
    await _clean(dir);

    final uri = Uri.parse(release.link);
    if (uri.scheme != 'https') return const UpdateFailed(UpdateError.invalidResponse);
    value = UpdateDownloading(version, 0, 0);
    final tmp = File('${apk.path}.tmp');
    final res = await ApiClient.instance.openStream(uri);
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpStatusException(res.statusCode);
    }
    final sink = tmp.openWrite();
    var received = 0, lastPercent = -1;
    try {
      await for (final chunk in res.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        received += chunk.length;
        final next = UpdateDownloading(version, received, res.contentLength);
        if (next.percent != lastPercent) {
          lastPercent = next.percent;
          value = next;
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (!await NativeBridge.instance.isValidApk(tmp.path)) {
      await tmp.delete();
      return const UpdateFailed(UpdateError.invalidApk);
    }
    await tmp.rename(apk.path);
    return UpdateReady(version, apk.path);
  }

  Future<void> _clean(Directory dir) async {
    await for (final f in dir.list()) {
      if (f is File) await f.delete();
    }
  }

  Future<void> install() async {
    final s = value;
    if (s is! UpdateReady) return;
    if (await NativeBridge.instance.installApk(s.path)) {
      showPrompt.value = false;
    } else {
      value = const UpdateFailed(UpdateError.install);
    }
  }
}
