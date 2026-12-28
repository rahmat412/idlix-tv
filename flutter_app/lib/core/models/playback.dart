import '../util/json.dart';

class PlaybackVerification {
  const PlaybackVerification({this.siteKey = '', this.action = 'play'});
  factory PlaybackVerification.fromJson(Json j) => PlaybackVerification(
    siteKey: asString(j['siteKey']),
    action: asString(j['action'], 'play'),
  );
  final String siteKey, action;
}

class PlayInfo {
  const PlayInfo({
    this.gateToken = '',
    this.serverNow = 0,
    this.unlockAt = 0,
    this.verification,
  });
  factory PlayInfo.fromJson(Json j) {
    final v = asMap(j['verification']);
    return PlayInfo(
      gateToken: asString(j['gateToken']),
      serverNow: asInt(j['serverNow']),
      unlockAt: asInt(j['unlockAt']),
      verification: v == null ? null : PlaybackVerification.fromJson(v),
    );
  }
  final String gateToken;
  final int serverNow, unlockAt;
  final PlaybackVerification? verification;
}

class ClaimResponse {
  const ClaimResponse({
    this.kind = '',
    this.claim = '',
    this.redeemUrl = '',
    this.videoId = '',
    this.title = '',
    this.durationSec = 0,
    this.viewerTier = 'guest',
    this.maxHeight = 720,
    this.remainingMs = 0,
    this.progressToken = '',
    this.playbackSessionId = '',
  });
  factory ClaimResponse.fromJson(Json j) => ClaimResponse(
    kind: asString(j['kind']),
    claim: asString(j['claim']),
    redeemUrl: asString(j['redeemUrl']),
    videoId: asString(j['videoId']),
    title: asString(j['title']),
    durationSec: asInt(j['durationSec']),
    viewerTier: asString(j['viewerTier'], 'guest'),
    maxHeight: asInt(j['maxHeight'], 720),
    remainingMs: asInt(j['remainingMs']),
    progressToken: asString(j['progressToken']),
    playbackSessionId: asString(j['playbackSessionId']),
  );
  final String kind, claim, redeemUrl, videoId, title, viewerTier;

  /// Needed to save progress to the account; empty for guests.
  final String progressToken, playbackSessionId;
  final int durationSec, maxHeight, remainingMs;
}

class ApiError {
  const ApiError({
    this.error = '',
    this.code = '',
    this.scope,
    this.retryAfter,
    this.siteKey,
    this.limit,
    this.currentCount,
  });
  factory ApiError.fromJson(Json j) => ApiError(
    error: asString(j['error']),
    code: asString(j['code']),
    scope: asStringOrNull(j['scope']),
    retryAfter: asIntOrNull(j['retryAfter']),
    siteKey: asStringOrNull(j['siteKey']),
    limit: asIntOrNull(j['limit']),
    currentCount: asIntOrNull(j['currentCount']),
  );
  final String error, code;
  final String? scope, siteKey;
  final int? retryAfter, limit, currentCount;
}

/// Shown to the viewer, who completes the check themselves.
class VerificationChallenge {
  const VerificationChallenge({
    required this.siteKey,
    required this.originUrl,
    this.action = 'play',
  });
  final String siteKey, action, originUrl;
}

class SubtitleTrack {
  const SubtitleTrack({this.lang = 'id', this.label = 'Indonesian', this.path = ''});
  factory SubtitleTrack.fromJson(Json j) => SubtitleTrack(
    lang: asString(j['lang'], 'id'),
    label: asString(j['label'], 'Indonesian'),
    path: asString(j['path']),
  );
  final String lang, label, path;
  Json toJson() => {'lang': lang, 'label': label, 'path': path};

  /// Preferred language first, then the other supported one, then anything.
  static SubtitleTrack? pickDefault(List<SubtitleTrack> tracks, String preferred) {
    final fallback = preferred == 'id' ? 'en' : 'id';
    for (final lang in [preferred, fallback]) {
      for (final t in tracks) {
        if (t.lang.toLowerCase() == lang) return t;
      }
    }
    return tracks.isEmpty ? null : tracks.first;
  }

  @override
  bool operator ==(Object other) =>
      other is SubtitleTrack && other.lang == lang && other.label == label && other.path == path;
  @override
  int get hashCode => Object.hash(lang, label, path);
}

/// A stream ready for the player.
class ResolvedPlayback {
  const ResolvedPlayback({
    this.title = '',
    this.hlsMasterUrl = '',
    this.subtitles = const [],
    this.durationSec = 0,
    this.videoId = '',
    this.viewerTier = 'guest',
    this.maxHeight = 720,
    this.issuedAt,
    this.progressToken = '',
    this.playbackSessionId = '',
  });
  factory ResolvedPlayback.fromJson(Json j) => ResolvedPlayback(
    title: asString(j['title']),
    hlsMasterUrl: asString(j['hlsMasterUrl']),
    subtitles: asList(j['subtitles'], SubtitleTrack.fromJson),
    durationSec: asInt(j['durationSec']),
    videoId: asString(j['videoId']),
    viewerTier: asString(j['viewerTier'], 'guest'),
    maxHeight: asInt(j['maxHeight'], 720),
    issuedAt: DateTime.now(),
  );
  ResolvedPlayback _copy({
    String? url, List<SubtitleTrack>? subs, DateTime? issuedAt,
    String? progressToken, String? playbackSessionId,
  }) => ResolvedPlayback(
    title: title, hlsMasterUrl: url ?? hlsMasterUrl, subtitles: subs ?? subtitles,
    durationSec: durationSec, videoId: videoId, viewerTier: viewerTier,
    maxHeight: maxHeight, issuedAt: issuedAt ?? this.issuedAt,
    progressToken: progressToken ?? this.progressToken,
    playbackSessionId: playbackSessionId ?? this.playbackSessionId,
  );
  ResolvedPlayback withSubtitles(List<SubtitleTrack> subs) => _copy(subs: subs);

  /// The same video under a newer address.
  ResolvedPlayback withAddress(String url, DateTime issuedAt) =>
      _copy(url: url, issuedAt: issuedAt);

  /// The same video under the address of [fresh]; progress is saved with the
  /// newer token from then on.
  ResolvedPlayback renewedBy(ResolvedPlayback fresh, DateTime issuedAt) => _copy(
    url: fresh.hlsMasterUrl, issuedAt: issuedAt,
    progressToken: fresh.progressToken, playbackSessionId: fresh.playbackSessionId,
  );

  final String title, hlsMasterUrl, videoId, viewerTier;
  final List<SubtitleTrack> subtitles;
  final int durationSec, maxHeight;

  /// Allow saving progress to the account; empty when that is not possible.
  final String progressToken, playbackSessionId;

  /// When the CDN address was handed out. It is refused [addressLifetime] later.
  final DateTime? issuedAt;
  static const addressLifetime = Duration(minutes: 60);
}
