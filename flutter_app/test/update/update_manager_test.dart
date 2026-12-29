import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/net/api_client.dart';
import 'package:idlix/core/update/release_ini.dart';
import 'package:idlix/core/update/update_manager.dart';

import '../support.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  late HttpServer site;
  late Directory folder;
  late UpdateManager updates;
  var served = 'the new app', listed = '1.1.0', status = 200, downloads = 0;
  final handed = <String>[];

  setUp(() async {
    await resetStores();
    served = 'the new app';
    listed = '1.1.0';
    status = 200;
    downloads = 0;
    handed.clear();
    folder = await Directory.systemTemp.createTemp();
    site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    site.listen((r) async {
      downloads++;
      r.response
        ..statusCode = status
        ..write(served);
      await r.response.close();
    });
    updates = UpdateManager(
      platform: AppPlatform.linux, current: '1.0.24',
      folder: () async => folder,
      fetch: (_) async => listed.isEmpty
          ? throw const HttpStatusException(404)
          : '[Linux]\nversion=$listed\nlink=https://site.invalid/a.tar.gz\n'
                'sha256=${sha256.convert(utf8.encode('the new app'))}',
      open: (_) async =>
          (await HttpClient().get('127.0.0.1', site.port, '/a.tar.gz')).close(),
      hand: (file) async {
        handed.add(await file.readAsString());
        return !served.contains('refuse');
      });
  });
  tearDown(() async {
    updates.dispose();
    await site.close(force: true);
    await folder.delete(recursive: true);
  });

  test('finds, downloads and hands over a newer version', () async {
    final seen = <Type>[];
    updates.addListener(() => seen.add(updates.value.runtimeType));
    await updates.check();
    expect(updates.value,
      isA<UpdateAvailable>().having((s) => s.release.version, 'version', '1.1.0'));
    expect(downloads, 0);
    await updates.install();
    expect(handed, ['the new app']);
    expect(seen.toSet(),
      {UpdateChecking, UpdateAvailable, UpdateDownloading, UpdateInstalling});
    await updates.install();
    expect((downloads, handed.length), (1, 2));
  });

  test('stays when there is nothing newer', () async {
    listed = '1.0.24';
    await updates.check();
    expect(updates.value, isA<UpToDate>());
    await updates.install();
    expect((downloads, handed.length), (0, 0));
    listed = '';
    await updates.check();
    expect(updates.value, isA<UpdateFailed>().having((s) => s.httpCode, 'code', 404));
  });

  test('a damaged or missing file is not installed, and can be tried again', () async {
    await updates.check();
    served = 'something else';
    await updates.install();
    expect(updates.value,
      isA<UpdateFailed>().having((s) => s.error, 'error', UpdateError.invalidFile));
    status = 500;
    await updates.install();
    expect(updates.value,
      isA<UpdateFailed>().having((s) => s.error, 'error', UpdateError.download));
    expect(handed, isEmpty);
    status = 200;
    served = 'the new app';
    await updates.install();
    expect(handed, ['the new app']);
  });

  test('every version is offered once at the start', () async {
    await updates.checkOnStartup(AppPlatform.linux, '1.0.24');
    expect(updates.showPrompt.value, isTrue);
    updates.showPrompt.value = false;
    await updates.checkOnStartup(AppPlatform.linux, '1.0.24');
    expect(updates.showPrompt.value, isFalse);
    expect(updates.value, isA<UpdateAvailable>());
    listed = '';
    await updates.checkOnStartup(AppPlatform.linux, '1.0.24');
    expect(updates.value, isA<UpdateIdle>());
    listed = '1.2.0';
    await updates.checkOnStartup(AppPlatform.linux, '1.0.24');
    expect(updates.showPrompt.value, isTrue);
  });
}
