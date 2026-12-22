import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/format/money.dart';
import 'package:piggybank/features/onboarding/services/pot_amount.dart';

void main() {
  group('normalisePotAmount (DEC-026 pot input)', () {
    test('reads comma and dot decimals into the API form', () {
      expect(normalisePotAmount('1245,50'), '1245.50');
      expect(normalisePotAmount('1245.5'), '1245.50');
      expect(normalisePotAmount('1245'), '1245.00');
    });

    test('ignores the R prefix and grouping spaces, no-break spaces included', () {
      expect(normalisePotAmount('R 1 245,50'), '1245.50');
      expect(normalisePotAmount('R\u00A01\u00A0245,50'), '1245.50');
    });

    test('drops leading zeros', () {
      expect(normalisePotAmount('0012,5'), '12.50');
    });

    test('refuses zero, negatives, blanks, junk and a third decimal', () {
      for (final bad in ['', '0', 'R 0,00', '0,00', '-5', 'abc', '12,345', '1,2,3']) {
        expect(normalisePotAmount(bad), isNull, reason: bad);
      }
    });

    test('a parsed pot displays in canonical ZAR with no-break spaces', () {
      expect(formatZAR(normalisePotAmount('1245,50')), 'R\u00A01\u00A0245,50');
    });
  });
}
