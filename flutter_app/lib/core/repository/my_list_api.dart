import 'dart:math' as math;

import '../models/catalog.dart';
import '../net/api_client.dart';
import '../util/json.dart';
import '../util/text.dart';

/// The account's plan allows no more titles.
class ListFullException implements Exception {
  const ListFullException(this.limit);
  final int limit;
}

/// One of the signed-in account's lists on the server: its "watchlist" or its favourites.
class MyListApi {
  const MyListApi() : _favourites = false;
  const MyListApi.favourites() : _favourites = true;

  final bool _favourites;
  static const _pageSize = 24, _maxPages = 50;
  ApiClient get _api => ApiClient.instance;

  Future<List<MediaItem>> list(String username) async {
    final path = '/api/users/${Uri.encodeComponent(username.toLowerCase())}'
        '/${_favourites ? 'favourites' : 'watchlist'}';
    final items = <MediaItem>[];
    var pages = 1;
    for (var page = 1; page <= pages; page++) {
      final r = await _api.get(_api.url(path, {'page': page, 'limit': _pageSize}));
      if (!r.ok) throw HttpStatusException(r.status);
      final j = r.json;
      if (j['data'] is! List) throw const FormatException('Expected a list of titles');
      items.addAll(asList(j['data'], MediaItem.fromLibrary).where((m) => m.slug.isNotBlank));
      pages = math.min(asInt(j['totalPages'], 1), _maxPages);
    }
    return items;
  }

  /// True when the server took other titles off the list to make room.
  Future<bool> save(MediaItem title, {required bool saved}) async {
    final uri = _api.url(_favourites ? '/api/watchlist/favourite' : '/api/watchlist');
    final body = {
      if (!_favourites) 'contentType': title.isSeries ? 'tv_series' : 'movie',
      title.isSeries ? 'tvSeriesId' : 'movieId': title.id,
    };
    final r = await (saved ? _api.post(uri, body) : _api.delete(uri, body));
    if (r.ok) return r.body.isNotBlank && r.json['evicted'] != null;
    if (!saved && r.status == 404) return false;
    final error = r.error, limit = error?.limit;
    if (error?.code == 'LIST_FULL' && limit != null) throw ListFullException(limit);
    throw HttpStatusException(r.status);
  }
}
