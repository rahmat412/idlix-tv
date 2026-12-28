import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:idlix/core/models/watch_history_item.dart';
import 'package:idlix/core/net/api_client.dart';
import 'package:idlix/core/repository/watch_progress_api.dart';
import 'package:idlix/core/util/json.dart';

WatchHistoryItem serverTitle(String id, int seconds) => WatchHistoryItem.fromServer({
  'id': id, 'contentType': 'movie', 'title': id, 'slug': id,
  'progress': seconds, 'duration': 6000,
});

/// The account's history, held in memory.
class FakeProgressApi implements WatchProgressApi {
  List<WatchHistoryItem> titles = [];
  final positions = <String, ServerProgress>{};
  final sent = <Json>[];
  final removed = <String>[];
  int lists = 0, cleared = 0;
  bool failing = false;

  /// Holds back lists, which were made before they are held.
  Completer<void>? gate;

  /// The next answers to progress: a status, or the body of a success.
  List<Object> answers = [];

  void _check() {
    if (failing) throw const SocketException('offline');
  }

  @override
  Future<List<WatchHistoryItem>> list() async {
    lists++;
    _check();
    final now = [...titles];
    await gate?.future;
    return now;
  }

  @override
  Future<ServerProgress> read(String type, String id) async {
    _check();
    return positions[id] ?? const ServerProgress();
  }

  @override
  Future<ApiResponse> update(Json progress) async {
    _check();
    sent.add(progress);
    final answer = answers.isEmpty ? 200 : answers.removeAt(0);
    await null;
    return ApiResponse(
      answer is int ? answer : 200, Uri(), answer is int ? '{}' : jsonEncode(answer));
  }

  @override
  Future<void> remove(String type, String id) async {
    _check();
    removed.add('$type/$id');
    titles.removeWhere((i) => i.contentId == id);
  }

  @override
  Future<void> clear() async {
    _check();
    cleared++;
    titles.clear();
  }
}
