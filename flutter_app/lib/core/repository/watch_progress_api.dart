import '../models/watch_history_item.dart';
import '../net/api_client.dart';
import '../util/json.dart';
import '../util/text.dart';

/// Where the account left a title. [durationSec] is 0 when it has no record.
class ServerProgress {
  const ServerProgress({this.progressSec = 0, this.durationSec = 0, this.startOver = false});
  factory ServerProgress.fromJson(Json j) => ServerProgress(
    progressSec: asInt(j['progress']),
    durationSec: asInt(j['duration']),
    startOver: asBool(j['completed']) || asBool(j['nearEnd']) || asBool(j['belowMin']),
  );
  final int progressSec, durationSec;

  /// Finished, or hardly begun.
  final bool startOver;

  bool get exists => durationSec > 0;
  int get resumeMs => startOver ? 0 : progressSec * 1000;
}

/// The signed-in account's watch history on the server.
class WatchProgressApi {
  const WatchProgressApi();

  static const _path = '/api/watch-progress';
  ApiClient get _api => ApiClient.instance;

  Uri _title(String type, String id) => _api.url('$_path/$type/${Uri.encodeComponent(id)}');

  Future<List<WatchHistoryItem>> list() async {
    final r = _checked(await _api.get(_api.url(_path)));
    final items = r.json['items'];
    if (items is! List) throw const FormatException('Expected a list of titles');
    return [
      for (final i in asList(items, WatchHistoryItem.fromServer)) if (i.contentId.isNotBlank) i,
    ];
  }

  Future<ServerProgress> read(String type, String id) async {
    final r = await _api.get(_title(type, id));
    if (r.status == 404) return const ServerProgress();
    return ServerProgress.fromJson(_checked(r).json);
  }

  Future<ApiResponse> update(Json progress) => _api.patch(_api.url(_path), progress);

  Future<void> remove(String type, String id) async {
    final r = await _api.delete(_title(type, id));
    if (r.status != 404) _checked(r);
  }

  /// The server also forgets recent activity and what is marked as watched.
  Future<void> clear() async => _checked(await _api.delete(_api.url('/api/auth/me/watch-history')));

  static ApiResponse _checked(ApiResponse r) => r.ok ? r : throw HttpStatusException(r.status);
}
