/// Step size while an arrow is held on the seek bar: the longer the streak,
/// the bigger the jump.
class ScrubAccelerator {
  static const _streakMs = 450;
  int _streak = 0, _direction = 0, _lastMs = -1;

  int step({required int direction, required int durationMs, required int nowMs}) {
    final chained = direction == _direction && _lastMs >= 0 && nowMs - _lastMs <= _streakMs;
    _streak = chained ? _streak + 1 : 1;
    _direction = direction;
    _lastMs = nowMs;
    final seconds = switch (_streak) {
      >= 15 => 300,
      >= 8 => 120,
      >= 3 => 60,
      _ => durationMs > 30 * 60000 ? 30 : 10,
    };
    return direction * seconds * 1000;
  }

  void reset() {
    _streak = 0;
    _lastMs = -1;
  }
}
