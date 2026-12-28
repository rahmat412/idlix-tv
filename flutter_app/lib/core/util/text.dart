extension BlankString on String? {
  bool get isBlank => this == null || this!.trim().isEmpty;
  bool get isNotBlank => !isBlank;

  /// The string itself, or null when blank.
  String? get orNull => isBlank ? null : this;
}

extension CaseInsensitive on String {
  bool equalsIgnoreCase(String? other) =>
      other != null && toLowerCase() == other.toLowerCase();

  String substringBefore(String delimiter) {
    final i = indexOf(delimiter);
    return i < 0 ? this : substring(0, i);
  }

  String substringAfter(String delimiter, [String? missing]) {
    final i = indexOf(delimiter);
    return i < 0 ? (missing ?? this) : substring(i + delimiter.length);
  }
}

extension FirstWhereOrNull<E> on Iterable<E> {
  E? firstWhereOrNull(bool Function(E) test) {
    for (final e in this) {
      if (test(e)) return e;
    }
    return null;
  }

  E? get firstOrNull => isEmpty ? null : first;
}
