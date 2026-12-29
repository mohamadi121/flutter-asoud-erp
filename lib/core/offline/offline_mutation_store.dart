import 'dart:math';

import '../network/api_exception.dart';
import 'local_database_store.dart';
import 'local_record.dart';
import 'offline_failure.dart';
import 'private_upload_policy.dart';

export 'local_record.dart' show queuedOfficeKey;

String? queuedPayloadCompany(Map<String, dynamic> payload) {
  final company = payload['company'];
  return company is String && company.trim().isNotEmpty ? company.trim() : null;
}

class OfflineMutationStore {
  OfflineMutationStore._();
  static final instance = OfflineMutationStore._();
  final _sending = <String>{};

  String reserveSend() {
    final random = Random.secure();
    final key = List.generate(
            16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    final id = 'LOCAL-$key';
    _sending.add(id);
    return id;
  }

  bool isSending(String id) => _sending.contains(id);
  bool tryReplay(String id) => _sending.add(id);
  void releaseSend(String id) => _sending.remove(id);

  Future<String> stage({
    required String id,
    required String operation,
    required String target,
    required Map<String, dynamic> payload,
    String? owner,
    String? server,
    String? office,
  }) async {
    if (privateUploadOperation(target, payload)) {
      throw const ApiException(kind: ApiFailureKind.validation,
          message: privateUploadOnlineMessage);
    }
    if (hasQueueCredentials(payload) ||
        payload.keys.any(const {
          'operation',
          '_asoud_owner',
          '_asoud_server',
          queuedOfficeKey,
          '_asoud_replay_key',
        }.contains)) {
      // These fields would be removed or overwritten in SQLite. An altered
      // payload must never be replayed under the original key.
      throw const ApiException(
          kind: ApiFailureKind.validation,
          message: 'این عملیات با اطلاعات فعلی قابل ذخیره در صف نیست.');
    }
    final record = await LocalDatabaseStore.instance.save(
      id: id,
      entityType: target,
      payload: {
        ...payload,
        'operation': operation,
        '_asoud_owner': owner,
        '_asoud_server': server,
        if (office != null) queuedOfficeKey: office,
      },
      status: LocalSyncStatus.localOnly,
    );
    return record.id;
  }

  Future<void> markPending(String id, {String? error}) =>
      LocalDatabaseStore.instance
          .setStatus(id, LocalSyncStatus.pendingSync, error: error);

  Future<void> markSynced(String id, {String? remoteId}) =>
      LocalDatabaseStore.instance.setStatus(
        id,
        LocalSyncStatus.synced,
        remoteId: remoteId,
      );

  Future<void> markFailed(String id, Object error) =>
      LocalDatabaseStore.instance.setStatus(
        id,
        LocalSyncStatus.syncFailed,
        error: offlineFailureMessage(error),
      );

  Future<void> remove(String id) => LocalDatabaseStore.instance.delete(id);

  Future<List<Map<String, dynamic>>> pending() async {
    final records = [
      ...await LocalDatabaseStore.instance.list(statuses: {
        LocalSyncStatus.localOnly,
        LocalSyncStatus.pendingSync,
        LocalSyncStatus.syncFailed,
      }),
    ];
    // Oldest first, whatever order the store lists in.
    records.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return records
        .map((record) => {
              'id': record.id,
              'operation': record.payload['operation'],
              'target': record.entityType,
              'payload': Map<String, dynamic>.from(record.payload)
                ..remove('operation'),
              'created_at': record.createdAt.toIso8601String(),
              'status': record.status.name,
              'last_error': record.lastError,
            })
        .toList(growable: false);
  }
}
