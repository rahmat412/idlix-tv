import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/store/prefs.dart';
import '../core/util/json.dart';
import '../core/util/text.dart';
import 'download_item.dart';

class DownloadStore extends ValueNotifier<List<DownloadItem>> {
  DownloadStore._() : super(const []);
  static final instance = DownloadStore._();
  static const _key = 'offline_download_items_v1';

  Future<void> load() async {
    final support = await getApplicationSupportDirectory();
    DownloadItem.root = p.join(support.path, 'offline_downloads');
    await Directory(DownloadItem.root).create(recursive: true);
    try {
      _save([
        // Anything mid-flight when the process died resumes on request.
        for (final i in asList(
          jsonDecode(Prefs.instance.getString(_key) ?? '[]'), DownloadItem.fromJson))
          i.isActive ? i.copyWith(status: DownloadStatus.paused) : i,
      ]);
    } catch (_) {}
  }

  void _save(List<DownloadItem> items) {
    value = List.unmodifiable(items);
    Prefs.instance.setString(_key, jsonEncode([for (final i in items) i.toJson()]));
  }

  Directory dirFor(String contentId) =>
      Directory(p.join(DownloadItem.root, DownloadItem.folderName(contentId)));

  DownloadItem? byId(String id) => value.firstWhereOrNull((i) => i.contentId == id);

  List<DownloadItem> bySlug(String slug) => slug.isBlank
      ? const []
      : value
            .where((i) => i.slug.equalsIgnoreCase(slug) || i.contentId.equalsIgnoreCase(slug))
            .toList();

  /// The downloaded episodes of a series, in viewing order.
  List<DownloadItem> playableEpisodes(String slug) => [
    for (final d in bySlug(slug))
      if (d.contentType == 'episode' && d.isPlayableOffline) d,
  ]..sort((a, b) {
      final s = (a.seasonNumber ?? 1).compareTo(b.seasonNumber ?? 1);
      return s != 0 ? s : (a.episodeNumber ?? 1).compareTo(b.episodeNumber ?? 1);
    });

  void upsert(DownloadItem item) => byId(item.contentId) == null
      ? _save([item, ...value])
      : update(item.contentId, (_) => item);

  void update(String id, DownloadItem Function(DownloadItem) transform) =>
      _save([for (final i in value) i.contentId == id ? transform(i) : i]);

  Future<void> remove(String id) async {
    _save(value.where((i) => i.contentId != id).toList());
    await _delete(dirFor(id));
  }

  Future<void> clear() async {
    _save(const []);
    final root = Directory(DownloadItem.root);
    await _delete(root);
    await root.create(recursive: true);
  }

  static Future<void> _delete(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException catch (e) {
      debugPrint('Could not delete ${dir.path}: ${e.message}');
    }
  }

  int get totalBytes => value.fold(0, (sum, i) => sum + i.downloadedBytes);
}
