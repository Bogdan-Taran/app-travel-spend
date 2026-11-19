import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'local_store.dart';

Future<LocalStore> openStore() async {
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  } else if (defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux) {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  }
  final path = kIsWeb
      ? 'travelspend.db'
      : '${await getDatabasesPath()}/travelspend.db';
  final db = await openDatabase(
    path,
    version: 2,
    onCreate: LocalStore.create,
    onUpgrade: LocalStore.upgrade,
  );
  return LocalStore(db);
}
