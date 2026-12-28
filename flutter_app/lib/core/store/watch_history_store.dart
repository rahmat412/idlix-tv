import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/watch_history_item.dart';
import '../util/json.dart';
import '../util/text.dart';
import 'prefs.dart';

/// Most recently watched first. A signed-in account has its own list, a copy of
/// what the server knows; see `WatchHistorySync`. Guests share the device's.
class WatchHistoryStore extends ValueNotifier<List<WatchHistoryItem>> {
  WatchHistoryStore._() : super(const []);
  static final instance = WatchHistoryStore._();
  static const _deviceKey = 'history_items_json';
  static const _deviceFinishedKey = 'history_finished';
  static const _maxItems = 60, _maxFinished = 3000;
  String? _account;

  /// Watched to the end, oldest first. The account's list leaves these out.
  Set<String> _finished = {};

  String get _key => _account == null ? _deviceKey : '${_deviceKey}_$_account';
  String get _finishedKey =>
      _account == null ? _deviceFinishedKey : '${_deviceFinishedKey}_$_account';

  void load() {
    _finished = {...?Prefs.instance.getStringList(_finishedKey)};
    value = _read(_key);
  }

  static List<WatchHistoryItem> _read(String key) {
    try {
      return asList(
        jsonDecode(Prefs.instance.getString(key) ?? '[]'), WatchHistoryItem.fromJson);
    } catch (_) {
      return const [];
    }
  }

  /// Switches to the list of [account], or to the device's for null.
  void useAccount(String? account) {
    _account = account;
    load();
  }

  void _saveFinished(Iterable<String> ids) {
    _finished = {...ids.skip(ids.length > _maxFinished ? ids.length - _maxFinished : 0)};
    Prefs.instance.setStringList(_finishedKey, [..._finished]);
  }

  void _save(List<WatchHistoryItem> items) {
    final ended = {
      for (final i in items) if (i.isFinished && !_finished.contains(i.contentId)) i.contentId,
    };
    if (ended.isNotEmpty) _saveFinished([..._finished, ...ended]);
    value = List.unmodifiable(items.take(_maxItems));
    _write(_key, value);
  }

  static void _write(String key, List<WatchHistoryItem> items) =>
      Prefs.instance.setString(key, jsonEncode([for (final i in items) i.toJson()]));

  WatchHistoryItem? find(String contentId) =>
      value.firstWhereOrNull((i) => i.contentId == contentId);

  /// What was watched on this device before the account had its own list still
  /// counts for resuming, since it cannot be uploaded.
  WatchHistoryItem? _findAnywhere(String contentId) =>
      find(contentId) ??
      (_account == null
          ? null
          : _read(_deviceKey).firstWhereOrNull((i) => i.contentId == contentId));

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
    final old = _findAnywhere(contentId);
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
      synced: old?.synced ?? false,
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

  /// Resume position; a finished title starts over.
  int savedPosition(String contentId) {
    final i = _findAnywhere(contentId);
    return i == null || i.isFinished ? 0 : i.positionMs;
  }

  /// From 0 to 1. A finished title that was started again counts from its new
  /// position.
  double progressOf(String contentId) {
    final item = find(contentId);
    if (item != null && item.isUnfinished) return item.progress;
    return _finished.contains(contentId) || (item?.isFinished ?? false) ? 1 : 0;
  }

  List<WatchHistoryItem> get unfinished => value.where((i) => i.isUnfinished).toList();

  void remove(String contentId) {
    if (_finished.contains(contentId)) _saveFinished({..._finished}..remove(contentId));
    if (_account != null) {
      _write(_deviceKey, [
        for (final i in _read(_deviceKey)) if (i.contentId != contentId) i,
      ]);
    }
    _save(value.where((i) => i.contentId != contentId).toList());
  }

  void clear() {
    if (_account != null) {
      _write(_deviceKey, const []);
      Prefs.instance.remove(_deviceFinishedKey);
    }
    _saveFinished(const []);
    _save(const []);
  }

  // Account ----------------------------------------------------------------

  /// The account now has [progressSec] for this title.
  void markSynced(String contentId, int progressSec) {
    final item = find(contentId);
    if (item == null || item.synced || (item.positionMs / 1000).round() != progressSec) return;
    _save([for (final i in value) identical(i, item) ? i.asSynced : i]);
  }

  /// Takes over the account's list. Kept from this device are the titles in
  /// [open], and progress the account has not received.
  void merge(List<WatchHistoryItem> server, {Set<String> open = const {}}) {
    bool keep(WatchHistoryItem mine) {
      if (open.contains(mine.contentId)) return true;
      if (mine.synced || mine.positionMs <= 0) return false;
      final theirs = server.firstWhereOrNull((i) => i.contentId == mine.contentId);
      return theirs == null || mine.positionMs > theirs.positionMs;
    }

    final kept = value.where(keep).toList();
    final ids = {for (final i in kept) i.contentId};
    _save([...kept, for (final i in server) if (ids.add(i.contentId)) i]);
  }

  void restore(WatchHistoryItem item, int index) {
    if (find(item.contentId) != null) return;
    _save([...value]..insert(index.clamp(0, value.length), item));
  }
}
