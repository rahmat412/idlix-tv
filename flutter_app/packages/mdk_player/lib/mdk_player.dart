import 'dart:io';

import 'package:filter_player/filter_player.dart';
import 'package:fvp/fvp.dart' as fvp;
// ignore: implementation_imports
import 'package:fvp/src/video_player_mdk.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Registered by Flutter when the app starts.
class MdkPlayer implements FilterPlayer {
  static void registerWith() {
    // Decodes on the processor. The plugin tries graphics cards first, and that
    // crashes the app on a computer without a suitable one.
    if (Platform.isLinux) fvp.registerWith(options: {'video.decoders': ['FFmpeg', 'dav1d']});
    FilterPlayer.instance = MdkPlayer();
  }

  VideoPlayerPlatform? _usual, _mdk;

  @override
  bool get isDefault => Platform.isWindows || Platform.isLinux;

  @override
  void use(bool on) {
    if (isDefault || on == VideoPlayerPlatform.instance is MdkVideoPlayerPlatform) return;
    if (!on) {
      VideoPlayerPlatform.instance = _usual!;
      return;
    }
    _usual = VideoPlayerPlatform.instance;
    if (_mdk == null) {
      fvp.registerWith();
      _mdk = VideoPlayerPlatform.instance;
    } else {
      VideoPlayerPlatform.instance = _mdk!;
    }
  }

  @override
  void setAudioFilter(int playerId, String graph) {
    final player = VideoPlayerPlatform.instance;
    if (player is MdkVideoPlayerPlatform) player.setProperty(playerId, 'audio.avfilter', graph);
  }
}
