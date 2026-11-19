import 'package:flutter_test/flutter_test.dart';
import 'package:travelspend/domain/models.dart';
import 'package:travelspend/presentation/widgets.dart';

TravelRecord expense(
  String amount,
  String date, {
  String? converted = '0',
  List<String> people = const [],
}) => TravelRecord('expense', {
  'id': amount + date,
  'amount': amount,
  'expense_date': date,
  'category_id': 'food',
  'converted_amount': converted,
  'participant_ids': people,
});
void main() {
  test('decimal conversion uses exact arithmetic and currency rounding', () {
    expect(convertedAmount('0.1', '3', 2), '0.30');
    expect(convertedAmount('1.005', '1', 2), '1.01');
    expect(convertedAmount('450', '2.50', 2), '1125.00');
    expect(convertedAmount('10.5', '1', 0), '11');
    expect(convertedAmount('2.12345', '1', 3), '2.123');
  });
  test('unknown rates are excluded, never presented as zero purchases', () {
    final report = ExpenseReport.calculate(
      [
        expense('450', '2026-11-18', converted: '1125', people: ['a', 'b']),
        expense('20', '2026-11-18', converted: null),
      ],
      start: DateTime(2026, 11, 18),
      end: DateTime(2026, 11, 19),
    );
    expect(report.total.toString(), '1125');
    expect(report.pending, 1);
    expect(report.average.toString(), '562.5');
    expect(report.calendarDays, 2);
  });
  test('zero-spend calendar days count and participant chips do not duplicate totals', () {
    final report = ExpenseReport.calculate(
      [
        expense('450', '2026-11-18', converted: '1125', people: ['a', 'b']),
        expense('210', '2026-11-19', converted: '525', people: ['a', 'b']),
      ],
      start: DateTime(2026, 11, 18),
      end: DateTime(2026, 11, 19),
    );
    expect(report.total.toString(), '1650');
    expect(report.average.toString(), '825');
    expect(report.weeks.values.single.toString(), '1650');
  });
  test('invalid amounts and rates are rejected', () {
    for (final value in ['0', '-1', 'x', 'NaN', '1.1234567']) {
      expect(() => positiveDecimal(value), throwsFormatException);
    }
    expect(positiveDecimal('12,50').toString(), '12.5');
    expect(positiveRate('0.000000001').toString(), '0.000000001');
  });
  test('money labels preserve the precision of three-decimal currencies', () {
    expect(money('0.001', 'BHD'), '0,001 BHD');
    expect(money('125.5', 'JPY'), '126 JPY');
  });
}
