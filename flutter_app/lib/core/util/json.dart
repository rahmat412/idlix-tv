/// Tolerant JSON readers: the backend is loose about numbers vs strings and
/// frequently omits fields, so nothing here ever throws.
typedef Json = Map<String, dynamic>;

Json? asMap(Object? v) => v is Map ? v.cast<String, dynamic>() : null;

String? asStringOrNull(Object? v) => switch (v) {
  null => null,
  String s => s,
  num n => n.toString(),
  bool b => b.toString(),
  _ => v.toString(),
};

String asString(Object? v, [String fallback = '']) =>
    asStringOrNull(v) ?? fallback;

int? asIntOrNull(Object? v) => switch (v) {
  int i => i,
  double d => d.isFinite ? d.toInt() : null,
  String s => int.tryParse(s.trim()) ?? double.tryParse(s.trim())?.toInt(),
  _ => null,
};

int asInt(Object? v, [int fallback = 0]) => asIntOrNull(v) ?? fallback;

bool? asBoolOrNull(Object? v) => switch (v) {
  bool b => b,
  String s when s.toLowerCase() == 'true' => true,
  String s when s.toLowerCase() == 'false' => false,
  _ => null,
};

bool asBool(Object? v, [bool fallback = false]) => asBoolOrNull(v) ?? fallback;

List<T> asList<T>(Object? v, T Function(Json) parse) {
  if (v is! List) return const [];
  return [
    for (final e in v)
      if (e is Map) parse(e.cast<String, dynamic>()),
  ];
}

List<String> asStringList(Object? v) =>
    v is List ? [for (final e in v) if (e != null) e.toString()] : const [];

Json withoutNulls(Json map) =>
    {for (final e in map.entries) if (e.value != null) e.key: e.value};
