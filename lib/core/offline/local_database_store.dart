import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'local_record.dart';

abstract interface class LocalRecordStore {
  Future<LocalRecord> save({
    String? id,
    required String entityType,
    required Map<String, dynamic> payload,
    LocalSyncStatus status = LocalSyncStatus.localOnly,
    int? attempts,
    DateTime? nextAttemptAt,
  });

  Future<LocalRecord?> get(String id);

  Future<List<LocalRecord>> list({
    String? entityType,
    Set<LocalSyncStatus>? statuses,
  });

  /// Stores the new [status]. [attempts] and [nextAttemptAt] carry the retry
  /// schedule of a queued write: a null [attempts] keeps the stored count and a
  /// null [nextAttemptAt] clears the deadline, so the row is due immediately.
  Future<void> setStatus(
    String id,
    LocalSyncStatus status, {
    String? remoteId,
    String? error,
    int? attempts,
    DateTime? nextAttemptAt,
  });

  Future<void> delete(String id);
}

class LocalDatabaseStore implements LocalRecordStore {
  LocalDatabaseStore._([this._databasePath]);

  /// A store backed by the database file at [databasePath], so tests can open
  /// a database that already exists on disk.
  @visibleForTesting
  factory LocalDatabaseStore.forPath(String databasePath) =>
      LocalDatabaseStore._(databasePath);

  static final instance = LocalDatabaseStore._();
  static const _legacyKey = 'asoud_offline_mutations_v1';
  static const _schemaVersion = 3;
  static const _migrationTable = 'local_queue_migration';
  final String? _databasePath;
  Future<Database>? _opening;

