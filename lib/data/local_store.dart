import 'dart:convert';

import 'package:decimal/decimal.dart';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../domain/models.dart';

const uuid = Uuid();
Json decode(String value) =>
    Map<String, dynamic>.from(jsonDecode(value) as Map);

class LocalStore implements TravelRepository {
  final Database db;
  LocalStore(this.db);
  static Future<void> create(Database db, int version) async {
    await db.execute(
      'CREATE TABLE records (owner TEXT NOT NULL, entity TEXT NOT NULL, id TEXT NOT NULL, body TEXT NOT NULL, PRIMARY KEY(owner,entity,id))',
    );
    await db.execute(
      'CREATE TABLE outbox (seq INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT NOT NULL, entity TEXT NOT NULL, id TEXT NOT NULL, operation TEXT NOT NULL, frozen TEXT, depends_on TEXT, status TEXT NOT NULL DEFAULT "pending", error TEXT)',
    );
    await db.execute('CREATE INDEX outbox_owner ON outbox(owner,seq)');
    await db.execute(
      'CREATE TABLE metadata (owner TEXT NOT NULL, key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY(owner,key))',
    );
    await db.execute(
      'CREATE TABLE staging (owner TEXT NOT NULL, entity TEXT NOT NULL, id TEXT NOT NULL, body TEXT NOT NULL, PRIMARY KEY(owner,entity,id))',
    );
  }

