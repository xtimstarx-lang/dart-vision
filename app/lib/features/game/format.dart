import 'package:intl/intl.dart';

final _oneDecimal = NumberFormat('0.0', 'de');
final _percent = NumberFormat('0.0', 'de');

/// Average with one decimal and German comma, or `–`.
String formatAverage(double? value) =>
    value == null ? '–' : _oneDecimal.format(value);

/// Rate 0–1 as percent with one decimal, or `–`.
String formatPercent(double? rate) =>
    rate == null ? '–' : '${_percent.format(rate * 100)} %';

/// Short German date and time, e.g. `20.12.2026 22:41`.
String formatDateTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.day}.${t.month}.${t.year} ${two(t.hour)}:${two(t.minute)}';
}