  Future<Database> get database =>
      _opening ??= _open().catchError((Object error, StackTrace stack) {
        _opening = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<Database> _open() async {
    final databasePath = _databasePath ??
        path.join(await getDatabasesPath(), 'asoud_erp_local_v1.db');
    final database = await openDatabase(
      databasePath,
      version: _schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA secure_delete = ON');
      },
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
            updated_at TEXT NOT NULL,
            attempts INTEGER NOT NULL DEFAULT 0,
            next_attempt_at TEXT
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_local_records_type ON local_records(entity_type)',
        );
        await db.execute(
          'CREATE INDEX idx_local_records_sync ON local_records(sync_status)',
        );
        await _createMigrationTable(db);
      },
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) await _addRetryColumns(db);
        if (oldVersion < 3) {
          await _createMigrationTable(db);
          await _preserveUnreadableRows(db);
        }
      },
    );
    try {
      await _migrateLegacyQueue(database);
      return database;
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  Future<void> _createMigrationTable(Database db) => db.execute('''
    CREATE TABLE $_migrationTable (
      source_key TEXT PRIMARY KEY,
      reason TEXT NOT NULL,
      original_json TEXT
    )
  ''');

  Future<void> _preserveUnreadableRows(Database db) async {
    for (final row in await db.query('local_records')) {
      try {
        final record = LocalRecord.fromRow(row);
        final issue = _legacyScopeIssue(record);
        if (issue != null) {
          await _recordMigration(db, 'sqlite:${record.id}', issue, null);
        }
      } on FormatException {
        await _preserveUnreadableRow(db, row);
      } on TypeError {
        await _preserveUnreadableRow(db, row);
      }
    }
  }

  String? _legacyScopeIssue(LocalRecord record) {
    final payload = record.payload;
    final operation = payload['operation'];
    if (record.status == LocalSyncStatus.synced || operation == null) {
      return null;
    }
    if (operation is! String ||
        !validQueuedOperation(operation, record.entityType) ||
        hasQueueCredentials(payload)) {
      return 'unsupported_payload';
    }
    return _queuedScopeIssue(record.entityType, payload);
  }

  String? _queuedScopeIssue(String? target, Map<String, dynamic> payload) {
    final owner = payload['_asoud_owner'];
    final server = payload['_asoud_server'];
    final office = payload[queuedOfficeKey];
    final company = payload['company'];
    if (owner is! String ||
        owner.trim().isEmpty ||
        server is! String ||
        server.trim().isEmpty ||
        (office != null && (office is! String || office.trim().isEmpty)) ||
        (office == null &&
            (company is! String || company.trim().isEmpty) &&
            (target == null || queueRequiresOffice(target)))) {
      return 'missing_scope';
    }
    if (office != null &&
        company is String &&
        company.trim().isNotEmpty &&
        office != company.trim() &&
        target != selectQueuedOfficeMethod) {
      return 'contradictory_scope';
    }
    return null;
  }

  Future<void> _preserveUnreadableRow(
      Database db, Map<String, Object?> row) async {
    await _recordMigration(
        db, 'sqlite:${row['id']}', 'invalid_local_record', jsonEncode(row));
    await db.delete('local_records', where: 'id = ?', whereArgs: [row['id']]);
  }

  /// Counts mobile migration issues without returning original account data.
  Future<Map<String, int>> migrationIssueCounts() async {
    final db = await database;
    final counts = await db.rawQuery('''
      SELECT reason, COUNT(*) AS count FROM $_migrationTable
      WHERE reason != 'imported' GROUP BY reason
    ''');
    return {
      for (final row in counts) row['reason']! as String: row['count']! as int
    };
  }

  /// Adds the retry-schedule columns to a table created before schema v2. Only
  /// missing columns are added, because a build may already have them while
  /// still reporting version 1.
  Future<void> _addRetryColumns(Database db) async {
    final columns = (await db.rawQuery('PRAGMA table_info(local_records)'))
        .map((column) => column['name'])
        .toSet();
    if (!columns.contains('attempts')) {
      await db.execute(
        'ALTER TABLE local_records '
        'ADD COLUMN attempts INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (!columns.contains('next_attempt_at')) {
      await db.execute(
        'ALTER TABLE local_records ADD COLUMN next_attempt_at TEXT',
      );
    }
  }

  @override
  Future<LocalRecord> save({
    String? id,
    required String entityType,
    required Map<String, dynamic> payload,
    LocalSyncStatus status = LocalSyncStatus.localOnly,
    int? attempts,
    DateTime? nextAttemptAt,
  }) async {
    final db = await database;
    final now = DateTime.now();
    final recordId = id ?? 'LOCAL-${now.microsecondsSinceEpoch}';
    final old = await get(recordId);
    final record = LocalRecord(
      id: recordId,
      entityType: entityType,
      payload: _safePayload(payload),
      status: status,
      createdAt: old?.createdAt ?? now,
      updatedAt: now,
      remoteId: old?.remoteId,
      attempts: attempts ?? old?.attempts ?? 0,
      nextAttemptAt: nextAttemptAt ?? old?.nextAttemptAt,
    );
    await db.insert('local_records', record.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    return record;
  }

  /// Replace only the exact unsent row whose encrypted backup was verified.
  Future<bool> redactPrivateQueueRow(
      LocalRecord original, Map<String, dynamic> marker, String message) async {
    final db = await database;
    return db.transaction((transaction) async {
      final rows = await transaction.query('local_records',
          where: 'id = ?', whereArgs: [original.id], limit: 1);
      if (rows.isEmpty) return false;
      final current = LocalRecord.fromRow(rows.single);
      if (current.updatedAt != original.updatedAt ||
          current.status != original.status ||
          jsonEncode(current.payload) != jsonEncode(original.payload)) {
        return false;
      }
      return await transaction.update('local_records', {
        'payload_json': jsonEncode(marker),
        'sync_status': LocalSyncStatus.syncFailed.name,
        'last_error': message,
        'next_attempt_at': null,
        'updated_at': DateTime.now().toIso8601String(),
      }, where: 'id = ?', whereArgs: [original.id]) == 1;
    });
  }

  @override
  Future<LocalRecord?> get(String id) async {
    final rows = await (await database)
        .query('local_records', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : LocalRecord.fromRow(rows.single);
  }

  @override
  Future<List<LocalRecord>> list({
    String? entityType,
    Set<LocalSyncStatus>? statuses,
  }) async {
    final clauses = <String>[];
    final arguments = <Object?>[];
    if (entityType != null) {
      clauses.add('entity_type = ?');
      arguments.add(entityType);
    }
    if (statuses != null && statuses.isNotEmpty) {
      clauses.add(
          'sync_status IN (${List.filled(statuses.length, '?').join(',')})');
      arguments.addAll(statuses.map((status) => status.name));
    }
    final rows = await (await database).query(
      'local_records',
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: arguments,
      orderBy: 'updated_at DESC',
    );
    return rows.map(LocalRecord.fromRow).toList(growable: false);
  }

  @override
  Future<void> setStatus(
    String id,
    LocalSyncStatus status, {
    String? remoteId,
    String? error,
    int? attempts,
    DateTime? nextAttemptAt,
  }) async {
    final values = <String, Object?>{
      'sync_status': status.name,
      'remote_id': remoteId,
      'last_error': error,
      'next_attempt_at': nextAttemptAt?.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
      if (attempts != null) 'attempts': attempts,
    };
    await (await database).update(
      'local_records',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> delete(String id) async => (await database)
      .delete('local_records', where: 'id = ?', whereArgs: [id]);

  Future<void> _migrateLegacyQueue(Database db) async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.get(_legacyKey);
    if (raw == null || raw == '') return;
    if (raw is! String) {
      final original = jsonEncode(raw);
      await _recordMigration(db, 'preferences:storage:${_digest(original)}',
          'invalid_shape', original);
      await preferences.remove(_legacyKey);
      return;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      await _recordMigration(
          db, 'preferences:${_digest(raw)}', 'invalid_json', raw);
    }
    if (decoded case final List<Object?> items) {
      await db.transaction((transaction) async {
        for (final (index, item) in items.indexed) {
          final original = jsonEncode(item);
          await _importLegacyRow(transaction,
              'preferences:$index:${_digest(original)}', item, original);
        }
      });
    } else if (decoded != null || raw.trim() == 'null') {
      await _recordMigration(
          db, 'preferences:${_digest(raw)}', 'invalid_shape', raw);
    }
    // Both imported rows and rows needing review are durable before the
    // original preferences entry can be removed.
    await preferences.remove(_legacyKey);
  }

  String _digest(String raw) => sha256.convert(utf8.encode(raw)).toString();

  Future<void> _recordMigration(
      DatabaseExecutor db, String key, String reason, String? original) async {
    await db.insert(_migrationTable,
        {'source_key': key, 'reason': reason, 'original_json': original},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> _importLegacyRow(
      DatabaseExecutor db, String key, Object? item, String original) async {
    if ((await db.query(_migrationTable,
            columns: ['source_key'],
            where: 'source_key = ?',
            whereArgs: [key],
            limit: 1))
        .isNotEmpty) {
      return;
    }
    if (item is! Map || item['payload'] is! Map<String, dynamic>) {
      await _recordMigration(db, key, 'invalid_shape', original);
      return;
    }
    final payload = item['payload'] as Map<String, dynamic>;
    final id = item['id'];
    final target = item['target'];
    final operation = item['operation'];
    final timestamp = item['created_at'];
    final createdAt = timestamp is String ? DateTime.tryParse(timestamp) : null;
    final scopeIssue =
        _queuedScopeIssue(target is String ? target : null, payload);
    if (scopeIssue != null) {
      await _recordMigration(db, key, scopeIssue, original);
      return;
    }
    if (id is! String ||
        id.isEmpty ||
        target is! String ||
        createdAt == null ||
        operation is! String) {
      await _recordMigration(db, key, 'invalid_shape', original);
      return;
    }
    if (!validQueuedOperation(operation, target) ||
        payload.containsKey('operation') ||
        payload.containsKey('_asoud_replay_key') ||
        hasQueueCredentials(payload)) {
      await _recordMigration(db, key, 'unsupported_payload', original);
      return;
    }
    if ((await db.query('local_records',
            columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1))
        .isNotEmpty) {
      await _recordMigration(db, key, 'id_conflict', original);
      return;
    }
    final record = LocalRecord(
      id: id,
      entityType: target,
      payload: {...payload, 'operation': operation},
      status: LocalSyncStatus.pendingSync,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
    await db.insert('local_records', record.toRow());
    await _recordMigration(db, key, 'imported', null);
  }

  Map<String, dynamic> _safePayload(Map<String, dynamic> payload) {
    final copy = Map<String, dynamic>.from(payload);
    for (final key in copy.keys.toList()) {
      if (isQueueCredentialKey(key)) {
        copy.remove(key);
      }
    }
    return copy;
  }
}
