import 'dart:io';

import 'package:dio/dio.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:travelspend/data/api_client.dart';
import 'package:travelspend/data/local_store.dart';
import 'package:travelspend/data/sync_engine.dart';
import 'package:travelspend/domain/models.dart';
import 'package:decimal/decimal.dart';
import 'package:uuid/uuid.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('API 1.2 offline receipt, explicit shares, two exchanges and fresh bootstrap', () async {
    HttpOverrides.global = null;
    FlutterSecureStorage.setMockInitialValues({});
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('ts-contract');
    final db = await databaseFactoryFfi.openDatabase(
      '${dir.path}/local.db',
      options: OpenDatabaseOptions(version: 1, onCreate: LocalStore.create),
    );
    final api = ApiClient(), store = LocalStore(db);
    final engine = SyncEngine(store, api);
    try {
      await api.login(
        'contract_${DateTime.now().millisecondsSinceEpoch}',
        'integration-test-password',
        register: true,
      );
      await engine.sync();
      final owner = api.owner;
      final category = (await store.load(owner)).of('category').first.id;
      final trip = await store.save(owner, 'trip', {
        'name': 'Таиланд 2026',
        'start_date': '2025-01-05',
        'end_date': '2025-01-10',
        'timezone': 'Asia/Bangkok',
        'base_currency': 'RUB',
        'cover_id': 'taj-mahal',
      });
      final a = await store.save(owner, 'participant', {
        'first_name': 'Анна',
        'last_name': 'Иванова',
      }, tripId: trip);
      final b = await store.save(owner, 'participant', {
        'first_name': 'Борис',
        'last_name': 'Петров',
      }, tripId: trip);
      final e1 = await store.save(owner, 'exchange', {
        'exchange_date': '2025-01-05',
        'from_currency': 'RUB',
        'to_currency': 'THB',
        'from_amount': '250',
        'to_amount': '100',
      }, tripId: trip);
      final e2 = await store.save(owner, 'exchange', {
        'exchange_date': '2025-01-05',
        'from_currency': 'RUB',
        'to_currency': 'THB',
        'from_amount': '300',
        'to_amount': '100',
      }, tripId: trip);
      final receipt = await store.save(owner, 'expense', {
        'amount': '100',
        'currency': 'THB',
        'category_id': category,
        'expense_date': '2025-01-06',
        'note': 'Чек',
        'input_mode': 'items',
        'participant_ids': [a, b],
        'allocations': [],
        'items': [
          {
            'id': const Uuid().v4(),
            'comment': 'Чай',
            'note': '',
            'amount': '20',
            'participant_ids': [a],
          },
          {
            'id': const Uuid().v4(),
            'comment': 'Обед',
            'note': '',
            'amount': '80',
            'participant_ids': [a, b],
          },
        ],
        'rate_mode': 'exchange',
        'exchange_parts': [
          {'exchange_id': e1, 'amount': '50'},
          {'exchange_id': e2, 'amount': '50'},
        ],
      }, tripId: trip);
      final allocation = await store.save(owner, 'expense', {
        'amount': '100',
        'currency': 'THB',
        'category_id': category,
        'expense_date': '2025-01-06',
        'input_mode': 'allocation',
        'participant_ids': [a, b],
        'allocations': [
          {'participant_id': a, 'amount': '75'},
          {'participant_id': b, 'amount': '25'},
        ],
        'items': [],
        'rate_mode': 'manual',
        'rate': '2.5',
      }, tripId: trip);
      var snapshot = await store.load(owner);
      expect(snapshot.find(receipt)!.converted, Decimal.parse('275'));
      expect(shareFor(snapshot.find(receipt)!, a), Decimal.parse('165'));
      await engine.sync();
      snapshot = await store.load(owner);
      expect(
        snapshot.operations,
        isEmpty,
        reason: snapshot.operations.toString(),
      );
      expect(snapshot.find(receipt)!.converted, Decimal.parse('275'));
      expect(shareFor(snapshot.find(allocation)!, a), Decimal.parse('187.5'));
      expect(snapshot.find(trip)!.text('cover_id'), 'taj-mahal');
      final coverId = const Uuid().v4();
      final cover = await File('assets/images/taj-mahal.jpg').readAsBytes();
      final auth = {'Authorization': 'Bearer ${api.session!['access_token']}'};
      await api.dio.post(
        '/trips/$trip/cover-assets',
        data: cover,
        options: Options(
          headers: {
            ...auth,
            'Idempotency-Key': coverId,
            'Content-Type': 'application/octet-stream',
          },
        ),
      );
      await store.save(owner, 'trip', {'cover_id': coverId}, id: trip);
      await engine.sync();
      expect((await store.load(owner)).find(trip)!.text('cover_id'), coverId);
      final received = await api.dio.get<List<int>>(
        '/trips/$trip/cover-assets/$coverId',
        options: Options(headers: auth, responseType: ResponseType.bytes),
      );
      expect(received.data, orderedEquals(cover));
      final report = await api.request('GET', '/trips/$trip/analytics');
      expect(Decimal.parse(report['total'].toString()), Decimal.parse('525'));
    } finally {
      await db.close();
      await dir.delete(recursive: true);
    }
  }, skip: !const bool.fromEnvironment('LOCAL_API_12'));
}
