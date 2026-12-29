import '../config.dart';
import '../util/json.dart';
import '../util/text.dart';

/// News from the website: a title that was added, or an answer to a comment.
class AppNotification {
  const AppNotification({
    this.id = '', this.type = '', this.title, this.body, this.actor, this.link,
    this.read = true, this.createdAt,
  });
  factory AppNotification.fromJson(Json j) {
    final data = asMap(j['data']) ?? const {};
    final actor = asMap(j['actor']);
    return AppNotification(
      id: asString(j['id']),
      type: asString(j['type']),
      title: asStringOrNull(data['title']).orNull,
      body: asStringOrNull(data['body']).orNull,
      actor: actor == null
          ? null
          : asStringOrNull(actor['displayName']).orNull ?? asStringOrNull(actor['username']).orNull,
      link: switch (asStringOrNull(data['link']).orNull) {
        null => null,
        final link => _onSite(Uri.tryParse(link)),
      },
      read: j['readAt'] != null,
      createdAt: DateTime.tryParse(asString(j['createdAt']))?.toLocal(),
    );
  }

  final String id, type;
  final String? title, body, actor;

  /// A page of the website, never of another one.
  final Uri? link;
  final bool read;
  final DateTime? createdAt;

  static Uri? _onSite(Uri? link) {
    if (link == null) return null;
    final full = AppConfig.backendUri.resolveUri(link);
    return full.isScheme('https') && AppConfig.isBackendHost(full.host) ? full : null;
  }

  /// The film, series or episode it is about.
  ({bool series, String slug, int? season, int? episode})? get about =>
      switch (link?.pathSegments) {
        ['movie', final slug] => (series: false, slug: slug, season: null, episode: null),
        ['series', final slug] => (series: true, slug: slug, season: null, episode: null),
        ['series', final slug, 'season', final season] =>
          (series: true, slug: slug, season: int.tryParse(season), episode: null),
        ['series', final slug, 'season', final season, 'episode', final episode] =>
          (series: true, slug: slug, season: int.tryParse(season), episode: int.tryParse(episode)),
        _ => null,
      };
}

class NotificationPage {
  const NotificationPage({this.items = const [], this.next});
  factory NotificationPage.fromJson(Json j) => NotificationPage(
    items: asList(j['notifications'], AppNotification.fromJson),
    next: asStringOrNull(j['nextCursor']).orNull);
  final List<AppNotification> items;

  /// Asks for the page after this one; null on the last page.
  final String? next;
}
