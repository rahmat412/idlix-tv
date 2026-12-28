import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a trailer in YouTube or the browser. False when nothing could open it.
Future<bool> openTrailer(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('Trailer not opened: ${e.runtimeType}');
    return false;
  }
}
