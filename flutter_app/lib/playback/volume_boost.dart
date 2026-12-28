import 'dart:io';

import 'package:filter_player/filter_player.dart';
import 'package:video_player/video_player.dart';

import '../platform/native_bridge.dart';

/// Plays louder than the video was made. The video_player package stops at 100%.
abstract final class VolumeBoost {
  static const normal = 100;

  static bool get supported => Platform.isAndroid || FilterPlayer.instance != null;

  /// AVPlayer does not let an app process the sound of an HLS stream, so Apple
  /// devices need the other player for it. Applies to the next video opened.
  static void choosePlayer(int percent) => FilterPlayer.instance?.use(percent > normal);

  /// Whether changing the boost means opening the video again.
  static bool changesPlayer(int from, int to) =>
      !(FilterPlayer.instance?.isDefault ?? true) && (from > normal) != (to > normal);

  /// False when this device refused.
  static Future<bool> apply(VideoPlayerController player, int percent) async {
    if (!supported) return percent == normal;
    // ignore: invalid_use_of_visible_for_testing_member
    final id = player.playerId;
    if (Platform.isAndroid) return NativeBridge.instance.setVolumeBoost(id, percent);
    FilterPlayer.instance!.setAudioFilter(id, filter(percent));
    return true;
  }

  /// Turns everything up and rounds off what would pass full scale: simply
  /// cutting it off crackles.
  static String filter(int percent) {
    if (percent <= normal) return '';
    const knee = 0.7, room = 0.29;
    final v = 'val(ch)*${percent / normal}';
    return "aeval=exprs='if(lt(abs($v),$knee),$v,"
        "sgn($v)*($knee+$room*tanh((abs($v)-$knee)/$room)))':c=same,"
        'aformat=sample_fmts=flt';
  }
}
