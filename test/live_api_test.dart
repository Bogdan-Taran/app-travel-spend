import 'dart:io';
import 'dart:math';

import 'package:decimal/decimal.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:travelspend/data/api_client.dart';
import 'package:travelspend/data/local_store.dart';
import 'package:travelspend/data/sync_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'live API: register, bootstrap, push, refresh, second device and tombstone',
    () async {
      HttpOverrides.global = null;
      FlutterSecureStorage.setMockInitialValues({});
      sqfliteFfiInit();
      final dir = await Directory.systemTemp.createTemp('travelspend-live');
      final db = await databaseFactoryFfi.openDatabase(
        '${dir.path}/live.db',
        options: OpenDatabaseOptions(version: 1, onCreate: LocalStore.create),
      );
      final store = LocalStore(db), api = ApiClient();
      final engine = SyncEngine(store, api);
      final name = 'qa_flutter_${DateTime.now().millisecondsSinceEpoch}';
      final password =
          'Qa!${Random.secure().nextInt(1 << 32)}_${Random.secure().nextInt(1 << 32)}';
      try {
        await api.login(name, password, register: true);
        await engine.sync();
        final categories = (await store.load(api.owner)).of('category');
        expect(categories, isNotEmpty);
        final trip = await store.save(api.owner, 'trip', {
          'name': 'Flutter integration check',
          'start_date': '2026-11-18',
          'end_date': '2026-11-19',
          'timezone': 'Asia/Bangkok',
          'base_currency': 'RUB',
        });
        final person = await store.save(api.owner, 'participant', {
          'first_name': 'Тест',
          'last_name': 'Flutter',
        }, tripId: trip);
        final expense = await store.save(api.owner, 'expense', {
          'amount': '450',
          'currency': 'THB',
          'category_id': categories.first.id,
          'expense_date': '2026-11-18',
          'note': 'Integration validation',
          'participant_ids': [person],
          'rate_mode': 'manual',
          'rate': '2.50',
        }, tripId: trip);
        await engine.sync();
        var local = await store.load(api.owner);
        expect(local.operations, isEmpty, reason: local.operations.toString());
        expect(local.find(expense)!.converted.toString(), '1125');
        // A wrong access token forces the actual refresh-token rotation path.
        await api.persist({...api.session!, 'access_token': 'expired'});
        final parallel = await Future.wait([
          api.request('GET', '/me'),
          api.request('GET', '/categories'),
          api.request('GET', '/trips'),
        ]);
        final me = parallel.first;
        expect(me['username'], name);
        final remote = await api.request(
          'GET',
          '/trips/$trip/expenses/$expense',
        );
        expect(remote['note'], 'Integration validation');
        await store.save(
          api.owner,
          'expense',
          {'note': 'Edited offline'},
          id: expense,
          tripId: trip,
        );
        await engine.sync();
        expect(
          Decimal.parse(
            (await api.request(
              'GET',
              '/trips/$trip/expenses/$expense',
            ))['converted_amount'],
          ).toString(),
          '1125',
        );
        final db2 = await databaseFactoryFfi.openDatabase(
          '${dir.path}/device2.db',
          options: OpenDatabaseOptions(version: 1, onCreate: LocalStore.create),
        );
        try {
          final store2 = LocalStore(db2);
          await SyncEngine(store2, api).sync();
          expect(
            (await store2.load(api.owner)).find(expense)!.text('note'),
            'Edited offline',
          );
        } finally {
          await db2.close();
        }
        await store.save(
          api.owner,
          'expense',
          {},
          id: expense,
          tripId: trip,
          delete: true,
        );
        await engine.sync();
        expect(
          (await store.load(api.owner)).of('expense', tripId: trip),
          isEmpty,
        );
        await store.save(api.owner, 'trip', {'archived': true}, id: trip);
        await engine.sync();
        expect((await store.load(api.owner)).find(trip)!.archived, true);
        await api.logout();
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    },
    skip: !const bool.fromEnvironment('LIVE_API'),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
