import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/hls/hls_parser.dart';
import 'package:idlix/core/hls/hls_proxy.dart';

const master = '''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",LANGUAGE="en",DEFAULT=YES,URI="audio/en.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Indonesia",LANGUAGE="id",DEFAULT=NO,URI="audio/id.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=854x480,AUDIO="a"
480p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=4500000,RESOLUTION=1920x1080,AUDIO="a"
1080p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720,AUDIO="a"
720p/index.m3u8
''';
const media = '''
#EXTM3U
#EXT-X-VERSION:7
#EXT-X-TARGETDURATION:6
#EXT-X-KEY:METHOD=AES-128,URI="../key.bin"
#EXT-X-MAP:URI="init.mp4"
#EXTINF:6.000,
seg-001.m4s
#EXTINF:6.000,
seg-002.m4s
#EXT-X-ENDLIST
''';

void main() {
  group('parser', () {
    const url = 'https://cdn.example.com/hls/m/master.m3u8?t=tok&e=9';

    test('selects the best variant and carries the token', () {
      final s = HlsParser.selectBest(master, url);
      expect((s.qualityLabel, s.height), ('1080p', 1080));
      expect(s.videoUrl, 'https://cdn.example.com/hls/m/1080p/index.m3u8?t=tok&e=9');
      expect(s.audioUrl, 'https://cdn.example.com/hls/m/audio/en.m3u8?t=tok&e=9');
      expect(HlsParser.selectBest(media, url).videoUrl, url);
    });

    test('qualities: tallest first, one per height, sized variants only', () {
      final q = HlsParser.parseMaster('''
$master
#EXT-X-STREAM-INF:BANDWIDTH=3500000,RESOLUTION=1280x720
720p-high/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=900000
audio-only/index.m3u8
''', url).qualities;
      expect(q.map((e) => (e.height, e.bandwidth, e.label)), [
        (1080, 4500000, '1080p'), (720, 3500000, '720p'), (480, 1200000, '480p'),
      ]);
      expect(HlsParser.parseMaster('', url).qualities, isEmpty);
    });

    test('pick honours a height cap', () {
      final m = HlsParser.parseMaster(master, url);
      expect([0, 720, 900, 100].map((h) => m.pick(h)!.height), [1080, 720, 720, 480]);
    });

    test('media playlists are rewritten to local files', () {
      final p = HlsParser.parseMedia(
        media, 'https://cdn.example.com/hls/m/1080p/index.m3u8?t=tok', prefix: 'v');
      expect(p.segments.map((s) => (s.remoteUrl, s.localPath)), [
        ('https://cdn.example.com/hls/m/key.bin?t=tok', 'segments/v_key_0.bin'),
        ('https://cdn.example.com/hls/m/1080p/init.mp4?t=tok', 'segments/v_init_0.mp4'),
        ('https://cdn.example.com/hls/m/1080p/seg-001.m4s?t=tok', 'segments/v_00000.m4s'),
        ('https://cdn.example.com/hls/m/1080p/seg-002.m4s?t=tok', 'segments/v_00001.m4s'),
      ]);
      expect(p.content, contains('URI="segments/v_key_0.bin"'));
      expect(p.content, contains('\nsegments/v_00001.m4s\n#EXT-X-ENDLIST'));
      expect(p.content, isNot(contains('tok')));
    });
  });

  group('proxy', () {
    late HttpServer cdn;
    late HlsProxy proxy;
    late HttpClient client;
    late String base;
    final hits = <Uri>[];
    var valid = 'tok', folder = '/';

    setUp(() async {
      hits.clear();
      valid = 'tok';
      folder = '/';
      client = HttpClient();
      cdn = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = 'http://127.0.0.1:${cdn.port}';
      cdn.listen((req) async {
        hits.add(req.uri);
        final res = req.response;
        if (req.uri.queryParameters['t'] != valid || !req.uri.path.startsWith(folder)) {
          res.statusCode = 403;
        } else if (req.uri.path.endsWith('master.m3u8')) {
          res.write(master);
        } else if (req.uri.path.endsWith('.m3u8')) {
          res.write(media.replaceAll('seg-001.m4s', 'seg-001.jpg'));
        } else {
          final data = utf8.encode('0123456789');
          final range = req.headers.value('range');
          res.headers.set('content-type', 'image/jpeg');
          if (range == 'bytes=2-4') {
            res.statusCode = 206;
            res.headers.set('content-range', 'bytes 2-4/10');
            res.add(data.sublist(2, 5));
          } else {
            res.add(data);
          }
        }
        await res.close();
      });
      proxy = HlsProxy(open: (uri, headers) async {
        final req = await client.getUrl(uri);
        headers.forEach(req.headers.set);
        return req.close();
      });
    });
    tearDown(() async {
      client.close(force: true);
      await proxy.stop();
      await cdn.close(force: true);
    });

    Future<(int, String, HttpHeaders)> get(Uri uri, [Map<String, String> h = const {}]) async {
      final req = await client.getUrl(uri);
      h.forEach(req.headers.set);
      final res = await req.close();
      return (res.statusCode, await utf8.decodeStream(res), res.headers);
    }

    List<Uri> links(String playlist) => [
      for (final l in playlist.split('\n'))
        if (l.isNotEmpty && !l.startsWith('#')) Uri.parse(l),
    ];

    test('an expired address is renewed under links the player already has', () async {
      final s = await proxy.openSession('$base/v/master.m3u8?t=tok');
      final (_, body, _) = await get(s.playbackUri());
      final (_, playlist, _) = await get(links(body)[1]);
      final segments = links(playlist);

      // The CDN moves on: only the new token and folder work now.
      valid = 'new';
      folder = '/w/';
      expect((await get(segments.first)).$1, 403);

      var renewals = 0;
      Future<bool>? running;
      s.onRefused = () => running ??= Future(() {
        renewals++;
        s.adopt('$base/w/master.m3u8?t=new');
        return true;
      });
      final results = await Future.wait(segments.map(get));
      expect(results.map((r) => (r.$1, r.$2)), everyElement((200, '0123456789')));
      expect(renewals, 1);
      expect(hits.last.path, startsWith('/w/'));
      expect((await get(links(body)[1])).$1, 200);
      expect((await get(s.playbackUri())).$1, 200);

      // Refused for another reason: passed on, not asked for again and again.
      valid = 'gone';
      s.onRefused = () async => false;
      expect((await get(segments.first)).$1, 403);
    });

    test('streams master, media and segments with the token attached', () async {
      final s = await proxy.openSession('$base/v/master.m3u8?t=tok');
      final (code, body, _) = await get(s.playbackUri());
      expect(code, 200);
      expect(links(body), hasLength(3));
      expect(body, isNot(contains('tok')));
      final (_, playlist, _) = await get(links(body)[1]);
      final segment = links(playlist).first;
      final (status, data, headers) = await get(segment);
      expect((status, data), (200, '0123456789'));
      expect(headers.contentType!.primaryType, isNot('image'));
      final (partial, part, ph) = await get(segment, {'range': 'bytes=2-4'});
      expect((partial, part, ph.value('content-range')), (206, '234', 'bytes 2-4/10'));
      expect(hits.map((u) => u.path), containsAllInOrder(
        ['/v/master.m3u8', '/v/1080p/index.m3u8', '/v/1080p/seg-001.jpg']));
      expect(hits.every((u) => u.query.contains('t=tok')), isTrue);
    });

    test('a chosen quality and audio language shape the master', () async {
      final s = await proxy.openSession('$base/v/master.m3u8?t=tok');
      final (_, body, _) = await get(s.playbackUri(maxHeight: 720, audioLanguage: 'id'));
      expect(links(body), hasLength(1));
      expect(body, contains('1280x720'));
      expect(body.split('\n').singleWhere((l) => l.contains('DEFAULT=YES')), contains('"id"'));
      expect((await s.loadMaster()).qualities.map((q) => q.height), [1080, 720, 480]);
    });

    test('unknown secrets, closed sessions and upstream errors', () async {
      final s = await proxy.openSession('$base/v/master.m3u8?t=tok');
      final uri = s.playbackUri();
      final (wrong, _, _) = await get(
        uri.replace(pathSegments: ['bad', ...uri.pathSegments.skip(1)]));
      expect(wrong, 404);
      s.close();
      expect((await get(uri)).$1, 404);
      final denied = await proxy.openSession('$base/v/master.m3u8?t=expired');
      expect((await get(denied.playbackUri())).$1, 403);
    });

    test('downloaded files are served with ranges and stay inside their folder', () async {
      final root = await Directory.systemTemp.createTemp('idlix');
      addTearDown(() => root.delete(recursive: true));
      final dir = await Directory('${root.path}/video').create();
      await File('${root.path}/secret.txt').writeAsString('secret');
      await File('${dir.path}/playlist.m3u8').writeAsString('#EXTM3U\n');
      await Directory('${dir.path}/segments').create();
      await File('${dir.path}/segments/a.ts').writeAsString('0123456789');
      final s = await proxy.openSession(File('${dir.path}/playlist.m3u8').uri.toString());
      final uri = s.playbackUri();
      expect((await get(uri)).$2, '#EXTM3U\n');
      Uri child(List<String> parts) => uri.replace(
        pathSegments: [...uri.pathSegments.take(uri.pathSegments.length - 1), ...parts]);
      final (code, body, _) = await get(child(['segments', 'a.ts']), {'range': 'bytes=5-'});
      expect((code, body), (206, '56789'));
      expect((await get(child(['segments', 'a.ts']), {'range': 'bytes=50-'})).$1, 416);
      expect((await get(child(['../secret.txt']))).$1, 404);
      expect((await get(child(['missing.ts']))).$1, 404);
    });
  });
}
