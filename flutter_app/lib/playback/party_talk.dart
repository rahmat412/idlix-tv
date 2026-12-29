import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/models/catalog.dart';
import '../core/models/watch_party.dart';
import '../core/store/auth_session_store.dart';
import '../core/util/json.dart';
import '../core/util/text.dart';

/// Who is in a room, and what they write.
class PartyTalk extends ChangeNotifier {
  PartyTalk(this._send);
  final void Function(String type, Json fields) _send;

  static const maxLength = 500;
  static const _kept = 200, _answerWithin = Duration(seconds: 10);

  final _messages = <PartyMessage>[];
  final _people = <String, PartyPerson>{};
  final _waiting = <String, Timer>{};

  List<PartyMessage> get messages => List.unmodifiable(_messages);
  List<PartyPerson> get people => List.unmodifiable(_people.values);

  @override
  void dispose() {
    for (final timer in _waiting.values) {
      timer.cancel();
    }
    super.dispose();
  }

  /// How many are in the room, named or not.
  int count = 0;

  void read(String type, Json data) {
    count = asInt(data['participantCount'] ?? asMap(data['room'])?['participantCount'], count);
    switch (type) {
      case 'snapshot':
        final unsent = _messages.where((m) => m.state != PartyMessageState.sent).toList();
        _messages.clear();
        for (final json in asList(data['messages'], (j) => j)) {
          _add(PartyMessage.fromJson(json));
        }
        final known = {for (final m in _messages) m.key};
        _messages.addAll(unsent.where((m) => !known.contains(m.key)));
        _people
          ..clear()
          ..addAll({
            for (final p in asList(data['participants'], PartyPerson.fromJson)) p.id: p});
      case 'participant.joined':
        final person = PartyPerson.fromJson(asMap(data['participant']) ?? const {});
        if (person.id.isNotEmpty) _people[person.id] = person;
      case 'participant.left':
        _people.remove(asString(data['userId']));
      case 'chat.message':
        _add(PartyMessage.fromJson(data));
      case 'chat.ack':
        _mark(asString(data['clientMessageId']), PartyMessageState.sent);
    }
    notifyListeners();
  }

  void say(String text) {
    final body = text.trim();
    final user = AuthSessionStore.instance.value;
    if (body.isEmpty || user == null) return;
    _deliver(PartyMessage(
      key: const Uuid().v4(), text: body,
      author: PartyPerson(
        id: user.id, name: user.displayName.orNull ?? user.username,
        avatarUrl: avatarUrlOf(user.avatar))));
  }

  void sayAgain(PartyMessage message) {
    _messages.removeWhere((m) => m.key == message.key);
    _deliver(message);
  }

  /// Nothing will answer anymore what was sent before.
  void lineLost() {
    if (_waiting.isEmpty) return;
    for (final key in _waiting.keys.toList()) {
      _mark(key, PartyMessageState.failed);
    }
    notifyListeners();
  }

  void _deliver(PartyMessage message) {
    _add(message.as(PartyMessageState.sending));
    _waiting[message.key] = Timer(_answerWithin, () {
      _mark(message.key, PartyMessageState.failed);
      notifyListeners();
    });
    _send('chat.send', {'body': message.text, 'clientMessageId': message.key});
    notifyListeners();
  }

  void _add(PartyMessage? message) {
    if (message == null) return;
    final at = _messages.indexWhere((m) => m.key == message.key);
    if (at >= 0) {
      _messages[at] = message;
    } else {
      _messages.add(message);
      if (_messages.length > _kept) _messages.removeAt(0);
    }
    if (message.state == PartyMessageState.sent) _waiting.remove(message.key)?.cancel();
  }

  void _mark(String key, PartyMessageState state) {
    _waiting.remove(key)?.cancel();
    final at = _messages.indexWhere((m) => m.key == key);
    if (at >= 0) _messages[at] = _messages[at].as(state);
  }
}
