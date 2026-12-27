import 'package:flutter_test/flutter_test.dart';
import 'package:decimal/decimal.dart';
import 'package:travelspend/domain/models.dart';

void main() {
  test('personal names and trip titles match API validation', () {
    expect(validateName('Анна-Мария', personal: true), null);
    expect(validateName('Анна123', personal: true), isNotNull);
    expect(validateName('@Анна', personal: true), isNotNull);
    expect(validateName('Таиланд 2026'), null);
    expect(validateName('  '), isNotNull);
    expect(() => positiveDecimal('1000000000000'), throwsFormatException);
  });
  test('largest remainder distributes every minor currency unit', () {
    final e = TravelRecord('expense', {
      'id': 'e',
      'base_currency': 'RUB',
      'converted_amount': '10',
      'amount': '10',
      'participant_ids': ['a', 'b', 'c'],
    });
    final shares = expenseShares(e);
    expect(
      shares.values.fold(Decimal.zero, (a, b) => a + b),
      Decimal.parse('10'),
    );
    expect(shares['a'], Decimal.parse('3.34'));
  });
  test('receipt comments and allocations attribute exact costs', () {
    final e = TravelRecord('expense', {
      'id': 'e',
      'base_currency': 'RUB',
      'converted_amount': '2250',
      'amount': '2250',
      'input_mode': 'items',
      'participant_ids': ['a', 'b', 'c'],
      'items': [
        {
          'amount': '800',
          'participant_ids': ['a'],
        },
        {
          'amount': '600',
          'participant_ids': ['a', 'b'],
        },
        {
          'amount': '850',
          'participant_ids': ['b', 'c'],
        },
      ],
    });
    expect(shareFor(e, 'a'), Decimal.parse('1100'));
    expect(shareFor(e, 'b'), Decimal.parse('725'));
    expect(shareFor(e, 'c'), Decimal.parse('425'));
  });
}
