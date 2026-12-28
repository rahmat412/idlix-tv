import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/store/prefs.dart';
import 'package:idlix/downloads/download_item.dart';
import 'package:idlix/downloads/download_manager.dart';
import 'package:idlix/downloads/download_store.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

DownloadItem episode(String id, {String? series, int? s, int? e, String type = 'episode'}) =>
    DownloadItem(
      contentId: id, contentType: type, slug: 'show', title: id,
      seriesTitle: series, seasonNumber: s, episodeNumber: e);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('idlix/native'), (_) async => null);
  final store = DownloadStore.instance;
  late Directory root;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    root = await Directory.systemTemp.createTemp('idlix');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'), (_) async => root.path);
    DownloadItem.root = root.path;
    store.value = const [];
  });
  tearDown(() => root.delete(recursive: true));

  Future<DownloadItem> settled(String id) async {
    for (var i = 0; i < 300; i++) {
      final item = store.byId(id)!;
      if (item.status == DownloadStatus.completed || item.status == DownloadStatus.failed) return item;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail('download did not settle: ${store.byId(id)?.status}');
  }

  test('folder names cannot escape the download root', () {
    expect(DownloadItem.folderName('movie-1_a.b'), 'movie-1_a.b');
    expect(DownloadItem.folderName('a/b:c d'), 'a_b_c_d');
  });

  test('sizes', () {
    expect(DownloadItem.formatBytes(0), '0 MB');
    expect(DownloadItem.formatBytes(1572864), '1.5 MB');
    expect(DownloadItem.formatBytes(50 << 20), '50 MB');
    expect(DownloadItem.formatBytes(1536 << 20), '1.50 GB');
  });

  test('episodes group by series in first-seen order, sorted inside', () {
    final out = groupCompleted([
      episode('m', type: 'movie'),
      episode('x2', series: 'X', s: 1, e: 2),
      episode('y1', series: 'Y', s: 1, e: 1),
      episode('x?', series: 'X'),
      episode('x1', series: 'X', s: 1, e: 1),
      episode('loose'),
    ]);
    expect([
      for (final e in out)
        switch (e) {
          CompletedFolder(:final title, :final items) => '$title:${items.map((i) => i.contentId).join(',')}',
          CompletedSingle(:final item) => item.contentId,
        },
    ], ['m', 'X:x1,x2,x?', 'Y:y1', 'loose']);
  });

  test('offline lookup matches the exact id, then slug and episode', () async {
    await File(p.join(root.path, 'p.m3u8')).writeAsString('x');
    DownloadItem ready(DownloadItem i) =>
        i.copyWith(status: DownloadStatus.completed, localPlaylistPath: 'p.m3u8');
    final items = [
      ready(episode('e1', s: 1, e: 1)), ready(episode('e2', s: 1, e: 2)),
      episode('e3', s: 1, e: 3),
      episode('e4', s: 1, e: 4).copyWith(status: DownloadStatus.completed, localPlaylistPath: 'gone'),
    ];
    String? find(String id, [int? s, int? e]) => findPlayableOffline(
      items, contentId: id, contentType: 'episode', slug: 'SHOW', seasonNumber: s, episodeNumber: e,
    )?.contentId;
    expect(find('e2'), 'e2');
    expect(find('?', 1, 2), 'e2');
    expect(find('?', 1, 3), isNull);
    expect(find('?', 1, 4), isNull);
  });

  group('manager', () {
    const masterText = '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1,RESOLUTION=1280x720\nv.m3u8\n';
    const mediaText = '#EXTM3U\n#EXTINF:1,\na.ts\n#EXTINF:1,\nb.ts\n#EXT-X-ENDLIST\n';
    final fetched = <String>[];
    late Future<void> Function(String url) onFetch;

    DownloadManager manager() => DownloadManager(
      resolve: (i, _) async => const ResolvedPlayback(
        hlsMasterUrl: 'https://cdn/x/master.m3u8?t=k', durationSec: 60,
        subtitles: [SubtitleTrack(lang: 'id', label: 'Indonesian', path: '/s/id.srt')]),
      fetchText: (url) async => url.contains('master') ? masterText : mediaText,
      fetchFile: (url, target, {cdn = false, cancel}) async {
        fetched.add(url);
        await onFetch(url);
        cancel?.throwIfCancelled();
        await target.writeAsString('data');
        return 4;
      });

    setUp(() {
      fetched.clear();
      onFetch = (_) async {};
    });

    test('downloads a playable copy that survives a reload', () async {
      manager().enqueue(episode('e1', s: 1, e: 1));
      final item = await settled('e1');
      expect(item.errorMessage, isNull);
      expect((item.status, item.qualityLabel, item.downloadedBytes, item.totalSegments),
          (DownloadStatus.completed, '720p', 8, 2));
      expect(item.isPlayableOffline, isTrue);
      expect(item.localPlaylistPath, 'e1/playlist.m3u8');
      expect(fetched, containsAll(['https://cdn/x/a.ts?t=k', 'https://cdn/s/id.srt?t=k']));
      expect(File(p.join(root.path, 'e1/playlist.m3u8')).readAsStringSync(), contains('segments/v_00000.ts'));
      final play = DownloadItem.fromJson(item.toJson()).toPlayback();
      expect(play.hlsMasterUrl, startsWith('file:///'));
      expect(File.fromUri(Uri.parse(play.subtitles.single.path)).existsSync(), isTrue);
    });

    test('retries a segment, then fails, then resumes only what is missing', () async {
      var broken = true;
      onFetch = (url) async {
        if (broken && url.contains('b.ts')) throw const HttpException('boom');
      };
      final m = manager()..enqueue(episode('e1'));
      expect((await settled('e1')).status, DownloadStatus.failed);
      expect(fetched.where((u) => u.contains('b.ts')), hasLength(3));
      broken = false;
      fetched.clear();
      m.resume('e1');
      expect((await settled('e1')).status, DownloadStatus.completed);
      expect(fetched.where((u) => u.contains('a.ts')), isEmpty);
    });

    test('pausing stops the run without marking it failed', () async {
      final gate = Completer<void>();
      final started = Completer<void>();
      onFetch = (url) async {
        if (!url.contains('.ts')) return;
        if (!started.isCompleted) started.complete();
        await gate.future;
      };
      final m = manager()..enqueue(episode('e1'));
      await started.future;
      m.pause('e1');
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(store.byId('e1')!.status, DownloadStatus.paused);
      m.resume('e1');
      expect((await settled('e1')).status, DownloadStatus.completed);
    });

    test('runs two titles at a time, oldest first', () async {
      final gate = Completer<void>();
      onFetch = (url) => url.contains('.ts') ? gate.future : Future.value();
      final m = manager();
      for (final id in ['1', '2', '3']) {
        m.enqueue(episode(id));
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(store.byId('3')!.status, DownloadStatus.queued);
      expect(store.byId('1')!.status, DownloadStatus.downloading);
      gate.complete();
      expect((await settled('3')).status, DownloadStatus.completed);
    });

    test('removing deletes the files', () async {
      final m = manager()..enqueue(episode('e1'));
      await settled('e1');
      await m.remove('e1');
      expect(store.value, isEmpty);
      expect(Directory(p.join(root.path, 'e1')).existsSync(), isFalse);
    });
  });
}
