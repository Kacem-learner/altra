import 'package:altra/core/utils/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money.tryParse', () {
    test('parses whole and decimal values to cents exactly', () {
      expect(Money.tryParse('0'), 0);
      expect(Money.tryParse('1'), 100);
      expect(Money.tryParse('1.5'), 150);
      expect(Money.tryParse('1.05'), 105);
      expect(Money.tryParse('1,250.75'), 125075);
      expect(Money.tryParse(' 99.99 '), 9999);
      expect(Money.tryParse('0.1'), 10);
      expect(Money.tryParse('12.'), 1200);
    });
    test('rejects malformed input', () {
      expect(Money.tryParse(''), isNull);
      expect(Money.tryParse('abc'), isNull);
      expect(Money.tryParse('1.234'), isNull);
      expect(Money.tryParse('-5'), isNull);
      expect(Money.tryParse('1.2.3'), isNull);
      expect(Money.tryParse('1000000000'), isNull);
    });
    test('validation messages', () {
      expect(Money.validate(''), 'Enter an amount');
      expect(Money.validate('0'), 'Amount must be greater than zero');
      expect(Money.validate('0', allowZero: true), isNull);
      expect(Money.validate('1.234'), 'Use at most 2 decimal places');
      expect(Money.validate('12.50'), isNull);
    });
    test('no floating point drift: 0.1 + 0.2', () {
      expect(Money.tryParse('0.1')! + Money.tryParse('0.2')!, Money.tryParse('0.3'));
    });
  });

  group('Money.format', () {
    test('formats with grouping and sign', () {
      expect(Money.format(125075, '₱'), '₱1,250.75');
      expect(Money.format(-2000, '₱'), '-₱20.00');
      expect(Money.format(5, '\$'), '\$0.05');
      expect(Money.format(123456789, '₱', showCents: false), '₱1,234,567');
    });
    test('toInput round-trips', () {
      for (final c in [0, 5, 100, 150, 125075, 9999]) {
        expect(Money.tryParse(Money.toInput(c)), c);
      }
    });
  });
}
