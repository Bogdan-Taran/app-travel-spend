import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:travelspend/domain/models.dart';
import 'package:travelspend/data/local_store.dart';
import 'package:travelspend/data/api_client.dart';
import 'package:travelspend/data/sync_engine.dart';

class TestApi extends ApiClient {
  @override
  String get owner => 'account';
  @override
  bool get authenticated => true;
  final entities = <String, Json>{}, receipts = <String, Json>{};
  final received = <Json>[];
  bool loseResponse = false, conflict = false;
  Completer<void>? gate;
  Completer<void>? started;
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? data,
    Json? query,
    bool public = false,
    bool retry = true,
  }) async {
    if (path == '/sync/bootstrap') {
      return {
        'items': entities.entries
            .map(
              (e) => {
                'entity': e.value['_entity'],
                'data': {...e.value}..remove('_entity'),
              },
            )
            .toList(),
        'has_more': false,
        'pull_cursor': 'cursor',
      };
    }
    if (path == '/sync/pull') {
      return {'items': <Json>[], 'has_more': false, 'next_cursor': 'cursor'};
    }
    if (path == '/sync/push') {
      final op = Map<String, dynamic>.from(
        (data!['operations'] as List).single as Map,
      );
      received.add(jsonDecode(jsonEncode(op)) as Json);
      started?.complete();
      started = null;
      await gate?.future;
      if (conflict) {
        return {
          'results': [
            {
              'operation_id': op['operation_id'],
              'status': 'conflict',
              'error': {
                'code': 'version_conflict',
                'server': {
                  'id': op['entity_id'],
                  'name': 'На сервере',
                  'version': 5,
                },
              },
            },
          ],
        };
      }
      final receipt = receipts[op['operation_id']];
      if (receipt != null) {
        return {
          'results': [
            {...receipt, 'status': 'repeat'},
          ],
        };
      }
      final previous = entities[op['entity_id']] ?? <String, dynamic>{};
      final record = {
        ...previous,
        ...Map<String, dynamic>.from(op['data'] as Map),
        'id': op['entity_id'],
        'version': (previous['version'] as int? ?? 0) + 1,
        if (op['trip_id'] != null) 'trip_id': op['trip_id'],
      };
      entities[op['entity_id']] = {...record, '_entity': op['entity']};
      final result = {
        'operation_id': op['operation_id'],
        'status': 'accepted',
        'data': record,
      };
      receipts[op['operation_id']] = result;
      if (loseResponse) {
        loseResponse = false;
        throw const AppFailure('Response lost');
      }
      return {
        'results': [result],
      };
    }
    throw StateError(path);
  }
}

