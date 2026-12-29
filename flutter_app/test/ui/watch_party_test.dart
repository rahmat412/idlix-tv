import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/hls/hls_proxy.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/models/watch_party.dart';
import 'package:idlix/core/repository/watch_parties.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/util/json.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/account_page.dart';
import 'package:idlix/mobile/home_page.dart';
import 'package:idlix/mobile/player_view.dart';
import 'package:idlix/mobile/watch_parties_page.dart';
import 'package:idlix/mobile/watch_party_page.dart';
import 'package:idlix/playback/playback_session.dart';
import 'package:idlix/tv/tv_shell.dart';
import 'package:idlix/tv/tv_watch_parties_page.dart';
import 'package:idlix/tv/tv_watch_party_page.dart';
import 'package:idlix/tv/tv_widgets.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../fake_watch_parties.dart';
import '../support.dart';
import 'fake_video.dart';

void main() {
  final s = S.current;
  late FakeWatchParties api;
  late FakeVideo video;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    (await HlsProxy.instance.openSession('http://127.0.0.1:9/x.m3u8')).close();
  });

  setUp(() async {
    await resetStores();
    VideoPlayerPlatform.instance = video = FakeVideo()..length = const Duration(minutes: 90);
    WatchPartiesApi.instance = api = FakeWatchParties();
    AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u', username: 'u'));
  });
  tearDown(() {
    WatchPartiesApi.instance = const WatchPartiesApi();
    AuthSessionStore.instance.setGuest();
  });

  Future<void> settle(WidgetTester t, [int times = 3]) async {
    for (var i = 0; i < times; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> pump(WidgetTester t, Widget page, {
    Size size = const Size(360, 740), double textScale = 1,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: w!),
      home: Builder(builder: (context) => TextButton(
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page)),
        child: const Text('home')))));
    await t.tap(find.text('home'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  Future<FakeLine> enter(WidgetTester t, {
    bool host = false, Size size = const Size(360, 740), double textScale = 1,
  }) async {
    await pump(t, WatchPartyPage(partyId, api: api, sources: PlaybackSources(
      resolve: (_, _, _, _) async =>
          const ResolvedPlayback(hlsMasterUrl: 'http://127.0.0.1:9/a.m3u8'),
      findSubtitle: (_, _) async => null)), size: size, textScale: textScale);
    api.lines.single.say('snapshot', {
      'room': partyJson(isHost: host),
      'playback': host ? null : {'positionSeconds': 30, 'status': 'playing', 'revision': 1},
      'capabilities': {'canControlPlayback': host},
    });
    await settle(t, 5);
    return api.lines.single;
  }

  List<PartyRoom> rooms(int n) => [
    for (var i = 0; i < n; i++)
      PartyRoom.fromJson(partyJson(id: 'r$i', title: 'Room $i', full: i == 1)),
  ];

  for (final (size, scale) in [
    (const Size(360, 740), 1.0), (const Size(360, 740), 1.6), (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('lists rooms, and more of them, at $size (text x$scale)', (t) async {
      api
        ..live = rooms(3)
        ..scheduled = [PartyRoom.fromJson(partyJson(id: 's', title: 'Soon', status: 'scheduled'))]
        ..own = PartyRoom.fromJson(partyJson(title: 'Mine', isHost: true));
      await pump(t, const WatchPartiesPage(), size: size, textScale: scale);
      expect(find.text('Mine'), findsOneWidget);
      expect(find.text('Room 0'), findsOneWidget);
      expect(find.text('2/20'), findsWidgets);
      await t.tap(find.text('Room 1'));
      await t.pump();
      expect(find.descendant(of: find.byType(SnackBar), matching: find.text(s.roomFull)),
        findsOneWidget);
      final page = find.byType(Scrollable).first;
      await t.scrollUntilVisible(find.text(s.showMore), 200, scrollable: page);
      await t.tap(find.text(s.showMore));
      await t.pump();
      await t.pump();
      await t.scrollUntilVisible(find.text('Late'), 200, scrollable: page);
      await t.scrollUntilVisible(find.text('Soon'), 200, scrollable: page);
      expect(t.takeException(), isNull);
    });

    testWidgets('a guest sees who hosts and cannot stop the film at $size (text x$scale)', (t) async {
      final line = await enter(t, size: size, textScale: scale);
      expect(find.textContaining(s.hostedBy('Eve')), findsOneWidget);
      expect(find.text(s.peopleIn(2)), findsOneWidget);
      expect(find.textContaining(s.hostControls), findsOneWidget);
      expect(find.byTooltip(s.pauseLabel), findsNothing);
      expect(find.byTooltip(s.forward10s), findsNothing);
      expect(find.byTooltip(s.sendToTv), findsNothing);
      expect(video.playing, isTrue);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(t);
      expect(video.playing, isTrue);
      expect(t.takeException(), isNull);
      await t.tap(find.byTooltip(s.leaveRoom));
      await settle(t);
      expect(find.text('home'), findsOneWidget);
      expect(line.closed, isTrue);
      expect(api.ended, isEmpty);
    });
  }

  testWidgets('nothing open, or not reachable, can be asked for again', (t) async {
    api.failing = true;
    await pump(t, const WatchPartiesPage());
    expect(find.text(s.roomsNotLoaded), findsOneWidget);
    api.failing = false;
    await t.tap(find.text(s.retry));
    await t.pumpAndSettle();
    expect(find.text(s.noRooms), findsOneWidget);
  });

  testWidgets('a link opens its room, anything else is refused', (t) async {
    await pump(t, const WatchPartiesPage());
    await t.tap(find.byTooltip(s.joinWithLink));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'https://example.com');
    await t.tap(find.text(s.join));
    await t.pumpAndSettle();
    expect(find.text(s.roomLinkInvalid), findsOneWidget);
    await t.enterText(find.byType(TextField), 'https://z4.idlixku.com/watch-party/$partyId');
    await t.tap(find.text(s.join));
    await settle(t);
    expect(t.widget<WatchPartyPage>(find.byType(WatchPartyPage)).roomId, partyId);
  });

  testWidgets('guests of the website are asked to sign in first', (t) async {
    AuthSessionStore.instance.setGuest();
    api.live = rooms(1);
    await pump(t, const WatchPartiesPage());
    await t.tap(find.text('Room 0'));
    await t.pumpAndSettle();
    expect(find.text(s.signInForParty), findsOneWidget);
    await t.tap(find.text(s.accountSignInBtn));
    await settle(t);
    expect(find.byType(AccountPage), findsOneWidget);
    expect(find.byType(WatchPartyPage), findsNothing);
  });

  testWidgets('a room is opened for whoever has the link, unless chosen otherwise', (t) async {
    for (final public in [false, true]) {
      await pump(t, Builder(builder: (context) => TextButton(
        onPressed: () => openWatchParty(context, contentType: 'movie', contentId: 'f'),
        child: const Text('start'))));
      await t.tap(find.text('start'));
      await t.pumpAndSettle();
      if (public) await t.tap(find.text(s.publicRoom));
      await t.pump();
      await t.tap(find.text(s.openRoom));
      await settle(t);
      expect(find.byType(WatchPartyPage), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
    expect(api.created, ['movie f private', 'movie f public']);
    expect(api.seats, ['first', 'first']);
  });

  testWidgets('a host has all controls, and chooses to leave or to end', (t) async {
    final line = await enter(t, host: true);
    expect(find.textContaining(s.youHost), findsOneWidget);
    expect(find.textContaining(s.othersFollow), findsOneWidget);
    expect(find.byTooltip(s.forward10s), findsOneWidget);
    expect(line.told('playback.set'), isNotEmpty);
    await t.tap(find.byTooltip(s.leaveRoom));
    await settle(t);
    await t.tap(find.text(s.cancel));
    await settle(t);
    expect(line.closed, isFalse);
    await t.tap(find.byTooltip(s.leaveRoom));
    await settle(t);
    await t.tap(find.text(s.endRoom));
    await settle(t);
    expect(api.ended, [partyId]);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('says when the room is over', (t) async {
    final line = await enter(t);
    line.say('room.ended', {'room': partyJson(status: 'ended')});
    await settle(t);
    expect(find.text(s.roomEnded), findsOneWidget);
    expect(find.byType(MobilePlayerView), findsNothing);
  });

  testWidgets('home leads to the rooms', (t) async {
    await pump(t, const Scaffold(body: HomeHeader()));
    await t.tap(find.byTooltip(s.watchParty));
    await t.pumpAndSettle();
    expect(find.byType(WatchPartiesPage), findsOneWidget);
  });

  Json said(String text, {String key = 'k', String by = 'eve'}) => {
    'id': 'id-$key', 'clientMessageId': key, 'content': text,
    'createdAt': '2026-12-29T07:33:25.292Z',
    'author': {'id': by, 'displayName': by == 'eve' ? 'Eve' : 'Ann', 'avatar': null},
  };

  for (final (size, scale) in [
    (const Size(360, 740), 1.6), (const Size(740, 360), 1.6), (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('people write to each other at $size (text x$scale)', (t) async {
      final line = await enter(t, size: size, textScale: scale);
      expect(find.textContaining(s.noMessages), findsOneWidget);
      line.say('chat.message', said('Hello there'));
      await settle(t);
      expect(find.textContaining('Hello there', findRichText: true), findsOneWidget);
      await t.showKeyboard(find.byType(TextField));
      t.view.viewInsets = FakeViewPadding(bottom: size.width < 1000 ? 200 : 0);
      await t.enterText(find.byType(TextField), '  Hi m f ');
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.keyF);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget, reason: 'F is a letter here');
      await t.testTextInput.receiveAction(TextInputAction.send);
      await settle(t);
      expect(line.told('chat.send').single['body'], 'Hi m f');
      expect(find.textContaining('Hi m f', findRichText: true), findsOneWidget);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(t.testTextInput.isVisible, isTrue);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('beside the video, the chat can be hidden, and keeps what was typed', (t) async {
    final line = await enter(t, host: true, size: const Size(1280, 800));
    await t.enterText(find.byType(TextField), 'Half a');
    final narrow = t.getSize(find.byType(MobilePlayerView)).width;
    await t.tap(find.byTooltip(s.hideChat));
    await settle(t);
    expect(find.byType(TextField), findsNothing);
    expect(t.getSize(find.byType(MobilePlayerView)).width, greaterThan(narrow));
    expect(video.playing, isTrue);
    line.say('chat.message', said('Hello'));
    await settle(t);
    await t.sendKeyEvent(LogicalKeyboardKey.keyC);
    await settle(t);
    expect(find.textContaining('Hello', findRichText: true), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'Half a');
    expect(find.byTooltip(s.hideChat), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.keyC);
    await settle(t);
    line.say('room.ended', {'room': partyJson(status: 'ended')});
    await settle(t);
    expect(find.text(s.roomEnded), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('below the video, the chat stays', (t) async {
    await enter(t, host: true);
    expect(find.byTooltip(s.hideChat), findsNothing);
  });

  testWidgets('shows who is there, and what was not sent', (t) async {
    final line = await enter(t);
    line.say('snapshot', {
      'room': {...partyJson(people: 4), 'hostId': 'eve'},
      'participants': [said('')['author'], said('', by: 'ann')['author']],
      'playback': {'positionSeconds': 30, 'status': 'playing', 'revision': 1},
    });
    await settle(t);
    await t.enterText(find.byType(TextField), 'Lost');
    await t.pump();
    await t.tap(find.byTooltip(s.send));
    await t.pump(const Duration(seconds: 11));
    expect(find.text(s.messageNotSent), findsOneWidget);
    await t.tap(find.text(s.messageNotSent));
    await t.pump();
    final [first, again] = line.told('chat.send');
    expect(again, first);
    line.say('chat.ack', {'clientMessageId': again['clientMessageId']});
    await settle(t);
    await t.pump(const Duration(seconds: 11));
    expect(find.text(s.messageNotSent), findsNothing);
    await t.tap(find.text(s.peopleIn(4)));
    await settle(t);
    expect(find.text('Ann'), findsOneWidget);
    expect(find.text(s.hostLabel), findsOneWidget);
    expect(find.text(s.morePeople(2)), findsOneWidget);
    line
      ..say('participant.left', {'userId': 'ann', 'participantCount': 3})
      ..say('participant.joined', {
        'participant': {'id': 'bo', 'username': 'bo', 'displayName': null}, 'participantCount': 4});
    await settle(t);
    expect(find.text('Ann'), findsNothing);
    expect(find.text('bo'), findsOneWidget);
    expect(find.text(s.peopleIn(4)), findsOneWidget);
    line.say('room.updated', {'room': partyJson(people: 2)});
    await settle(t);
    expect(find.text(s.peopleIn(2)), findsOneWidget);
    expect(find.textContaining(s.morePeople(0).split('0').first), findsNothing);
    expect(t.takeException(), isNull);
  });

  Future<void> press(WidgetTester t, LogicalKeyboardKey key, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await t.sendKeyEvent(key);
      await settle(t);
    }
  }
  String? focused() => FocusManager.instance.primaryFocus?.context
      ?.findAncestorWidgetOfExactType<TvButton>()?.label;

  Future<void> tv(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(960, 540);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(tv: true),
      home: Builder(builder: (context) => TextButton(
        autofocus: true,
        onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page)),
        child: const Text('home')))));
    await t.pump();
    await press(t, LogicalKeyboardKey.enter);
  }

  testWidgets('tv: the drawer leads to the rooms, and the remote into one', (t) async {
    api.live = rooms(9);
    await tv(t, TvShell(pageBuilder: (tab) => tab == TvTab.party
        ? const TvWatchPartiesPage()
        : TvButton(label: tab.name, autofocus: tab == TvTab.home, onPressed: () {})));
    await press(t, LogicalKeyboardKey.arrowLeft);
    await press(t, LogicalKeyboardKey.arrowDown, TvTab.party.index);
    await press(t, LogicalKeyboardKey.select);
    expect(find.text('Room 0'), findsOneWidget);
    await press(t, LogicalKeyboardKey.arrowRight, 2);
    await press(t, LogicalKeyboardKey.select);
    expect(find.text(s.roomFull), findsWidgets);
    await press(t, LogicalKeyboardKey.select);
    await press(t, LogicalKeyboardKey.arrowLeft);
    await press(t, LogicalKeyboardKey.select);
    expect(t.widget<TvWatchPartyPage>(find.byType(TvWatchPartyPage)).room.id, 'r0');
    expect(t.takeException(), isNull);
  });

  for (final host in [false, true]) {
    testWidgets('tv: ${host ? 'a host has controls' : 'a guest watches along'}', (t) async {
      await tv(t, TvWatchPartyPage(
        PartyRoom.fromJson(partyJson(), isHost: host), api: api,
        sources: PlaybackSources(
          resolve: (_, _, _, _) async =>
              const ResolvedPlayback(hlsMasterUrl: 'http://127.0.0.1:9/a.m3u8'),
          findSubtitle: (_, _) async => null)));
      final line = api.lines.single..say('snapshot', {
        'room': partyJson(isHost: host),
        'playback': host ? null : {'positionSeconds': 30, 'status': 'playing', 'revision': 1},
        'capabilities': {'canControlPlayback': host},
      });
      await settle(t, 5);
      expect(video.playing, isTrue);
      expect(find.text(s.leaveRoom), findsNothing);
      final hello = find.textContaining('Hello', findRichText: true);
      line.say('chat.message', said('Hello'));
      await settle(t);
      expect(hello, findsOneWidget);
      await t.pump(const Duration(seconds: 9));
      expect(hello, findsNothing);
      await press(t, LogicalKeyboardKey.select);
      expect(hello, findsOneWidget);
      expect(find.textContaining(s.watchingOf(2, 20)), findsOneWidget);
      expect(focused(), host ? s.pauseLabel : s.subtitlesOnOff(false));
      expect(video.playing, isTrue, reason: 'the first press only shows who is there');
      if (host) {
        await press(t, LogicalKeyboardKey.select);
        expect(video.playing, isFalse);
      }
      await press(t, LogicalKeyboardKey.arrowRight, host ? 5 : 2);
      expect(focused(), s.leaveRoom);
      await press(t, LogicalKeyboardKey.select);
      if (host) {
        expect(focused(), s.leaveRoom);
        await press(t, LogicalKeyboardKey.select);
      }
      expect(find.byType(TvWatchPartyPage), findsNothing);
      expect(line.closed, isTrue);
      expect(api.ended, isEmpty);
      expect(t.takeException(), isNull);
    });
  }
}
