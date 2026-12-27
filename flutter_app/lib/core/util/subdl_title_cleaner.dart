class CleanedTitle {
  const CleanedTitle(this.title, [this.year]);
  final String title;
  final int? year;
}

abstract final class SubdlTitleCleaner {
  static final _yearParens = RegExp(r'\s*[\(\[]\s*(\d{4})\s*[\)\]]\s*');
  static final _yearAtEnd = RegExp(r'\b(19\d{2}|20\d{2})\b\s*$');
  static final _noise = [
    r'\bseason\s*\d+\b',
    r'\bs\d+\s*e\d+\b',
    r'\bs\d+\b',
    r'\bepisode\s*\d+\b',
    r'\beps?\.?\s*\d+\b',
    r'\bsub\s*indo\b',
    r'\bsubtitle\s*indonesia\b',
    r'\[\s*(?:hd|cam|web-?dl|bluray|dvdrip|1080p|720p|480p)\s*\]',
    r'\(\s*(?:hd|cam|web-?dl|bluray|dvdrip|1080p|720p|480p)\s*\)',
  ].map((p) => RegExp(p, caseSensitive: false)).toList();
  static final _trailingDash =
      RegExp(r'\s*-\s*(?:episode|season|eps)?\s*\d*\s*$', caseSensitive: false);
  static final _edges = RegExp(r'^[ \-:_]+|[ \-:_]+$');

  static CleanedTitle clean(String rawTitle) {
    var text = rawTitle.trim();
    int? year;
    final match = _yearParens.firstMatch(text) ?? _yearAtEnd.firstMatch(text);
    if (match != null) {
      year = int.tryParse(match.group(1)!);
      text = text.replaceRange(match.start, match.end, ' ').trim();
    }
    for (final pattern in _noise) {
      text = text.replaceAll(pattern, ' ');
    }
    text = text.replaceAll(_trailingDash, '');
    final cleaned =
        text.replaceAll(RegExp(r'\s+'), ' ').replaceAll(_edges, '');
    return CleanedTitle(cleaned.isEmpty ? rawTitle.trim() : cleaned, year);
  }
}
