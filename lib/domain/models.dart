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
  if (!RegExp(r'^[0-9]{1,12}(?:[.,][0-9]{1,6})?$').hasMatch(value.trim()) ||
      parsed == null ||
      parsed <= Decimal.zero ||
      parsed.scale > 6) {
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

String? validateName(String? value, {bool personal = false}) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'Обязательное поле';
  final pattern = personal
      ? r"^[\p{L}\p{M}]+(?:[ '’-][\p{L}\p{M}]+)*$"
      : r"^[\p{L}\p{M}\p{Nd}]+(?:[ '’-][\p{L}\p{M}\p{Nd}]+)*$";
  if (name.length > (personal ? 80 : 100) ||
      !RegExp(pattern, unicode: true).hasMatch(name) ||
      !RegExp(
        personal ? r'\p{L}' : r'[\p{L}\p{Nd}]',
        unicode: true,
      ).hasMatch(name)) {
    return 'Допустимы буквы${personal ? '' : ', цифры'}, одиночные пробелы, дефис и апостроф';
  }
  return null;
}

List<Json> rowsOf(TravelRecord? record, String field) =>
    (record?.data[field] as List? ?? [])
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
Decimal sumExpenses(Iterable<TravelRecord> expenses) => expenses.fold(
  Decimal.zero,
  (sum, e) => sum + (e.converted ?? Decimal.zero),
);
Map<String, Decimal> expenseShares(TravelRecord expense) {
  final total = expense.converted;
  if (total == null) return {};
  final remote = expense.data['participant_shares'];
  if (remote is Map) {
    return {
      for (final entry in remote.entries)
        entry.key.toString(): Decimal.parse(entry.value.toString()),
    };
  }
  final weights = <String, Decimal>{};
  void add(String id, Decimal value) {
    weights[id] = (weights[id] ?? Decimal.zero) + value;
  }

  void split(List<String> ids, Decimal value) {
    final people = ids.isEmpty ? [''] : ids;
    final weight = (value / Decimal.fromInt(people.length)).toDecimal(
      scaleOnInfinitePrecision: 18,
    );
    for (final person in people) {
      add(person, weight);
    }
  }

  final mode = expense.text('input_mode', 'simple');
  if (mode == 'allocation') {
    for (final row in rowsOf(expense, 'allocations')) {
      add(
        row['participant_id'].toString(),
        Decimal.parse(row['amount'].toString()),
      );
    }
  } else if (mode == 'items') {
    for (final row in rowsOf(expense, 'items')) {
      split(
        List<String>.from(row['participant_ids'] ?? []),
        Decimal.parse(row['amount'].toString()),
      );
    }
  } else {
    split(
      expense.participants,
      Decimal.tryParse(expense.text('amount')) ?? total,
    );
  }
  weights.removeWhere((key, value) => value <= Decimal.zero);
  if (weights.isEmpty) return {};
  final precision = currencyPrecision(expense.text('base_currency', 'RUB'));
  final unit = Decimal.parse(
    precision == 0 ? '1' : '0.${List.filled(precision - 1, '0').join()}1',
  );
  final sum = weights.values.fold(Decimal.zero, (a, b) => a + b);
  final exact = {
    for (final row in weights.entries)
      row.key: (total * row.value / sum).toDecimal(
        scaleOnInfinitePrecision: 18,
      ),
  };
  final rounded = {
    for (final row in exact.entries) row.key: row.value.floor(scale: precision),
  };
  var remaining =
      ((total - rounded.values.fold(Decimal.zero, (a, b) => a + b)) / unit)
          .toDecimal(scaleOnInfinitePrecision: 0)
          .toBigInt()
          .toInt();
  final order = exact.keys.toList()
    ..sort((a, b) {
      final cmp = (exact[b]! - rounded[b]!).compareTo(exact[a]! - rounded[a]!);
      return cmp == 0 ? a.compareTo(b) : cmp;
    });
  for (final key in order) {
    if (remaining <= 0) break;
    rounded[key] = rounded[key]! + unit;
    remaining--;
  }
  return rounded;
}

Decimal shareFor(TravelRecord expense, String id) =>
    expenseShares(expense)[id] ?? Decimal.zero;
