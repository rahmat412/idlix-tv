/// A video player that can change the sound. The `mdk_player` package provides
/// it in the builds that include one.
abstract class FilterPlayer {
  static FilterPlayer? instance;

  /// Whether the app always plays with this one.
  bool get isDefault;

  /// Plays the videos opened from now on with this player, or with the usual one.
  void use(bool on);

  /// [graph] is an FFmpeg filter graph; empty plays the sound as it is.
  void setAudioFilter(int playerId, String graph);
}
