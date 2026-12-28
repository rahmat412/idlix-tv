import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../models/playback.dart';
import '../models/watch_history_item.dart';
import '../store/auth_session_store.dart';
import '../store/watch_history_store.dart';
import '../util/json.dart';
import '../util/text.dart';
import 'watch_progress_api.dart';

/// Keeps [WatchHistoryStore] and the signed-in account's history on the server
/// the same. For a guest everything stays on the device.
class WatchHistorySync {
  WatchHistorySync({
    this.api = const WatchProgressApi(),
    this.now = DateTime.now,
    this.retryDelays = const [
      Duration(seconds: 1), Duration(milliseconds: 2500), Duration(seconds: 5),
      Duration(seconds: 10), Duration(seconds: 30),
    ],
  });

  /// Replaced in tests.
  static WatchHistorySync instance = WatchHistorySync();

  static const _maxAge = Duration(seconds: 30);
  static const _patience = Duration(seconds: 5);

  final WatchProgressApi api;
  final DateTime Function() now;
  final List<Duration> retryDelays;
  final _store = WatchHistoryStore.instance;
  final _reports = <String, _Report>{};
  final _open = <String>{};
  AppLifecycleListener? _lifecycle;

  String? _account;
  bool get isActive => _account != null;

  DateTime? _refreshedAt;
  Future<void>? _refreshing;

  /// Counts removals, which make a list that was already on its way outdated.
  int _removals = 0;

  void start() {
    AuthSessionStore.instance.addListener(_followAccount);
    _lifecycle = AppLifecycleListener(onResume: refresh);
    _followAccount();
  }

  void dispose() {
    AuthSessionStore.instance.removeListener(_followAccount);
    _lifecycle?.dispose();
  }

  void _followAccount() {
    final id = AuthSessionStore.instance.value?.id.orNull;
    if (id == _account) return;
    _account = id;
    _refreshedAt = null;
    _refreshing = null;
    _reports.clear();
    _store.useAccount(id);
    unawaited(refresh());
  }

  // Loading ----------------------------------------------------------------

  /// Loads the account's list unless that was done moments ago.
  Future<void> refresh({bool force = false}) {
    final id = _account;
    final last = _refreshedAt;
    if (id == null) return Future.value();
    if (!force && last != null && now().difference(last) < _maxAge) return Future.value();
    final running = _refreshing;
    if (running != null) return running;
    late final Future<void> refreshing;
    return _refreshing = refreshing = _refresh(id).whenComplete(() {
      if (identical(_refreshing, refreshing)) _refreshing = null;
    });
  }

  Future<void> _refresh(String id) async {
    try {
      await _settle();
      for (var attempt = 0; attempt < 3 && id == _account; attempt++) {
        final removals = _removals;
        final items = await api.list();
        if (id != _account || removals != _removals) continue;
        _store.merge(items, open: _open);
        _refreshedAt = now();
        return;
      }
    } catch (e) {
      debugPrint('Watch history not loaded: ${e.runtimeType}');
    }
  }

  /// Waits for progress that is being sent, of [contentId] or of everything.
  Future<void> _settle([String? contentId]) => Future.wait([
    for (final r in _reports.values)
      if (contentId == null || r.contentId == contentId) ?r.sending,
  ]).timeout(_patience, onTimeout: () => const []);

  /// Where to continue, or null for a guest, who only has the device's list.
  /// Call it before the start is recorded. Never fails.
  Future<int>? resumePosition(String type, String contentId) {
    if (!isActive) return null;
    final mine = _store.find(contentId);
    final saved = _store.savedPosition(contentId);
    return _resumePosition(type, contentId, mine, saved);
  }

  Future<int> _resumePosition(
    String type, String contentId, WatchHistoryItem? mine, int saved) async {
    try {
      final theirs = await _settle(contentId)
          .then((_) => api.read(type, contentId))
          .timeout(_patience);
      final known = mine?.synced ?? false;
      // No record: removed on the website, or never sent from here.
      if (!theirs.exists) return known ? 0 : saved;
      return mine == null || known ? theirs.resumeMs : math.max(saved, theirs.resumeMs);
    } catch (e) {
      debugPrint('Position not loaded: ${e.runtimeType}');
      return saved;
    }
  }

