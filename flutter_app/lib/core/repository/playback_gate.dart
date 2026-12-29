import '../models/playback.dart';

/// The website's permission to start one video, good only after a waiting time.
class PlaybackGate {
  PlaybackGate(this.info, this.origin, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    _receivedAt = _now();
  }

  final PlayInfo info;

  /// The mirror that answered; later requests have to go to the same one.
  final String origin;
  final DateTime Function() _now;
  late final DateTime _receivedAt;

  static const _usualWait = Duration(seconds: 15);

  /// The website keeps it for five minutes after the waiting time.
  static const _lifetime = Duration(minutes: 4);

  Duration get _wait => info.serverNow > 0 && info.unlockAt > 0
      ? Duration(milliseconds: info.unlockAt - info.serverNow)
      : _usualWait;

  Duration get _age => _now().difference(_receivedAt);

  bool get isUsable => !_age.isNegative && _age < _lifetime;

  /// How much of the waiting time is still to come.
  Duration get left {
    final left = _wait - _age;
    return left.isNegative ? Duration.zero : left > _wait ? _wait : left;
  }
}
