import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import '../models/playback.dart';
import '../models/subdl.dart';
import '../net/api_client.dart';
import '../store/prefs.dart';
import '../util/json.dart';
import '../util/subdl_title_cleaner.dart';
import '../util/text.dart';

class SubdlRepository {
  SubdlRepository._();
  static final instance = SubdlRepository._();

  static const _keyApiKey = 'custom_subdl_api_key';
  static const _keyUseDefault = 'use_default_subdl_api_key';
  static final _endpoint = Uri.parse('https://api.subdl.com/api/v1/subtitles');

  static String _sanitize(String? raw) {
    final t = raw?.trim() ?? '';
    return t == AppConfig.subdlDefaultApiKey ? '' : t;
  }

  String get customApiKey => _sanitize(Prefs.instance.getString(_keyApiKey));
  bool get usesDefaultKey =>
      customApiKey.isEmpty || (Prefs.instance.getBool(_keyUseDefault) ?? false);
  String get _apiKey => usesDefaultKey ? AppConfig.subdlDefaultApiKey : customApiKey;

  void setConfig({required bool useDefault, String? customKey}) {
    final key = _sanitize(customKey ?? customApiKey);
    Prefs.instance.setString(_keyApiKey, key);
    Prefs.instance.setBool(_keyUseDefault, useDefault || key.isEmpty);
  }

  static Uri buildSearchUri(SubdlQuery q, String apiKey) {
    final isTv = q.type == 'tv' || q.season != null;
    return _endpoint.replace(queryParameters: {
      'api_key': apiKey,
      'languages': q.languages,
      // The most specific identifier wins.
      if ((q.sdId ?? 0) > 0)
        'sd_id': '${q.sdId}'
      else if ((q.tmdbId ?? 0) > 0)
        'tmdb_id': '${q.tmdbId}'
      else if (q.imdbId.isNotBlank)
        'imdb_id': q.imdbId!.trim()
      else if (q.filmName.isNotBlank)
        'film_name': q.filmName!.trim(),
      if ((q.year ?? 0) > 0) 'year': '${q.year}',
      'type': isTv ? 'tv' : 'movie',
      if (isTv && q.season != null) 'season_number': '${q.season}',
      if (isTv && q.episode != null) 'episode_number': '${q.episode}',
    });
  }

  Future<SubdlSearchResult> search(SubdlQuery query) async {
    final ApiResponse r;
    try {
      r = await ApiClient.instance.get(buildSearchUri(query, _apiKey));
    } catch (e) {
      return const SubdlFailure(SubdlErrorReason.network);
    }
    if (!r.ok) {
      return SubdlFailure(switch (r.status) {
        401 || 403 => SubdlErrorReason.invalidKey,
        429 => SubdlErrorReason.quota,
        _ => SubdlErrorReason.http,
      }, 'HTTP ${r.status}');
    }
    try {
      return parseResult(r.json);
    } catch (_) {
      return const SubdlFailure(SubdlErrorReason.parse);
    }
  }

  static SubdlSearchResult parseResult(Json json) {
    final subs = asList(json['subtitles'], SubdlSubtitle.fromJson);
    final candidates = asList(json['results'], SubdlItem.fromJson);
    if (subs.isNotEmpty) return SubdlFound(subs, candidates);
    final error = asString(json['error']);
    if (!asBool(json['status']) && error.isNotBlank) {
      final e = error.toLowerCase();
      if (e.contains('key') || e.contains('auth')) {
        return SubdlFailure(SubdlErrorReason.invalidKey, error);
      }
      if (e.contains('limit') || e.contains('quota')) {
        return SubdlFailure(SubdlErrorReason.quota, error);
      }
    }
    return SubdlNotFound(candidates);
  }

  Future<SubdlTestResult> test({required bool useDefault, String customKey = ''}) async {
    final key = useDefault ? AppConfig.subdlDefaultApiKey : customKey.trim();
    if (key.isEmpty) return const SubdlTestEmptyKey();
    try {
      final r = await ApiClient.instance.get(
        _endpoint.replace(queryParameters: {'api_key': key, 'film_name': 'Avatar'}),
      );
      if (!r.ok) return SubdlTestHttp(r.status);
      final json = r.json;
      return asBool(json['status'])
          ? SubdlTestOk(asList(json['subtitles'], SubdlSubtitle.fromJson).length)
          : const SubdlTestQuota();
    } on FormatException {
      return const SubdlTestQuota();
    } catch (_) {
      return const SubdlTestNetwork(null);
    }
  }

  /// Best-effort lookup when the stream lacks the viewer's language.
  Future<SubtitleTrack?> fetchForLanguage({
    required String title,
    required String type,
    required String lang,
  }) async {
    final cleaned = SubdlTitleCleaner.clean(title);
    final indonesian = lang == 'id';
    final episode = RegExp(r'S(\d+)E(\d+)').firstMatch(title);
    final result = await search(SubdlQuery(
      filmName: type == 'tv' ? title.split(' - ').first.trim() : cleaned.title,
      year: cleaned.year,
      type: type,
      season: int.tryParse(episode?.group(1) ?? ''),
      episode: int.tryParse(episode?.group(2) ?? ''),
      languages: indonesian ? 'ID' : 'EN',
    ));
    if (result is! SubdlFound) return null;
    final subs = result.subtitles;
    final match = subs.firstWhereOrNull((s) => indonesian ? s.isIndonesian : s.isEnglish);
    return download(match ?? subs.first);
  }

  Future<SubtitleTrack?> download(SubdlSubtitle sub) async {
    try {
      final bytes = await ApiClient.instance.fetchBytes(
        Uri.parse(sub.downloadUrl), maxBytes: 16 << 20);
      final entry = ZipDecoder().decodeBytes(bytes).files.firstWhereOrNull(
        (f) => f.isFile && RegExp(r'\.(srt|vtt)$', caseSensitive: false).hasMatch(f.name));
      if (entry == null) return null;
      final dir = Directory(p.join((await getTemporaryDirectory()).path, 'subtitles'));
      await dir.create(recursive: true);
      final code = sub.isIndonesian ? 'id' : (sub.language?.toLowerCase() ?? 'en');
      // The archive's own file name is never used as a path.
      final file = File(p.join(
        dir.path,
        'subdl_${code.replaceAll(RegExp('[^a-z]'), '')}_'
        '${DateTime.now().millisecondsSinceEpoch}${p.extension(entry.name).toLowerCase()}',
      ));
      await file.writeAsBytes(entry.content as List<int>);
      final author = sub.author.isBlank ? '' : ' (${sub.author})';
      return SubtitleTrack(
        lang: code,
        label: '${sub.isIndonesian ? 'Indonesian' : 'English'} [SubDL]$author',
        path: file.uri.toString(),
      );
    } catch (_) {
      return null;
    }
  }

}
