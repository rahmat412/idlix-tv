import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The app draws behind the title bar of a Mac window. This keeps text and
/// buttons clear of it, as phones do for their status bar.
class MacWindow extends StatefulWidget {
  const MacWindow({super.key, required this.child});
  final Widget child;

  static const _channel = MethodChannel('idlix/window');

  static void setFullscreen(bool on) => unawaited(_channel.invokeMethod('setFullscreen', on));

  /// The close, minimize and zoom buttons.
  static void showButtons(bool on) {
    if (defaultTargetPlatform != TargetPlatform.macOS) return;
    unawaited(_channel.invokeMethod('showButtons', on));
  }

  @override
  State<MacWindow> createState() => _MacWindowState();
}

class _MacWindowState extends State<MacWindow> {
  double _titleBar = 28;

  @override
  void initState() {
    super.initState();
    MacWindow._channel.setMethodCallHandler((call) async {
      if (call.method == 'titleBar') _resize(call.arguments as double?);
    });
    MacWindow._channel.invokeMethod<double>('titleBar').then(_resize);
  }

  @override
  void dispose() {
    MacWindow._channel.setMethodCallHandler(null);
    super.dispose();
  }

  void _resize(double? height) {
    if (mounted && height != null) setState(() => _titleBar = height);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        padding: media.padding.copyWith(top: _titleBar),
        viewPadding: media.viewPadding.copyWith(top: _titleBar)),
      child: widget.child);
  }
}
