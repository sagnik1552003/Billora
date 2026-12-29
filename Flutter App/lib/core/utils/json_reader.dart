/// Small, strict readers for untyped JSON (`Map<String, Object?>`).
///
/// The analyzer runs with `strict-casts`, so every value coming out of a
/// stored record or detection response is converted here exactly once, with a
/// [FormatException] that names the offending field instead of a
/// `type 'int' is not a subtype of type 'double'` crash deep in a widget.
library;

typedef Json = Map<String, Object?>;

extension JsonReader on Json {
  Json readMap(String key) {
    final value = this[key];
    if (value is Map) return value.cast<String, Object?>();
    throw FormatException(
        'Expected an object at "$key", got ${value.runtimeType}');
  }

  String readString(String key) {
    final value = this[key];
    if (value is String) return value;
    if (value is num) return value.toString();
    throw FormatException(
        'Expected a string at "$key", got ${value.runtimeType}');
  }

  String? readStringOrNull(String key) {
    final value = this[key];
    if (value == null) return null;
    if (value is String) return value;
    return value.toString();
  }

  /// Accepts ints, doubles and numeric strings — the hackathon data contains
  /// all three because different screens wrote prices differently.
  double readDouble(String key) {
    final value = readDoubleOrNull(key);
    if (value != null) return value;
    throw FormatException('Expected a number at "$key", got ${this[key]}');
  }

  double? readDoubleOrNull(String key) {
    final value = this[key];
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  int readInt(String key) {
    final value = this[key];
    if (value is int) return value;
    if (value is num && value == value.roundToDouble()) return value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw FormatException('Expected an integer at "$key", got $value');
  }

  List<Json> readMapList(String key) {
    final value = this[key];
    if (value == null) return const [];
    if (value is! List) {
      throw FormatException(
          'Expected a list at "$key", got ${value.runtimeType}');
    }
    return [
      for (final entry in value)
        if (entry is Map)
          entry.cast<String, Object?>()
        else
          throw FormatException(
              'Expected objects in "$key", got ${entry.runtimeType}'),
    ];
  }
}
