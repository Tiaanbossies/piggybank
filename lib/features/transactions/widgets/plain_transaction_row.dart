import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../../../core/format/dates.dart';
import '../../../shared/widgets/group_card.dart';
import '../models/transaction.dart';
import 'signed_amount.dart';
import 'transaction_sheet.dart';

/// A transaction as place, date and amount (DEC-009), opening the same edit
/// sheet a Transactions row does. Edits from here stay silent: only a new log
/// buzzes (DEC-024).
class PlainTransactionRow extends StatelessWidget {
  const PlainTransactionRow(this.tx, {super.key});

  final Transaction tx;

  @override
  Widget build(BuildContext context) {
    return GroupRow(
      title: tx.merchantName ?? tx.description ?? tx.category,
      subtitle: dayLabel(tx.transactionDate, withYear: tx.transactionDate.year != clock.now().year),
      trailing: SignedAmount.of(tx),
      onTap: () => showTransactionSheet(context, existing: tx, haptic: false),
    );
  }
}
