import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/watch_history_item.dart';
import '../util/json.dart';
import '../util/text.dart';
import 'prefs.dart';

/// Most recently watched first.
class WatchHistoryStore extends ValueNotifier<List<WatchHistoryItem>> {
  WatchHistoryStore._() : super(const []);
  static final instance = WatchHistoryStore._();
  static const _key = 'history_items_json';
  static const _maxItems = 60;

  void load() {
    try {
      value = asList(
        jsonDecode(Prefs.instance.getString(_key) ?? '[]'),
        WatchHistoryItem.fromJson,
      );
    } catch (_) {
      value = const [];
    }
  }

  void _save(List<WatchHistoryItem> items) {
    value = List.unmodifiable(items.take(_maxItems));
    Prefs.instance.setString(_key, jsonEncode([for (final i in value) i.toJson()]));
  }

  WatchHistoryItem? find(String contentId) =>
      value.firstWhereOrNull((i) => i.contentId == contentId);

  void recordStart({
    required String contentId,
    required String contentType,
    required String title,
    String? posterUrl,
    String? backdropUrl,
    String? slug,
    String? episodeTitle,
    int? seasonNumber,
    int? episodeNumber,
  }) {
    final old = find(contentId);
    final item = WatchHistoryItem(
      contentId: contentId,
      contentType: contentType,
      title: title,
      posterUrl: posterUrl.orNull ?? old?.posterUrl,
      backdropUrl: backdropUrl.orNull ?? old?.backdropUrl,
      slug: slug.orNull ?? old?.slug,
      episodeTitle: episodeTitle.orNull ?? old?.episodeTitle,
      seasonNumber: seasonNumber ?? old?.seasonNumber,
      episodeNumber: episodeNumber ?? old?.episodeNumber,
      positionMs: old?.positionMs ?? 0,
      durationMs: old?.durationMs ?? 0,
      lastWatchedTime: DateTime.now().millisecondsSinceEpoch,
    );
    _save([item, ...value.where((i) => i.contentId != contentId)]);
  }

  void updateProgress(String contentId, int positionMs, int durationMs) {
    if (find(contentId) == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _save([
      for (final i in value)
        i.contentId == contentId ? i.withProgress(positionMs, durationMs, now) : i,
    ]);
  }

  /// Resume position; restarts from zero once 95 % has been watched.
  int savedPosition(String contentId) {
    final i = find(contentId);
    if (i == null || (i.durationMs > 0 && i.positionMs > i.durationMs * 0.95)) return 0;
    return i.positionMs;
  }

  List<WatchHistoryItem> get unfinished => value.where((i) => i.isUnfinished).toList();

  void remove(String contentId) =>
      _save(value.where((i) => i.contentId != contentId).toList());

  void clear() => _save(const []);
}
