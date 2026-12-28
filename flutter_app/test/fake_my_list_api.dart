import 'dart:async';
import 'dart:io';

import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/repository/my_list_api.dart';

/// The account's list, held in memory.
class FakeMyListApi implements MyListApi {
  List<MediaItem> titles = [];
  final sent = <String>[];
  int lists = 0;
  bool failing = false, evicting = false;
  int? limit;

  /// Holds back answers.
  Completer<void>? gate;

  @override
  Future<List<MediaItem>> list(String username) async {
    lists++;
    final now = [...titles];
    await gate?.future;
    if (failing) throw const SocketException('offline');
    return now;
  }

  @override
  Future<bool> save(MediaItem title, {required bool saved}) async {
    sent.add('${saved ? '+' : '-'}${title.id}');
    await gate?.future;
    if (failing) throw const SocketException('offline');
    if (saved && titles.length >= (limit ?? 1000)) throw ListFullException(limit!);
    titles.removeWhere((m) => m.slug == title.slug);
    if (saved) titles.insert(0, title);
    if (evicting) titles.removeLast();
    return evicting;
  }
}
