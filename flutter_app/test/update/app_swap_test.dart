import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/update/app_swap.dart';
import 'package:path/path.dart' as p;

void main() {
  final windows = Platform.isWindows;
  final name = windows ? 'idlix.cmd' : 'idlix';
  late Directory root, app;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('swap test ');
    app = await Directory(p.join(root.path, 'my app')).create();
  });
  tearDown(() => root.delete(recursive: true));

  Future<File> write(String path, String text) async {
    final file = File(p.joinAll([root.path, ...path.split('/')]));
    await file.parent.create(recursive: true);
    return file.writeAsString(text);
  }

  Future<String> pack(String folder, {required bool inside}) async {
    final archive = p.join(root.path, 'new.archive');
    final tar = windows ? r'C:\Windows\System32\tar.exe' : 'tar';
    final result = await Process.run(tar, [
      windows ? '-a' : '-z', '-cf', windows ? '$archive.zip' : archive,
      '-C', inside ? root.path : p.join(root.path, folder), inside ? folder : '.',
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return windows ? '$archive.zip' : archive;
  }

  test('new files take the place of the old ones after the app has closed', () async {
    await write('my app/$name', 'old');
    await write('my app/data/lib.so', 'old');
    await write('my app/mine.txt', 'mine');
    final program = await write('new/$name', windows
        ? '@echo off\r\necho started> "%~dp0started.txt"\r\n'
        : '#!/bin/sh\necho started > "\$(dirname "\$0")/started.txt"\n');
    if (!windows) await Process.run('chmod', ['+x', program.path]);
    await write('new/data/lib.so', 'new');
    await write('new/data/more/a.txt', 'new');
    final archive = await pack('new', inside: !windows);

    final running = windows
        ? await Process.start('ping', ['-n', '4', '127.0.0.1'])
        : await Process.start('sleep', ['2']);
    // A closed process stays listed until its parent has asked how it ended.
    final closed = running.exitCode;
    final helper = await AppSwap.prepare(
      archive, app: p.join(app.path, name), running: running.pid);
    final said = StringBuffer();
    if (windows) {
      helper.stdout.transform(systemEncoding.decoder).listen(said.write);
      helper.stderr.transform(systemEncoding.decoder).listen(said.write);
    }
    final library = File(p.join(app.path, 'data', 'lib.so'));
    expect(await library.readAsString(), 'old');
    await closed;

    final started = File(p.join(app.path, 'started.txt'));
    for (var i = 0; i < 150 && !await started.exists(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    expect(await started.exists(), isTrue, reason: '$said');
    expect((await started.readAsString()).trim(), 'started');
    expect(await library.readAsString(), 'new');
    expect(await File(p.join(app.path, 'data', 'more', 'a.txt')).readAsString(), 'new');
    expect(await File(p.join(app.path, 'mine.txt')).readAsString(), 'mine');
    expect(await Directory(p.join(app.path, '.update')).exists(), isFalse);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('an archive without the app changes nothing', () async {
    await write('my app/$name', 'old');
    await write('new/other.txt', 'new');
    final archive = await pack('new', inside: false);
    await expectLater(
      AppSwap.prepare(archive, app: p.join(app.path, name)), throwsA(isA<FileSystemException>()));
    expect(await File(p.join(app.path, name)).readAsString(), 'old');
  });
}
