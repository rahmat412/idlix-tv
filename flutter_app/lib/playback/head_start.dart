import 'dart:async';

import '../core/models/catalog.dart';
import '../core/repository/idlix_repository.dart';
import '../core/store/watch_history_store.dart';
import '../core/util/text.dart';

/// The website makes everyone wait before a video may start. Asking for it
/// early lets that time pass while the viewer still reads.
abstract final class HeadStart {
  /// Replaced in tests.
  static Future<void> Function(String contentType, String contentId) ask =
      IdlixRepository.instance.prepare;

  static void video(String contentType, String contentId) =>
      unawaited(ask(contentType, contentId));

  /// For a Play button outside the title's own page.
  static Future<void> title(MediaItem m) async {
    if (!m.isSeries) return ask('movie', m.id);
    if (m.episode != null) return ask('episode', m.id);
    final watched = WatchHistoryStore.instance.value.firstWhereOrNull(
      (i) => i.contentType == 'episode' && i.slug == m.slug);
    // Which episode follows is only known once its page has loaded.
    if (watched != null && !watched.isUnfinished) return;
    final id = watched?.contentId ??
        (await IdlixRepository.instance.seriesDetail(m.slug))?.defaultSeason?.episodes.firstOrNull?.id;
    if (id != null) await ask('episode', id);
  }
}
