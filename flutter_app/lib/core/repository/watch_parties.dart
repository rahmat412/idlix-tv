import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/watch_party.dart';
import '../net/api_client.dart';
import '../util/json.dart';

/// The open connection to a room.
class PartyLine {
  PartyLine(this._socket);
  final WebSocket _socket;

  late final Stream<Json> messages = _socket
      .map((data) => data is String ? asMap(jsonDecode(data)) : null)
      .where((message) => message != null)
      .cast<Json>();

  void send(String type, [Json fields = const {}]) =>
      _socket.add(jsonEncode({'v': 1, 'type': type, ...fields}));

  Future<void> close() => _socket.close(WebSocketStatus.normalClosure);
}

class WatchPartiesApi {
  const WatchPartiesApi();

  /// Replaced in tests.
  static WatchPartiesApi instance = const WatchPartiesApi();

  ApiClient get _api => ApiClient.instance;

  Future<PartyRooms> rooms({bool scheduled = false, String? after}) async =>
      PartyRooms.fromJson(_checked(await _api.get(_api.url('/api/watch-parties', {
        'limit': 20, 'status': scheduled ? 'scheduled' : 'active', 'cursor': ?after}))));

  /// The room this account opened and did not end yet.
  Future<PartyRoom?> hosted() async => _room(
    _checked(await _api.get(_api.url('/api/watch-parties/hosted'))));

  /// Opens a room, with a seat in it for whoever opened it.
  Future<(PartyRoom, String?)> create({
    required String contentType, required String contentId, required bool isPrivate,
  }) async {
    final answer = _checked(await _api.post(_api.url('/api/watch-parties'), {
      'operationId': const Uuid().v4(), 'contentType': contentType, 'contentId': contentId,
      'visibility': isPrivate ? 'private' : 'public',
    }));
    final room = _room(answer, isHost: true);
    return room == null ? throw const FormatException('No room') : (room, _seat(answer));
  }

  Future<void> end(String id) async =>
      _checked(await _api.post(_api.url('/api/watch-parties/$id/end'), const {}));

  /// Every connection needs a [seat] of its own, which is only good for a moment.
  Future<PartyLine> connect({String? seat}) async {
    final taken = seat ?? _seat(_checked(await _api.post(
      _api.url('/api/watch-parties/connection-reservations'),
      {'operationId': const Uuid().v4()})));
    return PartyLine(await _api.openSocket(
      '/api/watch-parties/socket', protocol: 'nobrand-wp-reservation.$taken'));
  }

  static String? _seat(Json j) => asStringOrNull(asMap(j['reservation'])?['id']);

  static PartyRoom? _room(Json j, {bool isHost = false}) => switch (asMap(j['room'])) {
    null => null,
    final room => PartyRoom.fromJson(room, isHost: isHost),
  };

  static Json _checked(ApiResponse r) =>
      r.ok ? r.json : throw HttpStatusException(r.status, r.errorMessage(''));
}
