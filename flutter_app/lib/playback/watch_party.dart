import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/models/watch_party.dart';
import '../core/repository/watch_parties.dart';
import '../core/util/json.dart';
import 'party_talk.dart';
import 'playback_session.dart';
import 'player_engine.dart';

enum PartyState { joining, live, reconnecting, ended, failed }

/// Takes part in a room: tells the others what [engine] does when this device
/// is in control, and keeps it where the host is when it is not.
class WatchParty extends ChangeNotifier {
  WatchParty(this.roomId, this.engine, {
    this.room, this._seat, WatchPartiesApi? api, this.now = DateTime.now,
  }) : _api = api ?? WatchPartiesApi.instance {
    _guide(room?.isHost ?? false);
    engine
      ..addListener(_onEngine)
      ..position.addListener(_onEngine);
  }

  final String roomId;
  final PlayerEngine engine;
  final WatchPartiesApi _api;
  final DateTime Function() now;

  late final talk = PartyTalk((type, fields) => _line?.send(type, fields));

  PartyRoom? room;
  PartyState state = PartyState.joining;

  /// Whether the others follow this device.
  bool canControl = false;

  static const _heartbeat = Duration(seconds: 20);
  static const _syncEvery = 5000, _answerWithin = 3000, _settleMs = 8000;
  static const _jumpMs = 1500, _driftMs = 2000;
  static const _retries = [1, 2, 4, 8, 15];

  String? _seat;
  PartyLine? _line;
  StreamSubscription<Json>? _messages;
  Timer? _beat, _retry;
  int _tries = 0;
  bool _joined = false, _disposed = false;

  PartyPlayback? _playback;

  /// The server's clock minus this one.
  int _ahead = 0;
  String? _opened;

  /// A host who comes back starts where the room was, but only once.
  bool _placed = false;
  ({int positionMs, bool playing, int at})? _told;
  int? _askedAt, _movedAt;

