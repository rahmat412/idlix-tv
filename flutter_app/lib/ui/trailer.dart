import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'trailer_page.dart';

/// Plays a YouTube trailer inside the app. Other links, and Linux, which has no
/// web view inside the window, use the browser. False when nothing opened.
Future<bool> openTrailer(BuildContext context, {required String title, required String url}) async {
  final video = defaultTargetPlatform == TargetPlatform.linux ? null : youTubeId(url);
  if (video == null) return openOutside(url);
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => TrailerPage(title: title, video: video)));
  return true;
}

Future<bool> openOutside(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('Link not opened: ${e.runtimeType}');
    return false;
  }
}

/// The video's id from any of YouTube's link forms.
String? youTubeId(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final path = uri.pathSegments;
  final id = switch (uri.host.replaceFirst(RegExp(r'^(www|m)\.'), '')) {
    'youtu.be' => path.firstOrNull,
    'youtube.com' || 'youtube-nocookie.com' =>
      uri.queryParameters['v'] ??
      (path.length > 1 && const {'embed', 'shorts', 'v'}.contains(path.first) ? path[1] : null),
    _ => null,
  };
  return id != null && RegExp(r'^[\w-]{11}$').hasMatch(id) ? id : null;
}