  static Future<void> upgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info(outbox)');
    if (!columns.any((c) => c['name'] == 'depends_on')) {
      await db.execute('ALTER TABLE outbox ADD COLUMN depends_on TEXT');
    }
  }

  Future<String?> meta(String owner, String key) async {
    final rows = await db.query(
      'metadata',
      where: 'owner=? AND key=?',
      whereArgs: [owner, key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> putMeta(
    String owner,
    String key,
    String value, {
    DatabaseExecutor? executor,
  }) => (executor ?? db)
      .insert('metadata', {
        'owner': owner,
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace)
      .then((_) {});
  @override
  Future<LedgerSnapshot> load(String owner) async => db.transaction((tx) async {
    final rows = await tx.query(
      'records',
      where: 'owner=?',
      whereArgs: [owner],
    );
    final ops = await tx.query(
      'outbox',
      where: 'owner=?',
      whereArgs: [owner],
      orderBy: 'seq',
    );
    final map = <String, TravelRecord>{};
    for (final row in rows) {
      final r = TravelRecord(
        row['entity'] as String,
        decode(row['body'] as String),
      );
      map['${r.entity}:${r.id}'] = r;
    }
    for (final row in ops) {
      final op = decode(row['operation'] as String),
          key = '${row['entity']}:${row['id']}';
      final old = Map<String, dynamic>.from(
        map[key]?.data ?? <String, dynamic>{},
      );
      final patch = Map<String, dynamic>.from(op['data'] as Map);
      if (row['entity'] == 'expense' &&
          (patch.containsKey('amount') ||
              patch.containsKey('currency') ||
              patch.containsKey('rate_mode'))) {
        old['converted_amount'] = null;
        old.remove('participant_shares');
        if (patch['rate_mode'] != 'manual') old['rate'] = null;
      }
      if (row['entity'] == 'expense' &&
          (patch.containsKey('allocations') ||
              patch.containsKey('items') ||
              patch.containsKey('participant_ids'))) {
        old.remove('participant_shares');
      }
      map[key] = TravelRecord(row['entity'] as String, {
        ...old,
        ...Map<String, dynamic>.from(op['data'] as Map),
        'id': row['id'],
        if (op['trip_id'] != null) 'trip_id': op['trip_id'],
        if (op['action'] == 'delete') 'deleted': true,
      });
    }
    for (final entry in map.entries.toList()) {
      final r = entry.value;
      if (r.entity != 'expense' || r.deleted) continue;
      final trip = map['trip:${r.text('trip_id')}'];
      final base =
          trip?.text('base_currency', 'RUB') ?? r.text('base_currency', 'RUB');
      if (r.text('rate_mode') == 'exchange' && r.converted == null) {
        var total = Decimal.zero;
        var complete = true;
        for (final part in rowsOf(r, 'exchange_parts')) {
          final exchange = map['exchange:${part['exchange_id']}'];
          if (exchange == null) {
            complete = false;
            break;
          }
          final baseRate = exchange.text('from_currency') == base
              ? Decimal.one
              : Decimal.tryParse(exchange.text('base_rate'));
          if (baseRate == null) {
            complete = false;
            break;
          }
          total +=
              (Decimal.parse(part['amount'].toString()) *
                      Decimal.parse(exchange.text('from_amount')) *
                      baseRate /
                      Decimal.parse(exchange.text('to_amount')))
                  .toDecimal(scaleOnInfinitePrecision: 15);
        }
        if (complete) {
          map[entry.key] = TravelRecord('expense', {
            ...r.data,
            'base_currency': base,
            'converted_amount': total
                .round(scale: currencyPrecision(base))
                .toString(),
          });
        }
        continue;
      }
      final rate = r.text('currency') == base ? '1' : r.text('rate');
      if (r.data['converted_amount'] == null &&
          rate.isNotEmpty &&
          r.text('amount').isNotEmpty) {
        final precision = currencyPrecision(base);
        map[entry.key] = TravelRecord('expense', {
          ...r.data,
          'base_currency': base,
          'converted_amount': convertedAmount(
            r.text('amount'),
            rate,
            precision,
          ),
        });
      }
    }
    return LedgerSnapshot(
      map.values.toList(),
      ops.map((r) => Map<String, dynamic>.from(r)).toList(),
    );
  });
  @override
  Future<String> save(
    String owner,
    String entity,
    Json data, {
    String? id,
    String? tripId,
    bool delete = false,
  }) async {
    final ident = id ?? uuid.v4();
    await db.transaction((tx) async {
      final rows = await tx.query(
        'records',
        where: 'owner=? AND entity=? AND id=?',
        whereArgs: [owner, entity, ident],
      );
      final old = rows.isEmpty ? null : decode(rows.first['body'] as String);
      final waiting = await tx.query(
        'outbox',
        where: 'owner=? AND entity=? AND id=?',
        whereArgs: [owner, entity, ident],
        orderBy: 'seq',
      );
      if (waiting.any((o) => o['status'] != 'pending')) {
        throw StateError(
          'Сначала разрешите конфликт этой записи в центре синхронизации',
        );
      }
      final clean = Map<String, dynamic>.from(data)
        ..removeWhere(
          (k, v) =>
              k.startsWith('_') ||
              k == 'converted_amount' ||
              k == 'base_currency' && entity == 'expense' ||
              k == 'rate_status',
        );
      final merge =
          waiting.isNotEmpty &&
          waiting.last['frozen'] == null &&
          !(decode(waiting.last['operation'] as String)['action'] == 'create' &&
              clean.containsKey('archived'));
      Json op;
      if (merge) {
        final prev = decode(waiting.last['operation'] as String);
        op = {
          ...prev,
          'data': {...Map<String, dynamic>.from(prev['data'] as Map), ...clean},
        };
        if (delete) {
          if (prev['action'] == 'create') {
            await tx.delete(
              'outbox',
              where: 'seq=?',
              whereArgs: [waiting.last['seq']],
            );
            return;
          }
          op['action'] = 'delete';
          op['data'] = <String, dynamic>{};
        }
        // Local-only projection is stored outside the immutable wire operation.
        await tx.update(
          'outbox',
          {'operation': jsonEncode(op)},
          where: 'seq=?',
          whereArgs: [waiting.last['seq']],
        );
      } else {
        op = {
          'operation_id': uuid.v4(),
          'entity': entity,
          'entity_id': ident,
          'action': delete
              ? 'delete'
              : (old == null && waiting.isEmpty ? 'create' : 'update'),
          'base_version': old?['version'] ?? 0,
          'trip_id': ?tripId,
          'data': delete ? <String, dynamic>{} : clean,
        };
        await tx.insert('outbox', {
          'owner': owner,
          'entity': entity,
          'id': ident,
          'operation': jsonEncode(op),
          if (waiting.isNotEmpty)
            'depends_on': decode(
              waiting.last['operation'] as String,
            )['operation_id'],
        });
      }
      if (entity == 'expense' &&
          !delete &&
          tripId != null &&
          data['currency'] != null) {
        await putMeta(
          owner,
          'last_currency:$tripId',
          data['currency'] as String,
          executor: tx,
        );
      }
    });
    return ident;
  }

  Future<void> canonical(
    DatabaseExecutor tx,
    String owner,
    String entity,
    Json body,
  ) async {
    await tx.insert('records', {
      'owner': owner,
      'entity': entity,
      'id': body['id'],
      'body': jsonEncode(body),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> seedGuest() async {
    await db.transaction((tx) async {
      final existing = await tx.query(
        'metadata',
        where: 'owner=? AND key=?',
        whereArgs: ['guest', 'seeded'],
      );
      if (existing.isNotEmpty) return;
      for (final item in [
        ('Авиаперелёты', 'plane'),
        ('Проживание', 'bed'),
        ('Еда', 'food'),
        ('Транспорт', 'car'),
        ('Активности', 'activity'),
        ('Развлечения', 'star'),
        ('Экскурсии', 'tag'),
      ]) {
        final id = uuid.v4();
        final op = {
          'operation_id': uuid.v4(),
          'entity': 'category',
          'entity_id': id,
          'action': 'create',
          'base_version': 0,
          'data': {'name': item.$1, 'icon': item.$2, 'color': '#D6007D'},
        };
        await tx.insert('outbox', {
          'owner': 'guest',
          'entity': 'category',
          'id': id,
          'operation': jsonEncode(op),
        });
      }
      await putMeta('guest', 'seeded', 'true', executor: tx);
    });
  }

  Future<void> importGuest(String owner) async {
    final guest = await load('guest');
    final target = await load(owner);
    final categoryMap = <String, String>{};
    for (final cat in guest.of('category', includeArchived: true)) {
      final matches = target
          .of('category', includeArchived: true)
          .where(
            (c) =>
                !c.archived &&
                c.name.trim().toLowerCase() == cat.name.trim().toLowerCase(),
          );
      if (matches.isNotEmpty) categoryMap[cat.id] = matches.first.id;
      final prior = await meta(owner, 'guest_category:${cat.id}');
      if (prior != null) categoryMap[cat.id] = prior;
    }
    await db.transaction((tx) async {
      final ops = await tx.query(
        'outbox',
        where: 'owner=?',
        whereArgs: ['guest'],
        orderBy: 'seq',
      );
      for (final row in ops) {
        final op = decode(row['operation'] as String);
        final marker = 'import:${op['operation_id']}';
        final imported = await tx.query(
          'metadata',
          where: 'owner=? AND key=?',
          whereArgs: [owner, marker],
        );
        if (imported.isNotEmpty) continue;
        final data = Map<String, dynamic>.from(op['data'] as Map);
        final mappedCategory = categoryMap[row['id']];
        if (row['entity'] == 'category' && mappedCategory != null) {
          await putMeta(
            owner,
            'guest_category:${row['id']}',
            mappedCategory,
            executor: tx,
          );
        } else {
          if (data['category_id'] != null &&
              categoryMap.containsKey(data['category_id'])) {
            data['category_id'] = categoryMap[data['category_id']];
          }
          await tx.insert('outbox', {
            'owner': owner,
            'entity': row['entity'],
            'id': row['id'],
            'operation': jsonEncode({...op, 'data': data}),
            'depends_on': row['depends_on'],
          });
        }
        await tx.update(
          'outbox',
          {'frozen': row['operation']},
          where: 'seq=?',
          whereArgs: [row['seq']],
        );
        await putMeta(owner, marker, 'true', executor: tx);
      }
    });
  }
}
