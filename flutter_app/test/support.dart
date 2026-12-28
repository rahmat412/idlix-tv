import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/repository/idlix_repository.dart';
import 'package:idlix/core/repository/my_list.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/store/player_appearance_store.dart';
import 'package:idlix/core/store/player_settings_store.dart';
import 'package:idlix/core/store/prefs.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_my_list_api.dart';

Future<void> resetStores() async {
  SharedPreferences.setMockInitialValues({});
  await Prefs.init();
  await Prefs.instance.clear();
  WatchHistoryStore.instance.useAccount(null);
  PlayerSettingsStore.instance.load();
  PlayerAppearanceStore.instance.load();
}

/// Signs in to an account whose list is [api].
void useMyList(FakeMyListApi api) {
  final list = MyList.instance = MyList(api: api)..start();
  AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u', username: 'u'));
  addTearDown(() {
    AuthSessionStore.instance.setGuest();
    list.dispose();
    MyList.instance = MyList();
  });
}

/// Knows one film.
class FilmRepository implements IdlixRepository {
  @override
  Future<MovieDetail?> movieDetail(String slug) async =>
      MovieDetail(id: 'f', title: 'Film', slug: slug);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<MediaItem> titles(String prefix, int n, {String type = 'movie'}) => [
  for (var i = 1; i <= n; i++)
    MediaItem(
      id: '$prefix$i', title: '$prefix $i', slug: '$prefix-$i', contentType: type,
      voteAverage: '7.5', quality: 'HD'),
];
