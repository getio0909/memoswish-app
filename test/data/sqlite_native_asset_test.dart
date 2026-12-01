import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('SQLite FFI loads the pinned source with the upstream features', () async {
    final origin = jsonDecode(File('third_party/sqlite/origin.json').readAsStringSync()) as Map<String, dynamic>;
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);

    final version = (await db.rawQuery('SELECT sqlite_version() AS version, sqlite_source_id() AS source')).single;
    expect(version['version'], origin['version']);
    expect((version['source'] as String).split(' ').last, origin['sourceId']);
    final options = (await db.rawQuery('PRAGMA compile_options')).map((row) => row['compile_options']);
    expect(
      options,
      containsAll([
        'ENABLE_FTS5',
        'ENABLE_RTREE',
        'ENABLE_SESSION',
        'ENABLE_PREUPDATE_HOOK',
        'ENABLE_MATH_FUNCTIONS',
        'DQS=0',
      ]),
    );
  });
}
