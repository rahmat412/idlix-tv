import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../core/hls/hls_parser.dart';
import '../core/models/playback.dart';
import '../core/net/api_client.dart';
import '../core/repository/idlix_repository.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';
import '../platform/native_bridge.dart';
import 'download_item.dart';
import 'download_store.dart';

typedef StreamResolver = Future<ResolvedPlayback> Function(DownloadItem item, CancelToken cancel);
typedef FileFetcher = Future<int> Function(String url, File target, {bool cdn, CancelToken? cancel});
typedef TextFetcher = Future<String> Function(String url);

class DownloadManager {
  DownloadManager({StreamResolver? resolve, FileFetcher? fetchFile, TextFetcher? fetchText})
    : _resolve = resolve ?? _defaultResolve,
      _fetchFile = fetchFile ?? _defaultFetchFile,
      _fetchText = fetchText ?? ((url) => ApiClient.instance.fetchText(Uri.parse(url), cdn: true));

  static final instance = DownloadManager();

  /// "Download all" on a long season would otherwise open a session per
  /// episode at once and trip the server's limits.
  static const maxParallelTitles = 2;
  static const _segmentWorkers = 4;
  static const _segmentAttempts = 3;

  final StreamResolver _resolve;
  final FileFetcher _fetchFile;
  final TextFetcher _fetchText;
  final _store = DownloadStore.instance;
  final _active = <String, CancelToken>{};
  bool _notifying = false;

  void init() {
    _store.addListener(_syncNotification);
    NativeBridge.instance.downloadActions.listen((e) => switch (e.action) {
      'pause' => pause(e.contentId),
      'cancel' => remove(e.contentId),
      'pauseAll' => pauseAll(),
      _ => null,
    });
  }

  void enqueue(DownloadItem item) {
    if (_active.containsKey(item.contentId)) return;
    final old = _store.byId(item.contentId);
    if (old != null && old.isPlayableOffline) return;
    _store.upsert(item.copyWith(
      status: DownloadStatus.queued,
      errorMessage: null,
      localPosterPath: old?.localPosterPath,
      progressPercent: old?.progressPercent,
      downloadedBytes: old?.downloadedBytes,
    ));
    NativeBridge.instance.requestNotificationPermission();
    _pump();
  }

  void pause(String id) {
    _active.remove(id)?.cancel();
    if (_store.byId(id)?.status != DownloadStatus.completed) {
      _store.update(id, (i) => i.copyWith(status: DownloadStatus.paused, errorMessage: null));
    }
    _pump();
  }

  void resume(String id) {
    final item = _store.byId(id);
    if (item == null || item.isPlayableOffline || _active.containsKey(id)) return;
    _store.update(id, (i) => i.copyWith(status: DownloadStatus.queued, errorMessage: null));
    _pump();
  }

  void pauseAll() {
    for (final i in _store.value.where((i) => i.isActive).toList()) {
      pause(i.contentId);
    }
  }

  void resumeAll() {
    const stopped = {DownloadStatus.paused, DownloadStatus.failed};
    for (final i in _store.value.where((i) => stopped.contains(i.status)).toList().reversed) {
      resume(i.contentId);
    }
  }

  Future<void> remove(String id) async {
    _active.remove(id)?.cancel();
    await _store.remove(id);
    _pump();
  }

  Future<void> clearAll() async {
    for (final t in _active.values) {
      t.cancel();
    }
    _active.clear();
    await _store.clear();
  }

  void _pump() {
    // New items are inserted first, so walk backwards to start oldest first.
    for (final i in _store.value.reversed.toList()) {
      if (_active.length >= maxParallelTitles) return;
      if (i.status == DownloadStatus.queued && !_active.containsKey(i.contentId)) {
        unawaited(_run(i.contentId));
      }
    }
  }

  Future<void> _run(String id) async {
    final cancel = _active[id] = CancelToken();
    // A cancelled run must not touch an item that was paused or restarted.
    void update(DownloadItem Function(DownloadItem) f) {
      if (identical(_active[id], cancel) && !cancel.isCancelled) _store.update(id, f);
    }

    try {
      final started = DateTime.now();
      try {
        await _download(_store.byId(id)!, cancel, update);
      } on HttpStatusException catch (e) {
        // Addresses run out after an hour. Go on with a new one, but not when a
        // fresh one is refused as well.
        if (e.status != 403 || DateTime.now().difference(started) < const Duration(minutes: 5)) {
          rethrow;
        }
        IdlixRepository.clearPlaybackCache();
        await _download(_store.byId(id)!, cancel, update);
      }
    } on CancelledException {
      // Status was already set by pause/remove.
    } catch (e) {
      update((i) => i.copyWith(status: DownloadStatus.failed, errorMessage: _describe(e)));
    } finally {
      if (identical(_active[id], cancel)) _active.remove(id);
      _pump();
    }
  }