  /// A title in the player keeps its place in the list whatever the server says.
  void opened(String contentId) => _open.add(contentId);
  void closed(String contentId) => _open.remove(contentId);

  // Removing ---------------------------------------------------------------

  /// False when the server could not be reached; the title is then kept.
  Future<bool> remove(WatchHistoryItem item) async {
    final id = _account;
    final index = _store.value.indexWhere((i) => i.contentId == item.contentId);
    _store.remove(item.contentId);
    if (id == null) return true;
    _removals++;
    try {
      _forget(item.contentId);
      await _settle(item.contentId);
      await api.remove(item.contentType == 'episode' ? 'episode' : 'movie', item.contentId);
      return true;
    } catch (e) {
      debugPrint('Title not removed: ${e.runtimeType}');
      if (id == _account) _store.restore(item, index < 0 ? 0 : index);
      return false;
    } finally {
      _removals++;
    }
  }

  /// Empties the account's history too. False when that did not work; nothing
  /// is cleared then.
  Future<bool> clear() async {
    final id = _account;
    if (id != null) {
      try {
        _forget();
        await _settle();
        await api.clear();
      } catch (e) {
        debugPrint('Watch history not cleared: ${e.runtimeType}');
        return false;
      } finally {
        _removals++;
      }
      if (id != _account) return true;
    }
    _store.clear();
    return true;
  }

  void _forget([String? contentId]) {
    for (final r in _reports.values) {
      if (contentId == null || r.contentId == contentId) r.waiting = null;
    }
  }

  // Sending ----------------------------------------------------------------

  /// Reports what happens in one opened video.
  ProgressReporter reporter(String type, String contentId, int startMs) =>
      ProgressReporter._(this, type, contentId, startMs);

  _Report? _reportFor(ResolvedPlayback stream, String contentId) {
    if (!isActive || stream.progressToken.isBlank || stream.playbackSessionId.isBlank) return null;
    // One video can be opened several times under the same session, for example
    // to change its quality. The counters have to carry on.
    while (_reports.length > 32) {
      _reports.remove(_reports.keys.first);
    }
    return _reports.putIfAbsent(stream.playbackSessionId, () => _Report(contentId));
  }

  void _send(_Report r, Json progress) {
    if (r.retired) return;
    r.waiting = {...progress, 'sequence': r.nextSequence++};
    if (r.busy) return; // It takes [_Report.waiting] next.
    r.busy = true;
    final sending = _deliver(r);
    if (r.busy) r.sending = sending;
  }

  /// One request at a time; only the newest position is worth sending.
  Future<void> _deliver(_Report r) async {
    try {
      await _deliverWaiting(r);
    } finally {
      r.busy = false;
      r.sending = null;
    }
  }

  Future<void> _deliverWaiting(_Report r) async {
    final id = _account;
    var failures = 0;
    while (id == _account) {
      final progress = r.waiting;
      if (progress == null) return;
      var delay = failures < retryDelays.length ? retryDelays[failures] : null;
      try {
        final answer = await api.update(progress);
        if (id != _account) return;
        if (answer.ok || _refused.contains(answer.status)) {
          final stale = answer.ok && _isStale(answer.body.isBlank ? const {} : answer.json);
          if (identical(r.waiting, progress)) r.waiting = null;
          if (answer.ok) _store.markSynced(r.contentId, asInt(progress['progress']));
          if (stale || !answer.ok) {
            debugPrint('Progress no longer accepted: ${stale ? 'stale' : answer.status}');
            r.retired = true;
            r.waiting = null;
            return;
          }
          failures = 0;
          continue;
        }
        final wait = answer.error?.retryAfter;
        if (delay != null && wait != null) delay = Duration(seconds: wait.clamp(1, 300));
      } catch (e) {
        debugPrint('Progress not sent: ${e.runtimeType}');
      }
      // Given up for now; the next position starts over.
      if (delay == null) return;
      failures++;
      await Future<void>.delayed(delay);
    }
  }

  static const _refused = {400, 403, 404, 409, 410, 422};

  /// The title is being watched somewhere else since.
  static bool _isStale(Json answer) =>
      answer['reason'] == 'stale' || asMap(answer['meter'])?['status'] == 'stale';
}

