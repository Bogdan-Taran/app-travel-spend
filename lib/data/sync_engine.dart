import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/models.dart';
import 'api_client.dart';
import 'local_store.dart';

/// Single-flight transport. Frozen operations are retried byte-for-byte.
class SyncEngine {
  final LocalStore store;
  final ApiClient api;
  Future<void>? _running;
  SyncEngine(this.store, this.api);
  Future<void> sync() =>
      _running ??= _sync().whenComplete(() => _running = null);
  Future<void> _sync() async {
    if (!api.authenticated) return;
    final owner = api.owner;
    try {
      if (await store.meta(owner, 'cursor') == null) await bootstrap(owner);
      final rows = await store.db.query(
        'outbox',
        where: 'owner=?',
        whereArgs: [owner],
        orderBy: "CASE entity WHEN 'trip' THEN 0 WHEN 'category' THEN 1 WHEN 'participant' THEN 2 WHEN 'exchange_preference' THEN 3 WHEN 'exchange' THEN 4 WHEN 'expense' THEN 5 ELSE 6 END, seq",
      );
      final blocked = <String>{};
      for (final row in rows) {
        final key = '${row['entity']}:${row['id']}';
        if (row['status'] != 'pending') {
          blocked.add(key);
          continue;
        }
        if (blocked.contains(key)) continue;
        final op = await store.db.transaction<Json?>((tx) async {
          final current = await tx.query(
            'outbox',
            where: 'seq=?',
            whereArgs: [row['seq']],
          );
          if (current.isEmpty || current.first['status'] != 'pending') {
            return null;
          }
          final latest = current.first;
          if (latest['frozen'] != null) {
            return decode(latest['frozen'] as String);
          }
          final payload = decode(latest['operation'] as String);
          await tx.update(
            'outbox',
            {'frozen': jsonEncode(payload)},
            where: 'seq=?',
            whereArgs: [row['seq']],
          );
          return payload;
        });
        if (op == null) continue;
        final response = await api.request(
          'POST',
          '/sync/push',
          data: {
            'operations': [op],
          },
        );
        final result = Map<String, dynamic>.from(
          (response['results'] as List).single as Map,
        );
        if (result['status'] == 'accepted' || result['status'] == 'repeat') {
          await store.db.transaction((tx) async {
            await store.canonical(
              tx,
              owner,
              row['entity'] as String,
              Map<String, dynamic>.from(result['data'] as Map),
            );
            final dependent = await tx.query(
              'outbox',
              where: 'owner=? AND depends_on=?',
              whereArgs: [owner, op['operation_id']],
            );
            for (final next in dependent) {
              final body = decode(next['operation'] as String);
              body['base_version'] = (result['data'] as Map)['version'];
              await tx.update(
                'outbox',
                {'operation': jsonEncode(body), 'depends_on': null},
                where: 'seq=?',
                whereArgs: [next['seq']],
              );
            }
            await tx.delete('outbox', where: 'seq=?', whereArgs: [row['seq']]);
          });
        } else {
          blocked.add(key);
          await store.db.update(
            'outbox',
            {'status': result['status'], 'error': jsonEncode(result['error'])},
            where: 'seq=?',
            whereArgs: [row['seq']],
          );
        }
      }
      await pull(owner);
      await store.putMeta(
        owner,
        'last_sync',
        DateTime.now().toUtc().toIso8601String(),
      );
    } on AppFailure catch (e) {
      if (e.code == 'invalid_cursor') {
        await store.db.delete(
          'metadata',
          where: 'owner=? AND key IN (?,?)',
          whereArgs: [owner, 'cursor', 'bootstrap_cursor'],
        );
        await bootstrap(owner);
      } else {
        rethrow;
      }
    }
  }

  Future<void> bootstrap(String owner) async {
    String? cursor = await store.meta(owner, 'bootstrap_cursor');
    if (cursor == null) {
      await store.db.delete('staging', where: 'owner=?', whereArgs: [owner]);
    }
    while (true) {
      final page = await api.request(
        'GET',
        '/sync/bootstrap',
        query: {'limit': 200, 'cursor': ?cursor},
      );
      await store.db.transaction((tx) async {
        for (final item in page['items'] as List) {
          final d = Map<String, dynamic>.from(item['data'] as Map);
          await tx.insert('staging', {
            'owner': owner,
            'entity': item['entity'],
            'id': d['id'],
            'body': jsonEncode(d),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        if (page['has_more'] == true) {
          await store.putMeta(
            owner,
            'bootstrap_cursor',
            page['next_cursor'] as String,
            executor: tx,
          );
        } else {
          await tx.delete('records', where: 'owner=?', whereArgs: [owner]);
          final staged = await tx.query(
            'staging',
            where: 'owner=?',
            whereArgs: [owner],
          );
          for (final row in staged) {
            await tx.insert('records', row);
          }
          await store.putMeta(
            owner,
            'cursor',
            page['pull_cursor'] as String,
            executor: tx,
          );
          await tx.delete('staging', where: 'owner=?', whereArgs: [owner]);
          await tx.delete(
            'metadata',
            where: 'owner=? AND key=?',
            whereArgs: [owner, 'bootstrap_cursor'],
          );
        }
      });
      if (page['has_more'] != true) break;
      cursor = page['next_cursor'] as String;
    }
  }

  Future<void> pull(String owner) async {
    while (true) {
      final cursor = await store.meta(owner, 'cursor');
      if (cursor == null) return;
      final page = await api.request(
        'GET',
        '/sync/pull',
        query: {'cursor': cursor, 'limit': 200},
      );
      await store.db.transaction((tx) async {
        for (final item in page['items'] as List) {
          await store.canonical(
            tx,
            owner,
            item['entity'] as String,
            Map<String, dynamic>.from(item['data'] as Map),
          );
        }
        await store.putMeta(
          owner,
          'cursor',
          page['next_cursor'] as String,
          executor: tx,
        );
      });
      if (page['has_more'] != true) break;
    }
  }

  Future<void> resolve(
    Json row, {
    required bool keepLocal,
    Json? edited,
  }) async {
    final error = row['error'] == null
        ? <String, dynamic>{}
        : decode(row['error'] as String);
    final server = error['server'] is Map
        ? Map<String, dynamic>.from(error['server'] as Map)
        : null;
    final op = decode(row['operation'] as String);
    if (keepLocal && server?['deleted'] == true) {
      throw const AppFailure(
        'Расход удалён на сервере. Создайте новую запись для восстановления.',
      );
    }
    await store.db.transaction((tx) async {
      if (server != null) {
        await store.canonical(tx, api.owner, row['entity'] as String, server);
      }
      if (keepLocal) {
        final updated = {
          ...op,
          'operation_id': uuid.v4(),
          'base_version': server?['version'] ?? op['base_version'],
          'data': edited ?? op['data'],
        };
        await tx.update(
          'outbox',
          {'depends_on': updated['operation_id']},
          where: 'owner=? AND depends_on=?',
          whereArgs: [api.owner, op['operation_id']],
        );
        await tx.update(
          'outbox',
          {
            'operation': jsonEncode(updated),
            'frozen': null,
            'status': 'pending',
            'error': null,
          },
          where: 'seq=?',
          whereArgs: [row['seq']],
        );
      } else {
        await tx.delete('outbox', where: 'seq=?', whereArgs: [row['seq']]);
      }
    });
  }
}
