import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/net/api_client.dart';
import 'package:idlix/core/repository/idlix_repository.dart';
import 'package:idlix/core/repository/playback_gate.dart';
import 'package:idlix/playback/head_start.dart';

import '../support.dart';

class _ToWebsite implements HttpClient {
  _ToWebsite(this._real, this._port);
  final HttpClient _real;
  final int _port;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      _real.openUrl(method, url.replace(scheme: 'http', host: '127.0.0.1', port: _port));
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Overrides extends HttpOverrides {
  _Overrides(this._port);
  final int _port;
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _ToWebsite(super.createHttpClient(context), _port);
}

void main() {
  const wait = 1500;
  var answerAfter = Duration.zero;
  late HttpServer site;
  final asked = <String>[], claims = <Map<String, Object?>>[];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await resetStores();
    site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    HttpOverrides.global = _Overrides(site.port);
    await ApiClient.instance.init(userAgent: 'test');
    site.listen((r) async {
      final body = await utf8.decodeStream(r);
      asked.add(r.uri.path);
      final Object answer;
      if (r.uri.path.contains('play-info')) {
        final now = DateTime.now().millisecondsSinceEpoch;
        await Future<void>.delayed(answerAfter);
        answer = {
          'gateToken': 'gate${asked.length}', 'serverNow': now, 'unlockAt': now + wait,
          'verification': {'siteKey': 'key', 'action': 'play'},
        };
      } else if (r.uri.path.contains('claim')) {
        claims.add(jsonDecode(body) as Map<String, Object?>);
        answer = {'kind': 'pentos', 'claim': 'c', 'redeemUrl': '/api/watch/session/redeem'};
      } else {
        answer = {'url': 'https://cdn.invalid/a.m3u8'};
      }
      r.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(answer));
      await r.response.close();
    });
  });
  tearDownAll(() => site.close(force: true));
  setUp(() {
    asked.clear();
    claims.clear();
    answerAfter = Duration.zero;
    IdlixRepository.clearPlaybackCache();
  });

  int count(String part) => asked.where((p) => p.contains(part)).length;

  Future<(int, List<int>)> play(String id, {
    void Function(List<int> seconds)? onCheck, CancelToken? cancel,
  }) async {
    final clock = Stopwatch()..start();
    final seconds = <int>[];
    await IdlixRepository.instance.resolveStream(
      contentType: 'movie', contentId: id, contentTitle: 'Film',
      onCountdown: seconds.add,
      onVerification: (_) async {
        onCheck?.call(seconds);
        return 'checked';
      },
      cancel: cancel);
    return (clock.elapsedMilliseconds, seconds);
  }

  test('a title that was open for a while starts at once', () async {
    await IdlixRepository.instance.prepare('movie', 'a');
    await IdlixRepository.instance.prepare('movie', 'a');
    await Future<void>.delayed(const Duration(milliseconds: wait));
    final (_, seconds) = await play('a');
    expect(seconds, [0]);
    expect(count('play-info'), 1);
    expect(claims.single, {'gateToken': 'gate1', 'verificationToken': 'checked'});
  });

  test('otherwise it waits in full, with the check in the same time', () async {
    final (took, seconds) = await play('b',
      onCheck: (seconds) => expect(seconds, isNot(contains(0))));
    expect(took, greaterThan(wait - 50));
    expect(seconds, [2, 1, 0]);
    expect(claims, hasLength(1));
  });

  test('leaving and coming back goes on with the same wait', () async {
    final cancel = CancelToken();
    final left = expectLater(play('c', cancel: cancel), throwsA(isA<CancelledException>()));
    await Future<void>.delayed(const Duration(milliseconds: 700));
    cancel.cancel();
    await left;
    final (_, seconds) = await play('c');
    expect(seconds, isNot(contains(2)));
    expect(count('play-info'), 1);
    IdlixRepository.clearPlaybackCache();
    await play('c');
    expect(count('play-info'), 2);
  });

  test('leaving before the website answered does not ask it again', () async {
    answerAfter = const Duration(milliseconds: 300);
    final cancel = CancelToken();
    final left = expectLater(play('d', cancel: cancel), throwsA(isA<CancelledException>()));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    cancel.cancel();
    await play('d');
    await left;
    expect(count('play-info'), 1);
  });

  test('a gate counts down and is not used when it is too old', () {
    var now = DateTime(2026);
    final gate = PlaybackGate(
      const PlayInfo(gateToken: 'g', serverNow: 1000, unlockAt: 16000), '', now: () => now);
    expect(gate.left, const Duration(seconds: 15));
    now = now.add(const Duration(seconds: 10));
    expect((gate.left, gate.isUsable), (const Duration(seconds: 5), true));
    now = now.add(const Duration(minutes: 4));
    expect((gate.left, gate.isUsable), (Duration.zero, false));
    now = DateTime(2025);
    expect((gate.left, gate.isUsable), (const Duration(seconds: 15), false));
  });

  test('a timer that ends early does not repeat a second or wait longer', () async {
    final start = DateTime(2026);
    var now = start;
    final gate = PlaybackGate(
      const PlayInfo(gateToken: 'g', serverNow: 1000, unlockAt: 4000), '', now: () => now);
    final seconds = <int>[];
    await gate.countDown(seconds.add, (d) async {
      const early = Duration(microseconds: 300);
      now = now.add(d > early ? d - early : d);
    });
    expect(seconds, [3, 2, 1, 0]);
    expect(now.difference(start), const Duration(seconds: 3));
  });

  test('a Play button on Home asks for what it would play', () async {
    await HeadStart.title(const MediaItem(id: 'm', title: 'Film', slug: 'film'));
    watch(1, 2, 50);
    await HeadStart.title(
      const MediaItem(id: 's', title: 'Show', slug: 'show', contentType: 'tv_series'));
    expect(headStarts, ['movie m', 'episode s1e2']);
  });
}
