import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/store/player_appearance_store.dart';
import 'package:idlix/core/store/player_settings_store.dart';
import 'package:idlix/core/store/prefs.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> resetStores() async {
  SharedPreferences.setMockInitialValues({});
  await Prefs.init();
  await Prefs.instance.clear();
  WatchHistoryStore.instance.useAccount(null);
  PlayerSettingsStore.instance.load();
  PlayerAppearanceStore.instance.load();
}

List<MediaItem> titles(String prefix, int n, {String type = 'movie'}) => [
  for (var i = 1; i <= n; i++)
    MediaItem(
      id: '$prefix$i', title: '$prefix $i', slug: '$prefix-$i', contentType: type,
      voteAverage: '7.5', quality: 'HD'),
];
