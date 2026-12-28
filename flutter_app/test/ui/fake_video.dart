import 'dart:async';

import 'package:filter_player/filter_player.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class FakeFilterPlayer implements FilterPlayer {
  FakeFilterPlayer({required this.isDefault});
  @override
  final bool isDefault;
  bool used = false, refuses = false;
  String graph = '';

  @override
  void use(bool on) {
    used = on;
    graph = '';
  }

  @override
  void setAudioFilter(int playerId, String graph) =>
      refuses ? throw StateError('no boost') : this.graph = graph;
}

/// A video whose seeks take a moment, as real ones do.
class FakeVideo extends VideoPlayerPlatform {
  // One per opened video; the engine opens a new one for each episode.
  StreamController<VideoEvent> events = StreamController<VideoEvent>();
  int opened = 0;
  Duration length = const Duration(seconds: 40);
  Duration at = Duration.zero;
  bool playing = false;
  double volume = 1;
  final log = <String>[];

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    events = StreamController<VideoEvent>();
    at = Duration.zero;
    playing = false;
    volume = 1;
    opened++;
    events.add(VideoEvent(
      eventType: VideoEventType.initialized,
      duration: length, size: const Size(640, 360)));
    return opened;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events.stream;
  @override
  Future<void> seekTo(int playerId, Duration position) async {
    // Real players report buffering while the seek is still under way.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    events.add(VideoEvent(eventType: VideoEventType.bufferingStart));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    events.add(VideoEvent(eventType: VideoEventType.bufferingEnd));
    log.add('seek ${position.inSeconds}');
    at = position;
  }

  @override
  Future<void> play(int playerId) async {
    log.add('play');
    playing = true;
  }

  @override
  Future<void> pause(int playerId) async => playing = false;
  @override
  Future<Duration> getPosition(int playerId) async => at;
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {
    this.volume = volume;
  }
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool allow) async {}
  @override
  Future<void> setMixWithOthers(bool mix) async {}
  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(int id, bool prevents) async {}
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox.expand();
}
