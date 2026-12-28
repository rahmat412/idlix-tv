import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/playback/tv_sender.dart';

void main() {
  test('accepts home network addresses only', () {
    expect(TvSender.parseAddress(' 192.168.1.20 '), (host: '192.168.1.20', port: 8130));
    expect(TvSender.parseAddress('10.0.0.5:9000'), (host: '10.0.0.5', port: 9000));
    expect(TvSender.parseAddress('192,168,1,20')?.host, '192.168.1.20');
    expect(TvSender.parseAddress('172.16.0.1')?.host, '172.16.0.1');
    for (final bad in [
      '', 'tv', '8.8.8.8', '172.32.0.1', '192.168.1', '192.168.1.256', '127.0.0.1',
      '192.168.1.2:0', '192.168.1.2:70000', '192.168.1.2/x', 'evil.com:192.168.1.2',
    ]) {
      expect(TvSender.parseAddress(bad), isNull, reason: bad);
    }
  });

  test('only internet streams can be sent', () {
    expect(TvSender.canSend('https://cdn.example/a.m3u8'), isTrue);
    for (final bad in [null, '', 'file:///a.m3u8', 'http://cdn.example/a.m3u8']) {
      expect(TvSender.canSend(bad), isFalse);
    }
    expect(TvSender.isCode('012345'), isTrue);
    expect(TvSender.isCode('12345'), isFalse);
  });

  group('post', () {
    late HttpServer tv;
    late int port;
    var status = 200;
    Map<String, Object?>? got;

    setUp(() async {
      tv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      port = tv.port;
      tv.listen((req) async {
        got = {
          'method': req.method, 'path': req.uri.path,
          'body': jsonDecode(await utf8.decodeStream(req)),
        };
        if (status == 0) return; // Never answers.
        req.response.statusCode = status;
        if (status == 302) req.response.headers.set('location', 'http://127.0.0.1:$port/other');
        await req.response.close();
      });
    });
    tearDown(() => tv.close(force: true));

    Future<TvSendResult> post() => TvSender.post(
      Uri.parse('http://127.0.0.1:$port/cast'),
      code: '123456', url: 'https://cdn.example/a.m3u8?t=x&pm=y', title: 'Judul "É"',
      timeout: const Duration(milliseconds: 400));

    test('sends the code, address and title', () async {
      status = 200;
      expect(await post(), TvSendResult.sent);
      expect(got, {
        'method': 'POST', 'path': '/cast',
        'body': {'code': '123456', 'url': 'https://cdn.example/a.m3u8?t=x&pm=y', 'title': 'Judul "É"'},
      });
    });

    test('tells the failures apart', () async {
      for (final (code, want) in [
        (403, TvSendResult.wrongCode), (400, TvSendResult.refused),
        (409, TvSendResult.refused), (302, TvSendResult.refused),
        (0, TvSendResult.unreachable),
      ]) {
        status = code;
        expect(await post(), want, reason: '$code');
        expect(got!['path'], '/cast', reason: 'followed a redirect');
      }
      await tv.close(force: true);
      expect(await post(), TvSendResult.unreachable);
    });
  });
}
