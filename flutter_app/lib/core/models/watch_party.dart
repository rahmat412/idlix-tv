import '../config.dart';
import '../util/json.dart';
import '../util/text.dart';
import 'catalog.dart';

/// A room in which people watch the same title at the same time.
class PartyRoom {
  const PartyRoom({
    required this.id, this.contentId = '', this.contentType = 'movie', this.title = '',
    this.subtitle, this.slug, this.season, this.episode, this.backdropPath, this.host = '',
    this.people = 0, this.capacity = 0, this.isPrivate = false, this.isHost = false,
    this.isFull = false, this.hostPresent = true, this.status = 'active', this.startsAt,
    this.reconnectBy, this.hostId = '',
  });

  /// Updates leave out whose room it is, so [isHost] says what was known before.
  factory PartyRoom.fromJson(Json j, {bool isHost = false}) {
    final content = asMap(j['content']) ?? const {}, host = asMap(j['host']) ?? const {};
    final route = Uri.tryParse(asString(content['route']))?.pathSegments ?? const [];
    return PartyRoom(
      id: asString(j['id']),
      hostId: asString(j['hostId']),
      contentId: asString(content['id']),
      contentType: asString(content['type'], 'movie'),
      title: asString(content['title']),
      subtitle: asStringOrNull(content['subtitle']).orNull,
      slug: asStringOrNull(content['seriesSlug']).orNull ?? route.elementAtOrNull(1).orNull,
      season: asIntOrNull(content['seasonNumber']),
      episode: asIntOrNull(content['episodeNumber']),
      backdropPath: asStringOrNull(content['backdropPath']).orNull,
      host: asStringOrNull(host['displayName']).orNull ?? asString(host['username']),
      people: asInt(j['participantCount']),
      capacity: asInt(j['effectiveMaxParticipants']),
      isPrivate: asString(j['visibility']) == 'private',
      isHost: asBool(j['isHost'], isHost),
      isFull: asBool(j['isFullForGuests']),
      hostPresent: asBool(j['hostPresent'], true),
      status: asString(j['status'], 'active'),
      startsAt: _time(j['startsAt']),
      reconnectBy: _time(j['hostReconnectDeadlineAt']),
    );
  }

  final String id, hostId, contentId, contentType, title, host, status;
  final String? subtitle, slug, backdropPath;
  final int? season, episode;
  final int people, capacity;
  final bool isPrivate, isHost, isFull, hostPresent;
  final DateTime? startsAt;

  /// When the room closes unless the host is back.
  final DateTime? reconnectBy;

  bool get isEpisode => contentType == 'episode';
  bool get isLive => status == 'active';
  bool get isScheduled => status == 'scheduled';
  bool get hasEnded => !isLive && !isScheduled;
  String get backdropUrl => tmdbImage(backdropPath, 'w1280');
  String get link => '${AppConfig.origin}/watch-party/$id';

  static final _id =
      RegExp(r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', caseSensitive: false);

  /// The room a link leads to, or null when it is not a link to a room.
  static String? idIn(String text) {
    final link = text.trim();
    final id = _id.firstMatch(link)?.group(0)?.toLowerCase();
    return id == null || link.length == id.length || link.contains('/watch-party/') ? id : null;
  }

  static DateTime? _time(Object? v) => DateTime.tryParse(asString(v))?.toLocal();
}

class PartyRooms {
  const PartyRooms({this.rooms = const [], this.next});
  factory PartyRooms.fromJson(Json j) => PartyRooms(
    rooms: asList(j['rooms'], PartyRoom.fromJson), next: asStringOrNull(j['nextCursor']).orNull);
  final List<PartyRoom> rooms;

  /// Asks for the page after this one; null on the last page.
  final String? next;
}

/// Where the host's video was at [serverTime], by the clock of the server.
class PartyPlayback {
  const PartyPlayback({
    required this.positionMs, required this.playing, required this.serverTime,
    this.revision = 0,
  });

  static PartyPlayback? fromJson(Json? j, int serverTime) => j == null
      ? null
      : PartyPlayback(
          positionMs: ((double.tryParse(asString(j['positionSeconds'])) ?? 0) * 1000).round(),
          playing: asString(j['status']) == 'playing',
          serverTime: asInt(j['serverTime'], serverTime),
          revision: asInt(j['revision']));

  final int positionMs, serverTime, revision;
  final bool playing;

  int positionAt(int serverTime) =>
      playing ? positionMs + (serverTime - this.serverTime) : positionMs;
}

class PartyPerson {
  const PartyPerson({this.id = '', this.name = '', this.avatarUrl});
  factory PartyPerson.fromJson(Json j) => PartyPerson(
    id: asString(j['id']),
    name: asStringOrNull(j['displayName']).orNull ?? asString(j['username']),
    avatarUrl: avatarUrlOf(j['avatar']));
  final String id, name;
  final String? avatarUrl;
}

enum PartyMessageState { sending, sent, failed }

class PartyMessage {
  const PartyMessage({
    required this.key, required this.text, required this.author,
    this.state = PartyMessageState.sent,
  });

  static PartyMessage? fromJson(Json j) {
    final text = asString(j['content']).trim();
    return text.isEmpty
        ? null
        : PartyMessage(
            key: asStringOrNull(j['clientMessageId']).orNull ?? asString(j['id']),
            text: text, author: PartyPerson.fromJson(asMap(j['author']) ?? const {}));
  }

  /// Chosen by whoever wrote it, so that sending it twice shows it once.
  final String key;
  final String text;
  final PartyPerson author;
  final PartyMessageState state;

  PartyMessage as(PartyMessageState state) =>
      PartyMessage(key: key, text: text, author: author, state: state);
}
