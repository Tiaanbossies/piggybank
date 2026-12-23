import 'package:decimal/decimal.dart';

/// Ports `frontend/src/lib/formatMoney.ts`'s `formatZAR`: en-ZA grouping
/// (space thousands separator, comma decimal separator), leading minus
/// outside the `R` prefix, `R —` for unparseable input. The spaces are
/// no-break spaces, so an amount inside a sentence never wraps as
/// "R 480" / "000,00". The minus is U+2212 (DEC-019), never an ASCII hyphen,
/// so a negative amount keeps its width in a column.
String formatZAR(Object? value) {
  double? n;
  if (value is num) {
    n = value.toDouble();
  } else if (value is Decimal) {
    n = value.toDouble();
  } else if (value is String) {
    n = double.tryParse(value);
  }
  if (n == null || n.isNaN) return 'R —';

  final abs = n.abs();
  final grouped = _groupWithSpaces(abs);
  return n < 0 ? '\u2212R$_nbsp$grouped' : 'R$_nbsp$grouped';
}

const _nbsp = ' ';

String _groupWithSpaces(double value) {
  final fixed = value.toStringAsFixed(2);
  final parts = fixed.split('.');
  final intPart = parts[0];
  final decPart = parts[1];

  final reversed = intPart.split('').reversed.toList();
  final buffer = StringBuffer();
  for (var i = 0; i < reversed.length; i++) {
    if (i != 0 && i % 3 == 0) buffer.write(_nbsp);
    buffer.write(reversed[i]);
  }
  final groupedInt = buffer.toString().split('').reversed.join();
  return '$groupedInt,$decPart';
}

/// en-ZA number: decimal comma and a U+2212 minus. [signed] adds "+" to
/// positive values. A value that rounds to zero carries no sign.
String formatNumber(num value, {int decimals = 2, bool signed = false}) {
  final fixed = value.abs().toStringAsFixed(decimals);
  final sign = double.parse(fixed) == 0 ? '' : (value < 0 ? '\u2212' : (signed ? '+' : ''));
  return '$sign${fixed.replaceAll('.', ',')}';
}

/// [formatNumber] with a "%" straight after it: the app's one percent format.
String formatPercent(num value, {int decimals = 1, bool signed = false}) =>
    '${formatNumber(value, decimals: decimals, signed: signed)}%';
