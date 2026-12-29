/// Build-time configuration.
///
/// Override with `--dart-define=BACKEND_BASE_URL=https://host` so that changing
/// the backend mirror never requires touching source code.
abstract final class AppConfig {
  static const String backendBaseUrl = String.fromEnvironment(
    'BACKEND_BASE_URL',
    defaultValue: 'https://z4.idlixku.com',
  );

  static const String subdlDefaultApiKey = String.fromEnvironment(
    'SUBDL_API_KEY',
    defaultValue: 'subdl__VuGBV3ExlH8tW68l4wVEIsk6Mfnaxq1_FiONFN8Yg0',
  );

  static const String releasesIniUrl = String.fromEnvironment(
    'RELEASES_INI_URL',
    defaultValue: '$releasesUrl/download/releases.ini',
  );

  /// The page of the newest release.
  static const String releasesUrl = 'https://github.com/rahmat412/idlix-tv/releases/latest';

  /// Browser-like user agent the CDN expects for playlists and segments.
  static const String cdnUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36';

  static final Uri backendUri = Uri.parse(backendBaseUrl);
  static final String origin = backendUri.origin;

  /// True for the configured backend and its sibling mirrors (same
  /// registrable domain, e.g. `z2.` and `z4.`).
  static bool isBackendHost(String host) {
    final base = _registrable(backendUri.host);
    final h = host.toLowerCase();
    return h == base || h.endsWith('.$base');
  }

  static String _registrable(String host) {
    final labels = host.toLowerCase().split('.');
    if (labels.length <= 2) return host.toLowerCase();
    return labels.sublist(labels.length - 2).join('.');
  }
}
