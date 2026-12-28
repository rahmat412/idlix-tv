import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// Windows' web view looks up names by itself, and some providers block the
/// site's name. This hands it the address our own resolver found. It is read
/// once, when the first web view opens.
Future<void> prepareWindowsWebView(
  String host, Future<List<InternetAddress>> Function(String host) lookup,
) async {
  if (!Platform.isWindows) return;
  try {
    final ip = (await lookup(host)).first.address;
    _setEnvironment('WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS',
        '--host-resolver-rules="MAP $host $ip" --autoplay-policy=no-user-gesture-required');
  } catch (e) {
    debugPrint('Web view uses the system DNS: ${e.runtimeType}');
  }
}

void _setEnvironment(String name, String value) => using((arena) {
  DynamicLibrary.open('kernel32.dll').lookupFunction<
      Int32 Function(Pointer<Utf16>, Pointer<Utf16>),
      int Function(Pointer<Utf16>, Pointer<Utf16>)>('SetEnvironmentVariableW')(
    name.toNativeUtf16(allocator: arena), value.toNativeUtf16(allocator: arena));
});
