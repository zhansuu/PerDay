/// User-entered dates are calendar dates, independent of device timezone.
DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String dateKey(DateTime value) {
  final date = dateOnly(value);
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

DateTime parseDate(Object? value, String field) {
  if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    throw FormatException('$field 必须是 YYYY-MM-DD 日期');
  }
  final parts = value.split('-').map(int.parse).toList();
  final result = DateTime(parts[0], parts[1], parts[2]);
  if (parts[0] < 1 ||
      result.year != parts[0] ||
      result.month != parts[1] ||
      result.day != parts[2]) {
    throw FormatException('$field 不是有效日期');
  }
  return result;
}

DateTime? parseOptionalDate(Object? value, String field) =>
    value == null ? null : parseDate(value, field);