/// What was sent for one playback session of the server.
class _Report {
  _Report(this.contentId);
  final String contentId;
  int nextSequence = 0;
  double watchedSec = 0;
  bool retired = false, busy = false;

  /// The newest position the server has not accepted.
  Json? waiting;
  Future<void>? sending;
}

/// Follows one opened video and saves its position to the account when it
/// starts, once a minute, and whenever it pauses, jumps, ends or is closed.
class ProgressReporter {
  ProgressReporter._(this._sync, this._type, this._contentId, this._startMs);

  static const _interval = Duration(minutes: 1);
  static const _settleTime = Duration(seconds: 2);

  final WatchHistorySync _sync;
  final String _type, _contentId;
  final int _startMs;

  ResolvedPlayback? _stream;
  int _positionMs = 0, _durationMs = 0;
  bool _playing = false, _started = false, _jumped = false;
  DateTime? _sentAt;
  (int, int)? _last;
  Timer? _afterJump;

  /// Start of the stretch that is being counted as watched.
  (DateTime, int)? _counted;

  /// Called whenever the player reports something.
  void update(
    ResolvedPlayback? stream, {
    required int positionMs,
    required int durationMs,
    required bool playing,
    bool buffering = false,
  }) {
    _stream = stream;
    _positionMs = positionMs;
    _durationMs = durationMs;
    final stopped = _playing && !playing;
    _playing = playing;
    _count(playing && !buffering);
    if (!_started) {
      // Until the video is where it should continue, its position means nothing.
      final arrived = _jumped || _startMs <= 1000 || positionMs >= _startMs - 2000;
      if (!playing || positionMs <= 0 || !arrived) return;
      _started = true;
      return _send();
    }
    final sent = _sentAt;
    if (stopped || (playing && (sent == null || _sync.now().difference(sent) >= _interval))) {
      _send();
    }
  }

  /// The viewer moved to another position.
  void jumped() {
    _jumped = true;
    _counted = null;
    _afterJump?.cancel();
    if (_started && _sync.isActive) _afterJump = Timer(_settleTime, _send);
  }

  /// Sends the position now, for when the video or the app is about to go.
  void flush() {
    if (_started) _send();
  }

  void close() {
    _afterJump?.cancel();
    flush();
  }

  /// Counts time that was really spent watching, as the website does.
  void _count(bool watching) {
    final state = WidgetsBinding.instance.lifecycleState;
    final visible = state != AppLifecycleState.paused && state != AppLifecycleState.hidden;
    if (!watching || !visible) {
      _counted = null;
      return;
    }
    final now = _sync.now();
    final from = _counted;
    if (from != null) {
      final elapsed = now.difference(from.$1).inMilliseconds / 1000;
      if (elapsed >= 0 && elapsed < 1) return;
      final moved = (_positionMs - from.$2) / 1000;
      if (elapsed > 0 && moved >= elapsed / 2) {
        _report?.watchedSec += math.min(1.5, math.min(elapsed, moved));
      }
    }
    _counted = (now, _positionMs);
  }

  _Report? get _report {
    final stream = _stream;
    return stream == null ? null : _sync._reportFor(stream, _contentId);
  }

  void _send() {
    _sentAt = _sync.now();
    final stream = _stream, report = _report;
    final duration = _durationMs ~/ 1000;
    if (stream == null || report == null || duration < 1 || duration > 86400) return;
    final progress = (_positionMs / 1000).round().clamp(0, duration);
    final watched = report.watchedSec.floor().clamp(0, 86400);
    // The end is reported by pausing and by closing, for example.
    if (_last == (progress, watched) && (report.sending != null || report.waiting == null)) {
      if (report.sending == null && !report.retired) {
        WatchHistoryStore.instance.markSynced(_contentId, progress);
      }
      return;
    }
    _last = (progress, watched);
    WatchHistoryStore.instance.updateProgress(_contentId, _positionMs, _durationMs);
    _sync._send(report, {
      'contentType': _type,
      'contentId': _contentId,
      'progress': progress,
      'duration': duration,
      'progressToken': stream.progressToken,
      'playbackSessionId': stream.playbackSessionId,
      'watchedSeconds': watched,
    });
  }
}
