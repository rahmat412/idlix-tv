import 'dart:io';

import 'package:path/path.dart' as p;

/// Replaces a Windows or Linux app, which is only a folder of files.
abstract final class AppSwap {
  static const _unpacked = '.update';

  // No file can be replaced while the app has it open, so these wait until it
  // has closed. Files that are not part of the app stay where they are.
  static const _linux = r'''
while kill -0 "$PID" 2>/dev/null; do sleep 0.2; done
cd "$FROM" && find . -type d -exec mkdir -p "$TO/{}" \; && find . ! -type d -exec mv -f {} "$TO/{}" \;
cd "$TO" && rm -rf "$UNPACKED"
exec "$APP"
''';
  static const _windows = r'''
Wait-Process -Id $env:PID_OF_APP -ErrorAction SilentlyContinue
robocopy $env:FROM $env:TO /E /MOVE /R:20 /W:1 | Out-Null
Set-Location $env:TO
Remove-Item -Recurse -Force $env:UNPACKED -ErrorAction SilentlyContinue
Start-Process $env:APP
''';

  /// Unpacks [archive] and leaves a helper behind that puts the new files in
  /// place and starts them once this app has closed.
  static Future<Process> prepare(String archive, {String? app, int? running}) async {
    final program = File(app ?? Platform.resolvedExecutable);
    final folder = program.parent.path;
    // Inside the folder of the app: shows that it may be changed at all.
    final unpacked = Directory(p.join(folder, _unpacked));
    if (await unpacked.exists()) await unpacked.delete(recursive: true);
    await unpacked.create();
    final tar = Platform.isWindows
        ? p.join(Platform.environment['SystemRoot'] ?? r'C:\Windows', 'System32', 'tar.exe')
        : 'tar';
    final result = await Process.run(tar, ['-xf', archive, '-C', unpacked.path]);
    if (result.exitCode != 0) throw FileSystemException('Not unpacked', archive);
    final from = await _folderOf(p.basename(program.path), unpacked);

    return Process.start(
      Platform.isWindows ? 'powershell' : 'sh',
      Platform.isWindows
          ? ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-Command', _windows]
          : ['-c', _linux],
      environment: {
        // PowerShell has a PID of its own.
        Platform.isWindows ? 'PID_OF_APP' : 'PID': '${running ?? pid}',
        'FROM': from, 'TO': folder, 'UNPACKED': unpacked.path, 'APP': program.path,
      },
      workingDirectory: folder,
      // PowerShell needs a console, which a detached program does not get. On
      // Windows the helper outlives the app either way.
      mode: Platform.isWindows ? ProcessStartMode.normal : ProcessStartMode.detached);
  }

  /// The Linux archive has everything in a folder, the Windows one does not.
  static Future<String> _folderOf(String name, Directory unpacked) async {
    if (await File(p.join(unpacked.path, name)).exists()) return unpacked.path;
    await for (final entry in unpacked.list()) {
      if (entry is Directory && await File(p.join(entry.path, name)).exists()) return entry.path;
    }
    throw FileSystemException('No $name inside', unpacked.path);
  }
}
