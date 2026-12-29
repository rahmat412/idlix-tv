import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/platform/mac_window.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('keeps clear of the title bar, except in full screen', (t) async {
    const channel = MethodChannel('idlix/window');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => 32.0);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(MaterialApp(
      builder: (_, app) => MacWindow(child: app!),
      home: const SafeArea(child: Text('page', textAlign: TextAlign.start))));
    double top() => t.getTopLeft(find.byType(Text)).dy;
    expect(top(), 28);
    await t.pump();
    expect(top(), 32);
    Future<void> tell(double height) async {
      await messenger.handlePlatformMessage('idlix/window',
        const StandardMethodCodec().encodeMethodCall(MethodCall('titleBar', height)), (_) {});
      await t.pump();
    }
    await tell(0);
    expect(top(), 0);
    await tell(32);
    expect(top(), 32);
  });
}
