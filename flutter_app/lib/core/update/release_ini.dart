enum AppPlatform {
  tv('TV'),
  mobile('Mobile'),
  ios('iOS'),
  macos('macOS'),
  windows('Windows'),
  linux('Linux');

  const AppPlatform(this.section);
  final String section;
}

/// [sha256] is the checksum of the file behind [link].
typedef Release = ({String version, String link, String sha256});

/// The list of the newest files, one section for each kind of app.
abstract final class ReleaseIni {
  static Release? parse(String content, AppPlatform platform) {
    String? section, version, link, sha256;
    for (final raw in content.replaceFirst('\uFEFF', '').split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith(';')) continue;
      if (line.startsWith('[') && line.endsWith(']')) {
        section = line.substring(1, line.length - 1).trim().toLowerCase();
        continue;
      }
      final eq = line.indexOf('=');
      if (section != platform.section.toLowerCase() || eq <= 0) continue;
      final value = _unquote(line.substring(eq + 1).trim());
      switch (line.substring(0, eq).trim().toLowerCase()) {
        case 'version':
          version = value;
        case 'link':
          link = value;
        case 'sha256':
          sha256 = value.toLowerCase();
      }
    }
    if (version == null || link == null || sha256 == null) return null;
    if (Uri.tryParse(link)?.scheme != 'https') return null;
    return (version: normalize(version), link: link, sha256: sha256);
  }

  static String _unquote(String v) {
    for (final q in const ['"', "'"]) {
      if (v.length >= 2 && v.startsWith(q) && v.endsWith(q)) {
        return v.substring(1, v.length - 1).trim();
      }
    }
    return v;
  }

  static String normalize(String v) => v.trim().replaceFirst(RegExp('^[vV]'), '').trim();

  static int compare(String a, String b) {
    List<int> parts(String v) => [
      for (final s in normalize(v).split('.'))
        int.tryParse(s.replaceAll(RegExp(r'\D'), '')) ?? 0,
    ];
    final x = parts(a), y = parts(b);
    for (var i = 0; i < x.length || i < y.length; i++) {
      final d = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
      if (d != 0) return d;
    }
    return 0;
  }

  /// Only a newer version is an update. This app's own releases can be ahead of
  /// the published list, and must not be replaced by something older.
  static bool isUpdateRequired(String current, String remote) => compare(remote, current) > 0;
}