  static String _describe(Object e) => switch (e) {
    PlaybackException(:final message) => message,
    HttpStatusException(:final status) => 'HTTP $status',
    FileSystemException(:final message) => message,
    _ => S.current.loadingError,
  };

  Future<void> _download(
    DownloadItem item,
    CancelToken cancel,
    void Function(DownloadItem Function(DownloadItem)) update,
  ) async {
    final folder = DownloadItem.folderName(item.contentId);
    final dir = _store.dirFor(item.contentId);
    await Directory(p.join(dir.path, 'segments')).create(recursive: true);
    await Directory(p.join(dir.path, 'subtitles')).create(recursive: true);
    update((i) => i.copyWith(status: DownloadStatus.resolving, errorMessage: null));

    await _cachePoster(item, dir, folder, update);
    final stream = await _resolve(item, cancel);
    cancel.throwIfCancelled();
    final master = stream.hlsMasterUrl;
    if (master.isBlank) throw const PlaybackException('Empty playlist URL');
    final token = HlsParser.tokenQuery(master);
    final subtitles = await _saveSubtitles(stream, dir, folder, token);

    final masterText = await _fetchText(master);
    final choice = HlsParser.selectBest(masterText, master, token);
    final video = HlsParser.parseMedia(
      choice.videoUrl == master ? masterText : await _fetchText(choice.videoUrl),
      choice.videoUrl, token: token, prefix: 'v',
    );
    final audio = choice.audioUrl == null
        ? null
        : HlsParser.parseMedia(
            await _fetchText(choice.audioUrl!), choice.audioUrl!, token: token, prefix: 'a');
    final segments = [...video.segments, ...?audio?.segments];
    if (segments.isEmpty) {
      throw const PlaybackException('No video segments in the playlist');
    }
    cancel.throwIfCancelled();

    Future<void> write(String name, String text) =>
        File(p.join(dir.path, name)).writeAsString(text, flush: true);
    if (audio == null) {
      await write('playlist.m3u8', video.content);
    } else {
      await write('video.m3u8', video.content);
      await write('audio.m3u8', audio.content);
      await write('playlist.m3u8', HlsParser.buildLocalMaster(
        videoFile: 'video.m3u8', audioFile: 'audio.m3u8',
        bandwidth: choice.bandwidth, height: choice.height,
      ));
    }

    // Files left by an earlier attempt are complete: downloads go to a .tmp
    // first and are renamed only when done.
    var done = 0, bytes = 0;
    final pending = <HlsSegment>[];
    for (final s in segments) {
      final f = File(p.join(dir.path, s.localPath));
      final size = await f.exists() ? await f.length() : 0;
      if (size > 0) {
        done++;
        bytes += size;
      } else {
        pending.add(s);
      }
    }

    int percent() => min(99, done * 100 ~/ segments.length);
    update((i) => i.copyWith(
      status: DownloadStatus.downloading, qualityLabel: choice.qualityLabel,
      durationSec: stream.durationSec > 0 ? stream.durationSec : null,
      localSubtitles: subtitles.isEmpty ? null : subtitles,
      totalSegments: segments.length, downloadedSegments: done,
      downloadedBytes: bytes, progressPercent: percent(), errorMessage: null,
    ));

    final queue = pending.iterator;
    final lastReport = Stopwatch()..start();
    Object? failure;
    Future<void> worker() async {
      while (failure == null && !cancel.isCancelled && queue.moveNext()) {
        final s = queue.current;
        try {
          // Awaited first: `bytes += await` would lose the other workers' updates.
          final size = await _fetchWithRetry(
            s.remoteUrl, File(p.join(dir.path, s.localPath)), cancel);
          bytes += size;
        } catch (e) {
          failure ??= e;
          return;
        }
        done++;
        if (lastReport.elapsedMilliseconds >= 350) {
          lastReport.reset();
          update((i) => i.copyWith(
            downloadedSegments: done, downloadedBytes: bytes, progressPercent: percent()));
        }
      }
    }

    await Future.wait([for (var i = 0; i < _segmentWorkers; i++) worker()]);
    cancel.throwIfCancelled();
    if (failure != null) throw failure!;

    update((i) => i.copyWith(
      status: DownloadStatus.completed, progressPercent: 100,
      downloadedSegments: segments.length, downloadedBytes: bytes,
      localPlaylistPath: p.posix.join(folder, 'playlist.m3u8'),
      completedAt: DateTime.now().millisecondsSinceEpoch, errorMessage: null,
    ));
  }

