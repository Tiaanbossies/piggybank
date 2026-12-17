import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/features/detection/models/bank_display_name.dart';

void main() {
  group('bankDisplayName', () {
    test('names the bank for each known app package', () {
      expect(bankDisplayName('com.fnb.app'), 'FNB');
      expect(bankDisplayName('capitec.acuity.mobile.prod'), 'Capitec');
      expect(bankDisplayName('za.co.nedbank'), 'Nedbank');
      expect(bankDisplayName('com.investec.app'), 'Investec');
      expect(bankDisplayName('com.sbg.mobile.phone'), 'Standard Bank');
    });

    test('names a bank whose package we have not listed, by its brand word', () {
      expect(bankDisplayName('com.tymebank.app'), 'TymeBank');
      expect(bankDisplayName('za.co.discoverybank.mobile'), 'Discovery Bank');
    });

    test('keeps an email sender that names a bank', () {
      expect(bankDisplayName('alerts@fnb.co.za'), 'FNB');
    });

    test('shows an email sender that names no known bank as typed', () {
      expect(bankDisplayName('hello@example.co.za'), 'hello@example.co.za');
    });

    test('falls back to a plain label for an unknown package, never the raw ID', () {
      expect(bankDisplayName('com.someapp.wallet'), 'Bank app');
    });

    test('matches regardless of case', () {
      expect(bankDisplayName('COM.FNB.APP'), 'FNB');
    });
  });
}