void main() {
  sqfliteFfiInit();
  late LocalStore store;
  late Directory dir;
  late TestApi api;
  late SyncEngine engine;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('travelspend-test');
    final db = await databaseFactoryFfi.openDatabase(
      '${dir.path}/test.db',
      options: OpenDatabaseOptions(version: 1, onCreate: LocalStore.create),
    );
    store = LocalStore(db);
    api = TestApi();
    engine = SyncEngine(store, api);
  });
  tearDown(() async {
    await store.db.close();
    await dir.delete(recursive: true);
  });
  test(
    'offline edits survive reopening, owner isolation, exact local conversion',
    () async {
      final trip = await store.save('guest', 'trip', {
        'name': 'Тай',
        'base_currency': 'RUB',
      });
      final exp = await store.save('guest', 'expense', {
        'amount': '450',
        'currency': 'THB',
        'rate_mode': 'manual',
        'rate': '2.5',
        'participant_ids': ['a', 'b'],
      }, tripId: trip);
      await store.db.close();
      store = LocalStore(
        await databaseFactoryFfi.openDatabase('${dir.path}/test.db'),
      );
      final snapshot = await store.load('guest');
      expect(snapshot.find(exp)!.converted.toString(), '1125');
      expect(snapshot.operations.length, 2);
      expect((await store.load('other')).records, isEmpty);
      expect(await store.meta('guest', 'last_currency:$trip'), 'THB');
    },
  );
  test('lost response retries immutable operation ID and payload without duplicate', () async {
    await store.save('account', 'trip', {'name': 'Тай'});
    api.loseResponse = true;
    await expectLater(engine.sync(), throwsA(isA<AppFailure>()));
    expect((await store.load('account')).operations.length, 1);
    await engine.sync();
    expect((await store.load('account')).operations, isEmpty);
    expect(api.entities.length, 1);
    expect(api.received[0], api.received[1]);
  });
  test('editing during an in-flight create preserves the newer edit', () async {
    final id = await store.save('account', 'trip', {'name': 'Первая'});
    api.gate = Completer();
    api.started = Completer();
    final signal = api.started!.future;
    final run = engine.sync();
    await signal;
    await store.save('account', 'trip', {'name': 'Вторая'}, id: id);
    api.gate!.complete();
    await run;
    expect((await store.load('account')).find(id)!.name, 'Вторая');
    expect((await store.load('account')).operations.length, 1);
    api.gate = null;
    await engine.sync();
    expect((await store.load('account')).operations, isEmpty);
    expect(api.entities[id]!['name'], 'Вторая');
    expect(api.received.last['base_version'], 1);
  });
  test('remote pull never overwrites local overlay and conflicts require explicit choice', () async {
    final id = await store.save('account', 'trip', {'name': 'Мой вариант'});
    api.conflict = true;
    await engine.sync();
    final s = await store.load('account');
    expect(s.find(id)!.name, 'Мой вариант');
    expect(s.operations.single['status'], 'conflict');
    await engine.resolve(s.operations.single, keepLocal: true);
    api.conflict = false;
    await engine.sync();
    expect((await store.load('account')).operations, isEmpty);
    expect(api.received.last['base_version'], 5);
  });
  test('archive after offline create stays a separate valid patch', () async {
    final id = await store.save('account', 'trip', {'name': 'Тай'});
    await store.save('account', 'trip', {'archived': true}, id: id);
    expect((await store.load('account')).operations.length, 2);
    await engine.sync();
    expect(api.received[0]['data'], {'name': 'Тай'});
    expect(api.received[1]['base_version'], 1);
    expect((await store.load('account')).find(id)!.archived, true);
  });
  test('guest import maps matching categories, is repeatable, preserves guest data', () async {
    final guestCat = await store.save('guest', 'category', {'name': 'Еда'});
    await store.db.transaction(
      (tx) => store.canonical(tx, 'account', 'category', {
        'id': 'server-food',
        'name': 'Еда',
        'version': 1,
      }),
    );
    final trip = await store.save('guest', 'trip', {
      'name': 'Тай',
      'base_currency': 'RUB',
    });
    final id = await store.save('guest', 'expense', {
      'amount': '10',
      'currency': 'RUB',
      'category_id': guestCat,
    }, tripId: trip);
    await store.importGuest('account');
    final imported = await store.load('account');
    expect(imported.find(id)!.text('category_id'), 'server-food');
    expect(imported.operations.length, 2);
    await store.importGuest('account');
    expect((await store.load('account')).operations.length, 2);
    expect((await store.load('guest')).find(id), isNotNull);
  });
  test('delete of never-sent expense cancels its create locally', () async {
    final id = await store.save('guest', 'expense', {
      'amount': '10',
      'currency': 'RUB',
    }, tripId: 'trip');
    await store.save(
      'guest',
      'expense',
      {},
      id: id,
      tripId: 'trip',
      delete: true,
    );
    expect((await store.load('guest')).of('expense'), isEmpty);
    expect((await store.load('guest')).operations, isEmpty);
  });
  test('bootstrap must preserve the authored base version and never silently rebase a local edit', () async {
    await store.db.transaction(
      (tx) => store.canonical(tx, 'account', 'trip', {
        'id': 'trip',
        'name': 'Original',
        'version': 1,
      }),
    );
    await store.save('account', 'trip', {'name': 'Offline edit'}, id: 'trip');
    api.entities['trip'] = {
      'id': 'trip',
      'name': 'Remote edit',
      'version': 2,
      '_entity': 'trip',
    };
    api.conflict = true;
    await engine.sync();
    expect(api.received.single['base_version'], 1);
    final state = await store.load('account');
    expect(state.find('trip')!.name, 'Offline edit');
    expect(state.operations.single['status'], 'conflict');
  });
  test(
    'guest categories seed atomically and are not duplicated after restart',
    () async {
      await store.seedGuest();
      await store.seedGuest();
      expect((await store.load('guest')).of('category').length, 7);
    },
  );
}