  Future<int> _fetchWithRetry(String url, File target, CancelToken cancel) async {
    for (var attempt = 1; ; attempt++) {
      cancel.throwIfCancelled();
      try {
        return await _fetchFile(url, target, cdn: true, cancel: cancel);
      } on CancelledException {
        rethrow;
      } catch (_) {
        if (attempt >= _segmentAttempts) rethrow;
        await cancel.delay(Duration(milliseconds: 500 * attempt));
      }
    }
  }

  Future<void> _cachePoster(
    DownloadItem item, Directory dir, String folder,
    void Function(DownloadItem Function(DownloadItem)) update,
  ) async {
    final url = item.posterUrl.orNull ?? item.backdropUrl.orNull;
    if (url == null || !url.startsWith('http')) return;
    final file = File(p.join(dir.path, 'poster.jpg'));
    try {
      if (!await file.exists()) await _fetchFile(url, file, cdn: false);
      update((i) => i.copyWith(localPosterPath: p.posix.join(folder, 'poster.jpg')));
    } catch (_) {} // Cosmetic only.
  }

  Future<List<SubtitleTrack>> _saveSubtitles(
    ResolvedPlayback stream, Directory dir, String folder, String token,
  ) async {
    final out = <SubtitleTrack>[];
    for (final (i, sub) in stream.subtitles.indexed) {
      if (sub.path.isBlank) continue;
      final srt = sub.path.substringBefore('?').toLowerCase().endsWith('.srt');
      final lang = sub.lang.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '');
      final name = 'sub_${lang.isEmpty ? 'sub' : lang}_$i.${srt ? 'srt' : 'vtt'}';
      final target = File(p.join(dir.path, 'subtitles', name));
      try {
        final uri = Uri.parse(sub.path);
        if (uri.scheme == 'file') {
          await File.fromUri(uri).copy(target.path);
        } else {
          await _fetchFile(HlsParser.resolve(stream.hlsMasterUrl, sub.path, token), target, cdn: true);
        }
        out.add(SubtitleTrack(
          lang: sub.lang, label: sub.label, path: p.posix.join(folder, 'subtitles', name)));
      } catch (_) {} // The video is still worth keeping.
    }
    return out;
  }

  static Future<ResolvedPlayback> _defaultResolve(DownloadItem i, CancelToken cancel) =>
      IdlixRepository.instance.resolveStream(
        contentType: i.contentType, contentId: i.contentId, contentTitle: i.title, cancel: cancel);

  static Future<int> _defaultFetchFile(
    String url, File target, {bool cdn = false, CancelToken? cancel}
  ) async {
    final tmp = File('${target.path}.tmp');
    Future<void> transfer() async {
      final res = await ApiClient.instance.openStream(Uri.parse(url), cdn: cdn);
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw HttpStatusException(res.statusCode);
      }
      final sink = tmp.openWrite();
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 45))) {
          cancel?.throwIfCancelled();
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    }

    try {
      await transfer().timeout(const Duration(seconds: 90));
      final size = await tmp.length();
      if (size == 0) throw const HttpException('Empty segment');
      await tmp.rename(target.path);
      return size;
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
  }

  void _syncNotification() {
    final active = _store.value.where((i) => i.isActive).toList();
    if (active.isEmpty) {
      if (_notifying) NativeBridge.instance.stopDownloads();
      _notifying = false;
      return;
    }
    _notifying = true;
    final item = active.firstWhereOrNull((i) => i.status == DownloadStatus.downloading) ?? active.last;
    final resolving = item.status != DownloadStatus.downloading;
    NativeBridge.instance.updateDownloads(
      contentId: item.contentId,
      title: active.length > 1 ? '${item.title} (+${active.length - 1})' : item.title,
      text: resolving
          ? S.current.downloadStatusResolving
          : '${item.progressPercent}% • ${item.formattedSize}',
      percent: item.progressPercent,
      indeterminate: resolving,
      pauseLabel: S.current.downloadPause,
      cancelLabel: S.current.cancel,
    );
  }
}
