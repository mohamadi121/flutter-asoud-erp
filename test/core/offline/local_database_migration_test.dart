import 'dart:convert';
import 'dart:io';

import 'package:asoud_erp/core/offline/local_database_store.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late String databasePath;

  setUpAll(() => databaseFactory = databaseFactoryFfi);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    directory = Directory.systemTemp.createTempSync('asoud_local_db_');
    databasePath = path.join(directory.path, 'asoud_erp_local_v1.db');
  });

  tearDown(() => directory.deleteSync(recursive: true));

  /// Creates the database exactly as schema v1 (before the retry columns).
  Future<void> createV1Database(
      {bool withRetryColumns = false,
      int version = 1,
      String? payloadJson}) async {
    final db = await openDatabase(
      databasePath,
      version: version,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE local_records (
            id TEXT PRIMARY KEY,
            entity_type TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            sync_status TEXT NOT NULL,
            remote_id TEXT,
            last_error TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
            ${withRetryColumns ? ', attempts INTEGER NOT NULL DEFAULT 0, next_attempt_at TEXT' : ''}
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_local_records_type ON local_records(entity_type)',
        );
        await db.execute(
          'CREATE INDEX idx_local_records_sync ON local_records(sync_status)',
        );
      },
    );
    await db.insert('local_records', {
      'id': 'OLD-1',
      'entity_type': 'office',
      'payload_json': payloadJson ?? jsonEncode({'office_name': 'دفتر قدیمی'}),
      'sync_status': 'pendingSync',
      'remote_id': null,
      'last_error': null,
      'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
      'updated_at': DateTime.utc(2026, 1, 1).toIso8601String(),
    });
    await db.close();
  }

  Future<Set<Object?>> columnsOf(LocalDatabaseStore store) async {
    final db = await store.database;
    final info = await db.rawQuery('PRAGMA table_info(local_records)');
    return info.map((column) => column['name']).toSet();
  }

  for (final withRetryColumns in [false, true]) {
    test(
        'پایگاه داده نسخه 1 ${withRetryColumns ? 'با ستون‌های موجود ' : ''}'
        'به نسخه 2 ارتقا می‌یابد', () async {
      await createV1Database(withRetryColumns: withRetryColumns);

      final store = LocalDatabaseStore.forPath(databasePath);
      final db = await store.database;

      expect(await db.getVersion(), 3);
      expect(
          await columnsOf(store), containsAll(['attempts', 'next_attempt_at']));

      final old = await store.get('OLD-1');
      expect(old, isNotNull);
      expect(old!.attempts, 0);
      expect(old.nextAttemptAt, isNull);
      expect(old.payload, {'office_name': 'دفتر قدیمی'});

      final retryAt = DateTime.utc(2026, 8, 11, 12);
      await store.setStatus(
        'OLD-1',
        LocalSyncStatus.syncFailed,
        error: 'network',
        attempts: 1,
        nextAttemptAt: retryAt,
      );
      final updated = await store.get('OLD-1');
      expect(updated!.status, LocalSyncStatus.syncFailed);
      expect(updated.attempts, 1);
      expect(updated.nextAttemptAt, retryAt);

      final saved = await store.save(
        entityType: 'office',
        payload: const {'office_name': 'جدید'},
        attempts: 2,
      );
      expect((await store.get(saved.id))!.attempts, 2);
      await db.close();
    });
  }

  test('صف قدیمی SharedPreferences پس از ارتقا منتقل می‌شود', () async {
    await createV1Database();
    SharedPreferences.setMockInitialValues({
      'asoud_offline_mutations_v1': jsonEncode([
        {
          'id': 'LEGACY-1',
          'target': 'asoud_erp.api.v1.party.save_party',
          'operation': 'asoud_method',
          'payload': {
            'name': 'x',
            'company': 'A',
            '_asoud_owner': 'qa@example.test',
            '_asoud_server': 'https://erp.example.test',
          },
          'created_at': DateTime.utc(2026, 2, 2).toIso8601String(),
        },
      ]),
    });

    final store = LocalDatabaseStore.forPath(databasePath);
    final legacy = await store.get('LEGACY-1');

    expect(legacy, isNotNull);
    expect(legacy!.status, LocalSyncStatus.pendingSync);
    expect(legacy.payload['name'], 'x');
    expect(legacy.payload['company'], 'A');
    expect(legacy.attempts, 0);
    expect(legacy.nextAttemptAt, isNull);
    expect(await store.get('OLD-1'), isNotNull);
    expect(
      (await SharedPreferences.getInstance())
          .getString('asoud_offline_mutations_v1'),
      isNull,
    );
    await (await store.database).close();
  });

  test('پایگاه داده تازه مستقیم با نسخه 2 ساخته می‌شود', () async {
    final store = LocalDatabaseStore.forPath(databasePath);
    final db = await store.database;

    expect(await db.getVersion(), 3);
    expect(
        await columnsOf(store), containsAll(['attempts', 'next_attempt_at']));
    await db.close();
  });

  test('unconvertible preference rows are stored and counted without replay',
      () async {
    await createV1Database();
    final oldQueue = jsonEncode([
      'malformed',
      {
        'id': 'NO-OWNER',
        'target': 'party',
        'operation': 'create',
        'payload': {}
      },
      {
        'id': 'OLD-1',
        'target': 'Test',
        'operation': 'create_resource',
        'created_at': '2026-02-02T00:00:00Z',
        'payload': {
          '_asoud_owner': 'qa@example.test',
          '_asoud_server': 'https://erp.example.test',
          'company': 'A'
        }
      },
    ]);
    SharedPreferences.setMockInitialValues(
        {'asoud_offline_mutations_v1': oldQueue});

    var store = LocalDatabaseStore.forPath(databasePath);
    var db = await store.database;
    final rows = await db.query('local_queue_migration', orderBy: 'source_key');
    expect(rows, hasLength(3));
    expect(rows.map((row) => row['reason']),
        unorderedEquals(['invalid_shape', 'missing_scope', 'id_conflict']));
    expect(
        rows.map((row) => row['original_json']), everyElement(isA<String>()));
    expect(await store.migrationIssueCounts(),
        {'invalid_shape': 1, 'missing_scope': 1, 'id_conflict': 1});
    expect(await store.get('NO-OWNER'), isNull);
    expect((await store.get('OLD-1'))!.entityType, 'office');
    await db.close();

    SharedPreferences.setMockInitialValues(
        {'asoud_offline_mutations_v1': oldQueue});
    store = LocalDatabaseStore.forPath(databasePath);
    db = await store.database;
    expect(
        await db.query('local_queue_migration', orderBy: 'source_key'), rows);
    expect(await store.list(), hasLength(1));
    await db.close();
  });

  test('invalid JSON in preferences does not prevent opening the local store',
      () async {
    const raw = '[{"id":';
    SharedPreferences.setMockInitialValues({'asoud_offline_mutations_v1': raw});
    final store = LocalDatabaseStore.forPath(databasePath);
    final db = await store.database;
    final rows = await db.query('local_queue_migration');
    expect(rows.single['reason'], 'invalid_json');
    expect(rows.single['original_json'], raw);
    expect(await store.list(), isEmpty);
    await db.close();
  });

  test('unexpected Preferences type is preserved instead of blocking SQLite',
      () async {
    SharedPreferences.setMockInitialValues({'asoud_offline_mutations_v1': 42});
    final store = LocalDatabaseStore.forPath(databasePath);
    final db = await store.database;
    expect(await store.migrationIssueCounts(), {'invalid_shape': 1});
    expect((await db.query('local_queue_migration')).single['original_json'],
        '42');
    expect(await store.list(), isEmpty);
    await db.close();
  });

  test('legacy office creation and selection preserve their original scope',
      () async {
    SharedPreferences.setMockInitialValues({
      'asoud_offline_mutations_v1': jsonEncode([
        for (final (id, method, values) in [
          ('create', 'save_office', {'company_name': 'New office'}),
          (
            'select',
            'set_default_office',
            {'company': 'Target', '_asoud_queue_office': 'Source'}
          ),
        ])
          {
            'id': id,
            'target': 'asoud_erp.api.v1.setup.$method',
            'operation': 'asoud_method',
            'created_at': '2026-03-01T10:00:00Z',
            'payload': {
              ...values,
              '_asoud_owner': 'qa@example.test',
              '_asoud_server': 'https://erp.example.test'
            }
          },
      ]),
    });
    final store = LocalDatabaseStore.forPath(databasePath);
    final db = await store.database;
    expect(await store.migrationIssueCounts(), isEmpty);
    expect((await store.get('create'))?.payload['company_name'], 'New office');
    final selected = await store.get('select');
    expect(selected?.payload['company'], 'Target');
    expect(selected?.payload['_asoud_queue_office'], 'Source');
    await db.close();
  });

  test('an unreadable v2 SQLite row survives as an exact recovery record',
      () async {
    await createV1Database(
        withRetryColumns: true, version: 2, payloadJson: '{bad');
    final store = LocalDatabaseStore.forPath(databasePath);
    final db = await store.database;
    expect(await store.list(), isEmpty);
    expect(await store.migrationIssueCounts(), {'invalid_local_record': 1});
    final migrated = (await db.query('local_queue_migration')).single;
    final original = jsonDecode(migrated['original_json'] as String) as Map;
    expect(original['id'], 'OLD-1');
    expect(original['payload_json'], '{bad');
    expect(original['sync_status'], 'pendingSync');
    await db.close();
  });
}
