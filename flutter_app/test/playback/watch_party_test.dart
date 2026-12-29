import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/hls/hls_proxy.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/models/watch_party.dart';
import 'package:idlix/core/repository/watch_parties.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/store/player_settings_store.dart';
import 'package:idlix/core/util/json.dart';
import 'package:idlix/playback/playback_session.dart';
import 'package:idlix/playback/player_engine.dart';
import 'package:idlix/playback/watch_party.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../fake_watch_parties.dart';
import '../support.dart';
import '../ui/fake_video.dart';

void main() {
  late FakeVideo video;
  late FakeWatchParties api;
  late PlaybackSession session;
  late PlayerEngine engine;
  late WatchParty party;
  final opened = <String>[];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    (await HlsProxy.instance.openSession('http://127.0.0.1:9/x.m3u8')).close();
  });

  setUp(() async {
    await resetStores();
    opened.clear();
    VideoPlayerPlatform.instance = video = FakeVideo()..length = const Duration(minutes: 90);
    api = FakeWatchParties();
    session = PlaybackSession(sources: PlaybackSources(
      resolve: (t, _, _, _) async {
        opened.add(t.contentId);
        return const ResolvedPlayback(hlsMasterUrl: 'http://127.0.0.1:9/a.m3u8');
      },
      findSubtitle: (_, _) async => null));
    engine = PlayerEngine(session, together: true);
    party = WatchParty(partyId, engine, api: api);
  });

  tearDown(() {
    AuthSessionStore.instance.setGuest();
    party.dispose();
    engine.dispose();
    session.dispose();
  });

  int serverNow() => DateTime.now().millisecondsSinceEpoch + 3600000;
  Json playback(double seconds, {bool playing = true, int revision = 1}) => {
    'positionSeconds': seconds, 'status': playing ? 'playing' : 'paused',
    'revision': revision, 'serverTime': serverNow(),
  };
  Future<void> settle([int ms = 300]) => Future<void>.delayed(Duration(milliseconds: ms));

  Future<FakeLine> join({bool host = false, Json? at}) async {
    await party.join();
    final line = api.lines.last;
    line.say('snapshot', {
      'room': partyJson(isHost: host), 'playback': at, 'serverTime': serverNow(),
      'capabilities': {'canControlPlayback': host},
    });
    await settle(500);
    return line;
  }

  /// What the player reports while it plays on.
  Future<void> reach(double seconds, {bool playing = true}) async {
    video
      ..at = Duration(milliseconds: (seconds * 1000).round())
      ..events.add(VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate, isPlaying: playing));
    await settle(700);
  }

  test('a guest starts where the host is, by the clock of the server', () async {
    final line = await join(at: playback(600));
    expect(line.sent.first, {
      'type': 'join', 'roomId': partyId,
      'singlePlaybackController': true, 'contentSwitching': true,
    });
    expect(party.state, PartyState.live);
    expect(party.room!.title, 'Film');
    expect(opened, ['f']);
    expect(engine.guided, isTrue);
    expect(video.at.inSeconds, inInclusiveRange(600, 601));
    expect(engine.isPlaying, isTrue);
  });

  test('a guest pauses, jumps and plays on with the host, and never speaks', () async {
    final line = await join(at: playback(10));
    line.say('playback', playback(11, playing: false, revision: 2));
    await settle();
    expect(video.playing, isFalse);
    await engine.play();
    await reach(11);
    expect(video.playing, isFalse);
    party.dispose();
    party = WatchParty(partyId, engine, api: api);
    final again = await join(at: playback(1200, revision: 3));
    expect(video.at.inSeconds, inInclusiveRange(1200, 1201));
    expect(video.playing, isTrue);
    for (final l in [line, again]) {
      expect(l.sent.where((m) => '${m['type']}'.startsWith('playback')), isEmpty);
    }
  });

  test('a small difference is not worth a jump', () async {
    await join(at: playback(100));
    video.log.clear();
    await reach(101.5);
    expect(video.log.where((l) => l.startsWith('seek')), isEmpty);
  });

  test('a guest waits until the host starts', () async {
    await join();
    expect(party.waitsForHost, isTrue);
    expect(video.playing, isFalse);
    api.lines.last.say('playback', playback(0));
    await settle();
    expect(party.waitsForHost, isFalse);
    expect(video.playing, isTrue);
  });

  test('a guest follows to another title', () async {
    final line = await join(at: playback(10));
    line.say('room.updated', {'room': partyJson(content: 'g', title: 'Other', people: 5)});
    await settle(500);
    expect(opened, ['f', 'g']);
    expect(party.room!.people, 5);
    expect(party.waitsForHost, isTrue);
  });

  test('a host tells the others about playing, pausing and jumping', () async {
    final line = await join(host: true);
    expect(engine.guided, isFalse);
    var told = line.told('playback.set');
    expect(told.single, containsPair('baseRevision', 0));
    expect(told.single, containsPair('status', 'playing'));
    expect(told.single, containsPair('contentId', 'f'));
    expect(told.single, containsPair('contentType', 'movie'));

    line.say('playback', playback(0, revision: 7));
    await settle(50);
    await engine.pause();
    await settle(50);
    told = line.told('playback.set');
    expect(told, hasLength(2));
    expect(told.last, containsPair('baseRevision', 7));
    expect(told.last, containsPair('status', 'paused'));

    unawaited(engine.seekTo(65000));
    await settle();
    expect(line.told('playback.set'), hasLength(2), reason: 'not before the last one is answered');
    line.say('playback', playback(0, playing: false, revision: 8));
    await settle(50);
    told = line.told('playback.set');
    expect(told, hasLength(3));
    expect(told.last, containsPair('positionSeconds', 65.0));
    expect(told.last, containsPair('baseRevision', 8));
  });

  test('a host who comes back goes on where the room was', () async {
    await join(host: true, at: playback(900, playing: false));
    expect(video.at.inSeconds, 900);
  });

  test('a lost connection comes back with a seat of its own', () async {
    party.dispose();
    party = WatchParty(partyId, engine,
      room: PartyRoom.fromJson(partyJson(), isHost: true), seat: 'first', api: api);
    expect(engine.guided, isFalse);
    final line = await join(host: true);
    line.drop();
    await settle(100);
    expect(party.state, PartyState.reconnecting);
    await settle(1200);
    expect(api.seats, ['first', null]);
    expect(api.lines.last.told('join'), hasLength(1));
    expect(party.room!.isHost, isTrue);
  });

  test('a room that never lets anyone in is given up, until asked again', () async {
    api.failing = true;
    await party.join();
    expect(party.state, PartyState.joining);
    await settle(3300);
    expect(party.state, PartyState.failed);
    api.failing = false;
    await join(at: playback(0));
    expect(party.state, PartyState.live);
  });

  test('a room that ends stops the video', () async {
    final line = await join(at: playback(10));
    line.say('room.ended', {'reason': 'ended', 'room': partyJson(status: 'ended')});
    await settle();
    expect(party.state, PartyState.ended);
    expect(session.isIdle, isTrue);
    expect(line.closed, isTrue);
  });

  test('everyone watches at normal speed, and nothing follows by itself', () async {
    PlayerSettingsStore.instance.setPlaybackSpeed(1.5);
    final other = PlayerEngine(PlaybackSession(), together: true);
    addTearDown(other.dispose);
    expect(other.speed, 1);
    expect(other.showNextCard, isFalse);
  });

  test('a link leads to its room', () {
    expect(PartyRoom.idIn(' https://z4.idlixku.com/watch-party/$partyId?x=1 '), partyId);
    expect(PartyRoom.idIn(partyId.toUpperCase()), partyId);
    expect(PartyRoom.idIn('https://z4.idlixku.com/movie/$partyId'), isNull);
    expect(PartyRoom.idIn('hello'), isNull);
  });

  test('an episode is named and found by its series', () {
    final room = PartyRoom.fromJson({
      'id': 'r', 'content': {
        'type': 'episode', 'id': 'e', 'title': 'Show', 'seriesSlug': 'show',
        'seasonNumber': 2, 'episodeNumber': 5, 'route': '/series/show/season/2/episode/5',
      },
    });
    final target = partyTarget(room);
    expect(target.title, 'Show - S2E5');
    expect((target.slug, target.season, target.episode), ('show', 2, 5));
  });

  test('the line speaks as the website does', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final heard = Completer<Object?>();
    server.transform(WebSocketTransformer(protocolSelector: (p) => p.first)).listen((socket) {
      socket.add('{"v":1,"type":"hello","data":{}}');
      socket.listen(heard.complete);
    });
    final socket = await HttpOverrides.runZoned(
      () => WebSocket.connect('ws://127.0.0.1:${server.port}', protocols: ['seat']),
      createHttpClient: (c) => HttpOverrides.runWithHttpOverrides(HttpClient.new, _Real()));
    final line = PartyLine(socket);
    line.send('join', {'roomId': 'r'});
    expect(await line.messages.first, containsPair('type', 'hello'));
    expect(await heard.future, '{"v":1,"type":"join","roomId":"r"}');
    await line.close();
  });

  Json message(String key, String text) => {
    'id': 'id-$key', 'clientMessageId': key, 'content': text,
    'author': {'id': 'e', 'displayName': 'Eve'},
  };
  List<(String, PartyMessageState)> talk() =>
      [for (final m in party.talk.messages) (m.text, m.state)];

  test('a message is shown once, however often it comes back', () async {
    AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u', username: 'ann'));
    final line = await join(at: playback(10));
    party.talk
      ..say('   ')
      ..say(' hi ');
    expect(talk(), [('hi', PartyMessageState.sending)]);
    expect(party.talk.messages.single.author.name, 'ann');
    final key = '${line.told('chat.send').single['clientMessageId']}';
    line
      ..say('chat.ack', {'clientMessageId': key})
      ..say('chat.message', message(key, 'hi'))
      ..say('chat.message', message('other', 'hello'));
    await settle();
    expect(talk(), [('hi', PartyMessageState.sent), ('hello', PartyMessageState.sent)]);
  });

  test('what was not answered before the line dropped can be sent again', () async {
    AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u', username: 'ann'));
    final line = await join(at: playback(10));
    party.talk
      ..say('arrived')
      ..say('lost');
    final [arrived, lost] = line.told('chat.send');
    line.drop();
    await settle();
    expect(talk().map((m) => m.$2).toSet(), {PartyMessageState.failed});
    await settle(1200);
    final again = api.lines.last;
    expect(again, isNot(line));
    again.say('snapshot', {
      'room': partyJson(), 'playback': playback(11), 'serverTime': serverNow(),
      'messages': [message('old', 'before'), message('${arrived['clientMessageId']}', 'arrived')],
    });
    await settle();
    expect(talk(), [
      ('before', PartyMessageState.sent), ('arrived', PartyMessageState.sent),
      ('lost', PartyMessageState.failed),
    ]);
    party.talk.sayAgain(party.talk.messages.last);
    expect(again.told('chat.send').single, lost);
  });
}

class _Real extends HttpOverrides {
}
