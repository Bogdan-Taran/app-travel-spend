import 'package:decimal/decimal.dart';

typedef Json = Map<String, dynamic>;

/// Immutable domain record. Wire fields stay at the repository boundary.
class TravelRecord {
  final String entity;
  final Json data;
  TravelRecord(this.entity, Json data) : data = Map.unmodifiable(data);
  String get id => data['id'] as String;
  String text(String key, [String fallback = '']) =>
      data[key]?.toString() ?? fallback;
  int get version => (data['version'] as num?)?.toInt() ?? 0;
  bool get archived => data['archived'] == true;
  bool get deleted => data['deleted'] == true;
  String get name => entity == 'participant'
      ? '${text('first_name')} ${text('last_name')}'.trim()
      : text('name');
  List<String> get participants =>
      List<String>.from(data['participant_ids'] ?? []);
  Decimal? get converted => data['converted_amount'] == null
      ? null
      : Decimal.tryParse(text('converted_amount'));
}

class LedgerSnapshot {
  final List<TravelRecord> records;
  final List<Json> operations;
  const LedgerSnapshot(this.records, this.operations);
  List<TravelRecord> of(
    String entity, {
    String? tripId,
    bool includeArchived = false,
  }) => records
      .where(
        (r) =>
            r.entity == entity &&
            !r.deleted &&
            (includeArchived || !r.archived) &&
            (tripId == null || r.text('trip_id') == tripId),
      )
      .toList();
  TravelRecord? find(String id) {
    for (final r in records) {
      if (r.id == id) return r;
    }
    return null;
  }
}

abstract interface class TravelRepository {
  Future<LedgerSnapshot> load(String owner);
  Future<String> save(
    String owner,
    String entity,
    Json data, {
    String? id,
    String? tripId,
    bool delete = false,
  });
}

String normalizeDecimal(String value) =>
    value.trim().replaceAll(' ', '').replaceAll(',', '.');
Decimal positiveDecimal(String value) {
  final parsed = Decimal.tryParse(normalizeDecimal(value));
  if (parsed == null || parsed <= Decimal.zero || parsed.scale > 6) {
    throw const FormatException(
      'Введите положительное число, до 6 знаков после запятой',
    );
  }
  return parsed;
}

String convertedAmount(String amount, String rate, int precision) =>
    (Decimal.parse(amount) * Decimal.parse(rate))
        .round(scale: precision)
        .toStringAsFixed(precision);

class ExpenseReport {
  final Decimal total;
  final int pending;
  final int provisional;
  final Map<String, Decimal> days;
  final Map<String, Decimal> categories;
  final Map<String, Decimal> weeks;
  final int calendarDays;
  ExpenseReport._(
    this.total,
    this.pending,
    this.provisional,
    this.days,
    this.categories,
    this.weeks,
    this.calendarDays,
  );
  factory ExpenseReport.calculate(
    List<TravelRecord> expenses, {
    required DateTime start,
    required DateTime end,
  }) {
    var total = Decimal.zero;
    var pending = 0;
    var provisional = 0;
    final days = <String, Decimal>{},
        categories = <String, Decimal>{},
        weeks = <String, Decimal>{};
    final begin = DateTime.utc(start.year, start.month, start.day);
    final finish = DateTime.utc(end.year, end.month, end.day);
    for (final e in expenses) {
      if (e.deleted) continue;
      final date = DateTime.parse('${e.text('expense_date')}T00:00:00Z');
      if (date.isBefore(begin) || date.isAfter(finish)) continue;
      final value = e.converted;
      if (value == null) {
        pending++;
        continue;
      }
      if (e.text('rate_status') == 'provisional') provisional++;
      total += value;
      final day = e.text('expense_date');
      final monday = date
          .subtract(Duration(days: date.weekday - 1))
          .toIso8601String()
          .substring(0, 10);
      days[day] = (days[day] ?? Decimal.zero) + value;
      weeks[monday] = (weeks[monday] ?? Decimal.zero) + value;
      categories[e.text('category_id')] =
          (categories[e.text('category_id')] ?? Decimal.zero) + value;
    }
    return ExpenseReport._(
      total,
      pending,
      provisional,
      days,
      categories,
      weeks,
      finish.isBefore(begin) ? 1 : finish.difference(begin).inDays + 1,
    );
  }
  Decimal get average => (total / Decimal.fromInt(calendarDays)).toDecimal(
    scaleOnInfinitePrecision: 6,
  );
}

abstract final class CurrencyCatalog {
  static Map<String, dynamic> values = {};
  static List<String> get codes => values.keys.toList();
  static String name(String code) => values[code]?['name'] as String? ?? code;
}

int currencyPrecision(String code) =>
    (CurrencyCatalog.values[code]?['precision'] as int?) ??
    switch (code) {
      'JPY' || 'KRW' || 'VND' => 0,
      'BHD' || 'KWD' || 'OMR' => 3,
      _ => 2,
    };
Decimal positiveRate(String value) {
  final parsed = Decimal.tryParse(normalizeDecimal(value));
  if (parsed == null ||
      parsed <= Decimal.zero ||
      parsed.scale > 15 ||
      parsed.toString().replaceAll('.', '').length > 30) {
    throw const FormatException(
      'Укажите положительный курс, до 15 знаков после запятой',
    );
  }
  return parsed;
}
