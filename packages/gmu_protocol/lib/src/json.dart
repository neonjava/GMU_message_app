typedef Json = Map<String, Object?>;

/// Small typed readers, so a malformed payload fails with the field's name
/// instead of a bare cast error.
extension JsonRead on Json {
  T read<T>(String key) {
    final value = this[key];
    if (value is T) return value;
    // JSON has one number type: 3.0 may arrive where an int is expected.
    if (0 is T && value is double && value == value.roundToDouble()) {
      return value.toInt() as T;
    }
    throw FormatException('Field "$key" should be $T, got $value');
  }

  DateTime readTime(String key) => DateTime.parse(read<String>(key)).toUtc();

  DateTime? readTimeOrNull(String key) =>
      this[key] == null ? null : readTime(key);

  List<T> readList<T>(String key, T Function(Json) convert) => [
    for (final item in read<List<Object?>>(key)) convert(item! as Json),
  ];
}

String? encodeTime(DateTime? time) => time?.toUtc().toIso8601String();
