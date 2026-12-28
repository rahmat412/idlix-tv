import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../platform/native_bridge.dart';

/// Plays louder than the video was made. The video_player package stops at 100%.
abstract final class VolumeBoost {
  static const normal = 100;

  @visibleForTesting
  static bool? supportedInTest;

  /// AVPlayer does not let an app process the sound of an HLS stream.
  static bool get supported =>
      supportedInTest ?? (Platform.isAndroid || Platform.isWindows || Platform.isLinux);

  /// False when this device refused.
  static Future<bool> apply(VideoPlayerController player, int percent) async {
    if (!supported) return percent == normal;
    // ignore: invalid_use_of_visible_for_testing_member
    final id = player.playerId;
    if (Platform.isAndroid) return NativeBridge.instance.setVolumeBoost(id, percent);
    await VideoPlayerPlatform.instance.setVolume(id, percent / normal);
    return true;
  }
}
