/// Reads what the user typed for the monthly spending pot into the amount
/// `POST /budgets/` takes.
///
/// Accepts `1245,50`, `1245.5`, `1245` and `R 1 245,50`. Spaces, including
/// no-break spaces, are ignored, as is a leading `R`. Returns `1245.50`, or
/// null for anything that is not a positive amount with at most two decimals.
String? normalisePotAmount(String input) {
  final s = input.replaceAll(RegExp(r'[\s\u00A0]'), '').replaceFirst(RegExp(r'^[Rr]'), '');
  final match = RegExp(r'^(\d{1,9})(?:[.,](\d{1,2}))?$').firstMatch(s);
  if (match == null) return null;
  final whole = int.parse(match.group(1)!);
  final cents = int.parse((match.group(2) ?? '').padRight(2, '0'));
  if (whole == 0 && cents == 0) return null;
  return '$whole.${cents.toString().padLeft(2, '0')}';
}
