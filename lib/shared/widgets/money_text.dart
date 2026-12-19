import 'package:flutter/material.dart';

import '../../core/format/money.dart';
import '../../core/theme/app_theme.dart';

/// Size roles for money (Refactoring UI ch.4): one scale, no ad-hoc sizes.
enum MoneySize {
  /// List rows and cards: 16 px.
  row,

  /// DataTable cells and two-column layouts where 16 px wraps at 360 dp.
  dense,
}

/// A ZAR amount in tabular figures, right-aligned, so digits line up down a
/// column. Replaces hand-rolled `moneyTextStyle(fontSize: …)` call sites.
class MoneyText extends StatelessWidget {
  const MoneyText(this.value, {this.size = MoneySize.row, this.color, this.sign = '', super.key});

  final Object? value;
  final MoneySize size;
  final Color? color;

  /// Written before the amount, e.g. "−" or "+" for a signed transaction.
  final String sign;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$sign${formatZAR(value)}',
      textAlign: TextAlign.end,
      style: moneyTextStyle(context, fontSize: size == MoneySize.row ? 16 : 14, color: color),
    );
  }
}
