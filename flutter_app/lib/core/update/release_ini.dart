enum AppPlatform {
  tv('TV'),
  mobile('Mobile');

  const AppPlatform(this.section);
  final String section;
}

abstract final class ReleaseIni {
  static ({String version, String link})? parse(String content, AppPlatform platform) {
    String? section, version, link;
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
      }
    }
    if ((version ?? '').isEmpty || (link ?? '').isEmpty) return null;
    return (version: version!, link: link!);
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

  /// The published version is authoritative: any mismatch offers an update,
  /// which also allows rolling a bad release back.
  static bool isUpdateRequired(String current, String remote) {
    final r = normalize(remote);
    return r.isNotEmpty && normalize(current).toLowerCase() != r.toLowerCase();
  }
}
