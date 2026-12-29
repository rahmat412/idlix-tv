import 'dart:async';
import 'dart:io';

import 'package:idlix/core/models/watch_party.dart';
import 'package:idlix/core/repository/watch_parties.dart';
import 'package:idlix/core/util/json.dart';

const partyId = '9b250687-481f-4641-986c-713ed22e7982';

/// A room as the website describes it.
Json partyJson({
  String id = partyId, String content = 'f', String title = 'Film', bool? isHost,
  int people = 2, String status = 'active', bool hostPresent = true, bool full = false,
}) => {
  'id': id,
  'host': {'username': 'eve', 'displayName': 'Eve'},
  'content': {
    'type': 'movie', 'id': content, 'title': title, 'subtitle': null,
    'route': '/movie/${title.toLowerCase()}', 'backdropPath': null,
  },
  'visibility': 'private', 'status': status, 'effectiveMaxParticipants': 20,
  'participantCount': people, 'hostPresent': hostPresent, 'isFullForGuests': full,
  'startsAt': '2026-12-29T06:07:19.996Z', 'isHost': ?isHost,
};

class FakeLine implements PartyLine {
  final _in = StreamController<Json>();
  final sent = <Json>[];
  bool closed = false;

  @override
  Stream<Json> get messages => _in.stream;
  @override
  void send(String type, [Json fields = const {}]) => sent.add({'type': type, ...fields});
  @override
  Future<void> close() async => closed = true;

  void say(String type, Json data) => _in.add({'v': 1, 'type': type, 'data': data});
  void drop() => _in.close();
  List<Json> told(String type) => [for (final m in sent) if (m['type'] == type) m];
}

/// Rooms held in memory, with every connection that was made.
class FakeWatchParties implements WatchPartiesApi {
  final lines = <FakeLine>[];
  final seats = <String?>[];
  final created = <String>[], ended = <String>[];
  bool failing = false;
  List<PartyRoom> live = const [], scheduled = const [];
  PartyRoom? own;

  void _answer() {
    if (failing) throw const SocketException('offline');
  }

  @override
  Future<PartyRooms> rooms({bool scheduled = false, String? after}) async {
    _answer();
    if (scheduled) return PartyRooms(rooms: this.scheduled);
    return after == null
        ? PartyRooms(rooms: live, next: live.isEmpty ? null : 'more')
        : PartyRooms(rooms: [PartyRoom.fromJson(partyJson(id: 'late', title: 'Late'))]);
  }

  @override
  Future<PartyRoom?> hosted() async => own;

  @override
  Future<(PartyRoom, String?)> create({
    required String contentType, required String contentId, required bool isPrivate,
  }) async {
    _answer();
    created.add('$contentType $contentId ${isPrivate ? 'private' : 'public'}');
    return (PartyRoom.fromJson(partyJson(content: contentId), isHost: true), 'first');
  }

  @override
  Future<void> end(String id) async {
    _answer();
    ended.add(id);
  }

  @override
  Future<PartyLine> connect({String? seat}) async {
    _answer();
    seats.add(seat);
    lines.add(FakeLine());
    return lines.last;
  }
}