  int get _now => now().millisecondsSinceEpoch;
  bool get waitsForHost => state == PartyState.live && !canControl && _playback == null;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    engine
      ..removeListener(_onEngine)
      ..position.removeListener(_onEngine);
    _hangUp();
    talk.dispose();
    super.dispose();
  }

  // Connection -------------------------------------------------------------

  Future<void> join() async {
    if (_disposed || state == PartyState.ended) return;
    _hangUp();
    if (state == PartyState.failed) {
      state = PartyState.joining;
      _tries = 0;
      notifyListeners();
    }
    try {
      final seat = _seat;
      _seat = null;
      final line = await _api.connect(seat: seat);
      if (_disposed) return unawaited(line.close());
      _line = line;
      _messages = line.messages.listen(_onMessage,
        onError: (Object _) => _lost(line), onDone: () => _lost(line), cancelOnError: true);
      line.send('join', {
        'roomId': roomId, 'singlePlaybackController': true, 'contentSwitching': true});
      _beat = Timer.periodic(_heartbeat, (_) => _line?.send('heartbeat'));
    } catch (e) {
      debugPrint('Watch party not joined: ${e.runtimeType}');
      _again();
    }
  }

  void _hangUp() {
    _beat?.cancel();
    _retry?.cancel();
    _askedAt = null;
    unawaited(_messages?.cancel());
    _messages = null;
    unawaited(_line?.close());
    _line = null;
    if (!_disposed) talk.lineLost();
  }

  void _lost(PartyLine line) {
    if (line != _line || state == PartyState.ended) return;
    _again();
  }

  void _again() {
    if (_disposed) return;
    _hangUp();
    // A room that never let us in will not do so later.
    if (_tries >= (_joined ? _retries.length : 2)) {
      state = PartyState.failed;
    } else {
      if (_joined) state = PartyState.reconnecting;
      _retry = Timer(Duration(seconds: _retries[_tries++]), join);
    }
    notifyListeners();
  }

  void _onMessage(Json message) {
    final data = asMap(message['data']) ?? const {};
    if (asIntOrNull(data['serverTime']) case final time?) _ahead = time - _now;
    if (asMap(data['room']) case final json?) {
      room = PartyRoom.fromJson(json, isHost: room?.isHost ?? false);
    }
    talk.read(asString(message['type']), data);
    switch (message['type']) {
      case 'snapshot':
        state = PartyState.live;
        _joined = true;
        _tries = 0;
        _told = null;
        _playback = PartyPlayback.fromJson(asMap(data['playback']), _now + _ahead);
        _guide(asBool(asMap(data['capabilities'])?['canControlPlayback']));
      case 'playback.controller':
        _guide(asBool(data['canControlPlayback']));
      case 'playback':
        _playback = PartyPlayback.fromJson(data, _now + _ahead);
        _askedAt = null;
      case 'room.ended':
        return _end();
    }
    if (room?.hasEnded ?? false) return _end();
    _openContent();
    _onEngine();
    notifyListeners();
  }

  void _guide(bool control) {
    canControl = control;
    engine.guided = !control;
  }

  void _end() {
    state = PartyState.ended;
    _hangUp();
    engine.session.stop();
    notifyListeners();
  }

  Future<void> endForAll() async {
    await _api.end(roomId);
    if (!_disposed && state != PartyState.ended) _end();
  }

  // Playback ---------------------------------------------------------------

  /// The title of the room, which its host can change.
  void _openContent() {
    final r = room;
    if (state != PartyState.live || r == null || r.contentId.isEmpty || r.contentId == _opened) {
      return;
    }
    final changed = _opened != null;
    _opened = r.contentId;
    _movedAt = null;
    if (changed) _playback = null;
    _placed = false;
    unawaited(engine.session.play(
      partyTarget(r), fromStart: !canControl || _playback != null));
  }

  void _onEngine() {
    if (state != PartyState.live || !engine.isReady) return;
    if (engine.session.target?.contentId != _opened) return;
    canControl ? _tell() : _follow();
  }

  void _tell() {
    final left = _playback;
    if (!_placed && left != null) {
      final to = left.positionAt(_now + _ahead).clamp(0, engine.durationMs);
      _told = (positionMs: to, playing: left.playing, at: _now);
      if ((to - engine.position.value).abs() > _jumpMs) unawaited(engine.seekTo(to));
    }
    _placed = true;
    final asked = _askedAt;
    if (asked != null && _now - asked < _answerWithin) return;
    final position = engine.position.value, playing = engine.isPlaying, told = _told;
    final expected = told == null
        ? position
        : told.playing ? told.positionMs + _now - told.at : told.positionMs;
    final changed = told == null || told.playing != playing ||
        (position - expected).abs() > _jumpMs;
    if (!changed && !(playing && _now - told.at >= _syncEvery)) return;
    _told = (positionMs: position, playing: playing, at: _now);
    _askedAt = _now;
    _line?.send(changed ? 'playback.set' : 'playback.sync', {
      'baseRevision': _playback?.revision ?? 0,
      'contentId': room!.contentId,
      'contentType': room!.contentType,
      'positionSeconds': position / 1000,
      'status': playing ? 'playing' : 'paused',
    });
  }

  void _follow() {
    final host = _playback;
    final playing = host?.playing ?? false;
    if (host != null) {
      final to = host.positionAt(_now + _ahead).clamp(0, engine.durationMs);
      final moved = _movedAt, off = (to - engine.position.value).abs();
      // Every move costs time to load, so it gets a while to take effect.
      if (off > _driftMs && (moved == null || _now - moved > _settleMs)) {
        _movedAt = _now;
        unawaited(engine.seekTo(to));
      }
      // Playing on from the end would start over.
      if ([to, engine.position.value].every((ms) => ms > engine.durationMs - 3000)) return;
    }
    if (engine.isPlaying != playing) unawaited(playing ? engine.play() : engine.pause());
  }
}

PlaybackTarget partyTarget(PartyRoom r) {
  final label = r.isEpisode && r.season != null && r.episode != null
      ? 'S${r.season}E${r.episode}'
      : r.subtitle;
  return PlaybackTarget(
    contentId: r.contentId, contentType: r.contentType,
    title: label == null ? r.title : '${r.title} - $label',
    historyTitle: r.title, episodeTitle: label, slug: r.slug, backdropUrl: r.backdropUrl,
    season: r.season, episode: r.episode);
}
