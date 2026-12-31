import 'dart:async';

import 'private_upload_policy.dart';
import 'private_queue_vault.dart';

import '../network/api_exception.dart';
import '../network/frappe_client.dart';
import 'local_database_store.dart';
import 'local_record.dart';
import 'offline_failure.dart';
import 'offline_mutation_store.dart';
import 'queued_request_adapter.dart';

/// What one replay run achieved. [remaining] counts every unsent row, failed
/// rows included, so a caller can tell the user how much is still on the phone.
class OfflineSyncReport {
  const OfflineSyncReport({
    required this.synced,
    required this.failed,
    required this.remaining,
  });

  final int synced;
  final int failed;
  final int remaining;
}

enum _ReplayOutcome { synced, retryLater, failed, skipped }

int _queueOrder(LocalRecord a, LocalRecord b) {
  final byTime = a.createdAt.compareTo(b.createdAt);
  return byTime == 0 ? a.id.compareTo(b.id) : byTime;
}

/// Replays queued writes oldest first, one exponential backoff per row.
/// Statuses of a write that has not reached the server yet.
const unsentQueueStatuses = {
  LocalSyncStatus.localOnly,
  LocalSyncStatus.pendingSync,
  LocalSyncStatus.syncFailed,
};

/// Whether [record] is a queued mutation (it has an `operation`), as opposed to
/// a local mirror or cache row. Shared by the queue, its screen and the counts.
bool isQueuedMutation(LocalRecord record) {
  final op = record.payload['operation'];
  if (op is! String) return false;
  if (op == 'asoud_method' &&
      FrappeClient.isReadOnlyMethod(record.entityType)) {
    return false;
  }
  return true;
}

class OfflineSyncService {
  OfflineSyncService(
    this._client, {
    LocalRecordStore? local,
    this.afterSync,
    this.syncRequests,
    DateTime Function()? clock,
  })  : _local = local ?? LocalDatabaseStore.instance,
        _clock = clock ?? DateTime.now;

  /// Wait before the next retry of a row: ۳۰ ثانیه، ۱، ۲، ۵، ۱۵ دقیقه and then
  /// half an hour for every further attempt.
  static const backoffSchedule = <Duration>[
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(minutes: 30),
  ];

  /// The wait before the [attempt]th retry; the cap holds for every later one.
  static Duration backoffFor(int attempt) =>
      backoffSchedule[(attempt - 1).clamp(0, backoffSchedule.length - 1)];

  final FrappeApiClient _client;
  final LocalRecordStore _local;
  final DateTime Function() _clock;
  final _privateVault = const PrivateQueueVault();
  final Future<void> Function()? afterSync;

  /// Replays the queued generic requests of one company through
  /// `GenericRequestRepository.sync`, so the shared queue can resend request
  /// rows with the repository's own idempotent path instead of reimplementing
  /// it. Null when requests are not wired (tests without requests).
  final Future<void> Function(String company, {required bool retry})?
      syncRequests;

  final StreamController<void> _changes = StreamController<void>.broadcast();
  Future<OfflineSyncReport>? _activeSync;

  /// Without a session there is nothing to replay and no owner to scope by.
  bool get isAuthenticated =>
      _client.isAuthenticated && !isPersonnelRepresentation(_client);

  /// True while a run or a manual retry is in flight.
  bool get isSyncing => _activeSync != null;

  /// Emits whenever the queue or the syncing state changes, for a status widget.
  Stream<void> get changes => _changes.stream;

  Future<OfflineSyncReport> syncNow() {
    final active = _activeSync;
    if (active != null) return active;
    late final Future<OfflineSyncReport> run;
    run = _runAll().whenComplete(() {
      _activeSync = null;
      _notify();
    });
    _activeSync = run;
    _notify();
    return run;
  }

  /// Every write still waiting for the server that belongs to the signed-in
  /// user on the current server, oldest first: raw queued mutations and the
  /// offline requests saved by `GenericRequestRepository` together. Rows of
  /// another user or another server are left in the store and never shown.
  Future<List<LocalRecord>> unsent() async {
    final context = _context;
    final scope = await _scope();
    if (scope == null) return const <LocalRecord>[];
    final rows = [...await _unsentFor(scope), ...await _requestsFor(scope)]
      ..sort(_queueOrder);
    final safeRows = <LocalRecord>[];
    for (final row in rows) {
      if (context != _context || !isAuthenticated) return const [];
      if (row.payload[privateQueueMarker] == true) {
        try {
          if (await _privateVault.deletionPending(row)) {
            if (context != _context || !isAuthenticated) return const [];
            await discardReturning(row.id);
            continue;
          }
        } catch (_) {
          // A failed secure-storage operation keeps the scoped marker for retry.
        }
      }
      final safe = await _quarantinePrivate(row, scope, context);
      if (_ownedBy(safe, scope)) safeRows.add(safe);
    }
    return context == _context && isAuthenticated ? safeRows : const [];
  }

  Future<LocalRecord> _quarantinePrivate(LocalRecord row, QueueScope scope,
      ({int session, int office})? context) async {
    if (row.payload[privateQueueMarker] == true ||
        !privateUploadOperation(row.entityType, row.payload) ||
        !_ownedBy(row, scope) || _client is! FrappeClient) return row;
    final queue = OfflineMutationStore.instance;
    if (!queue.tryReplay(row.id)) return row;
    try {
      final latest = await _local.get(row.id);
      if (latest == null || latest.payload[privateQueueMarker] == true ||
          !_ownedBy(latest, scope) || !unsentQueueStatuses.contains(latest.status) ||
          !privateUploadOperation(latest.entityType, latest.payload) ||
          context != _context) return latest ?? row;
      await _privateVault.retain(latest);
      if (context != _context || !isAuthenticated) return row;
      final still = await _local.get(row.id);
      if (still == null || still.updatedAt != latest.updatedAt ||
          !_ownedBy(still, scope) || context != _context) return still ?? row;
      final local = _local;
      if (local is! LocalDatabaseStore) return still;
      if (!await local.redactPrivateQueueRow(
          latest, _privateVault.marker(latest), privateUploadReviewMessage)) {
        return await _local.get(latest.id) ?? row;
      }
      return await _local.get(latest.id) ?? row;
    } catch (_) {
      // Preserve source data if platform secure storage is unavailable.
      // No raw payload or storage error is logged and replay remains blocked.
      return row;
    } finally {
      queue.releaseSend(row.id);
    }
  }

  Future<Map<String, dynamic>> reviewPrivate(String id) async {
    final context = _context;
    final scope = await _scope();
    final row = await _local.get(id);
    if (scope == null || row == null || context != _context || !_ownedBy(row, scope) ||
        !privateUploadOperation(row.entityType, row.payload)) {
      throw FrappeClient.queueContextChanged;
    }
    final payload = row.payload[privateQueueMarker] == true
        ? await _privateVault.review(row) : row.payload;
    if (context != _context || !isAuthenticated) throw FrappeClient.queueContextChanged;
    return payload;
  }

  Future<int> unsentCount() async => (await unsent()).length;

  /// The owner and server a queued row must carry to belong to the signed-in
  /// user; null while there is no session to scope by.
  Future<({String owner, String server})?> _scope() async {
    if (!isAuthenticated) return null;
    final context = _context;
    final String owner;
    try {
      owner = (await _client.getCurrentUser()).userId;
    } on ApiException catch (error) {
      if (error.code == 'QUEUE_CONTEXT_CHANGED' || error.isUnauthorized) {
        return null;
      }
      rethrow;
    }
    if (!isAuthenticated || _context != context) return null;
    return (owner: owner, server: _server());
  }

  ({int session, int office})? get _context =>
      _client is FrappeClient ? _client.queueContext : null;

  bool _officeMatches(LocalRecord record) {
    final client = _client;
    if (isQueuedRequest(record)) {
      final company = requestCompanyOf(record);
      return company != null &&
          (client is! FrappeClient || company == client.queueOffice);
    }
    final originalOffice = record.payload[queuedOfficeKey];
    if (client is! FrappeClient) return originalOffice == null;
    final company = queuedPayloadCompany(record.payload);
    if (originalOffice != null &&
        (originalOffice is! String ||
            originalOffice.trim().isEmpty ||
            (company != null &&
                originalOffice != company &&
                record.entityType != selectQueuedOfficeMethod))) {
      return false;
    }
    final office = originalOffice ?? company;
    if (office != null) return office == client.queueOffice;
    // Older sensitive rows with no proven office retain their original data
    // locally. Their subjects must never be shown in a different office.
    return !queueRequiresOffice(record.entityType);
  }

  bool _ownedBy(LocalRecord record, ({String owner, String server}) scope) =>
      _officeMatches(record) &&
      (isQueuedRequest(record)
          ? isRequestOwnedBy(record, scope)
          : record.payload['_asoud_owner'] == scope.owner &&
              record.payload['_asoud_server'] == scope.server);

  /// Every queued mutation on the device, regardless of owner or server.
  Future<List<LocalRecord>> _queued() async =>
      (await _local.list(statuses: unsentQueueStatuses))
          .where(isQueuedMutation)
          .toList();

  /// Every offline request outbox row still waiting for (or refused by) the
  /// server, regardless of owner or server; synced requests live on the server.
  Future<List<LocalRecord>> _requestOutbox() async =>
      (await _local.list(entityType: genericRequestOutboxEntity))
          .where((row) => row.status != LocalSyncStatus.synced)
          .toList();

  /// The offline request rows of the signed-in user on the current server.
  Future<List<LocalRecord>> _requestsFor(QueueScope scope) async =>
      (await _requestOutbox()).where((row) => _ownedBy(row, scope)).toList();

  Future<List<LocalRecord>> _unsentFor(
      ({String owner, String server}) scope) async {
    final rows = (await _queued())
        .where((record) => _ownedBy(record, scope))
        .toList()
      ..sort(_queueOrder);
    return rows;
  }

  /// Records deliberately kept only on this device (such as offline-demo
  /// requests) are not replayable mutations, but they still mean the phone
  /// holds data and the dashboard must not report a fully sent queue.
  Future<int> localOnlyCount() async =>
      (await _local.list(statuses: {LocalSyncStatus.localOnly}))
          .where((row) => row.entityType == 'generic_request_outbox')
          .length;

  /// A manual retry of one row: it clears the backoff and is sent right away.
  /// For an offline request row the resend runs through the repository's own
  /// sync path, so the idempotent send stays the server contract it already is.
  Future<void> retry(String id) async {
    final scope = await _scope();
    if (scope == null) return;
    final record = await _local.get(id);
    if (record != null && isQueuedRequest(record)) {
      if (!_ownedBy(record, scope)) return;
      await _resendRequests(scope, retry: true);
      return;
    }
    await _retryOwned(id, scope);
  }

  /// The send part of [retry], guarded so only a row of the signed-in user is
  /// touched and only while that user is still the one signed in.
  Future<void> _retryOwned(
      String id, ({String owner, String server}) scope) async {
    final queue = OfflineMutationStore.instance;
    if (!queue.tryReplay(id)) return;
    final context = _context;
    try {
      if (!await _resetPending(id, scope, context)) return;
      final current = await _scope();
      if (current != scope || context != _context) return;
      // The replay must use the row as stored now, with a fresh budget.
      final updated = await _local.get(id);
      if (updated != null && context == _context && _ownedBy(updated, scope)) {
        await _replayOwned(updated);
      }
    } finally {
      queue.releaseSend(id);
      _notify();
    }
  }

  Future<bool> _resetPending(
      String id, QueueScope scope, ({int session, int office})? context) async {
    final record = await _local.get(id);
    if (context != _context ||
        record == null ||
        !unsentQueueStatuses.contains(record.status) ||
        !_ownedBy(record, scope)) {
      return false;
    }
    if (privateUploadOperation(record.entityType, record.payload)) {
      await _local.setStatus(id, LocalSyncStatus.syncFailed, error: privateUploadReviewMessage);
      return false;
    }
    if (!_canReplayPayload(record)) {
      await _reportIncompatible(record);
      return false;
    }
    await _local.setStatus(id, LocalSyncStatus.pendingSync, attempts: 0);
    return true;
  }

  /// A manual resend of the whole queue; every row gets a fresh attempt budget.
  Future<void> sendAll() async {
    final scope = await _scope();
    if (scope == null) return;
    final context = _context;
    final queue = OfflineMutationStore.instance;
    for (final record in await _unsentFor(scope)) {
      if (!queue.tryReplay(record.id)) continue;
      try {
        await _resetPending(record.id, scope, context);
      } finally {
        queue.releaseSend(record.id);
      }
    }
    if (context != _context) return;
    await syncNow();
    await _resendRequests(scope, retry: true);
  }

  /// A manual resend through the per-row retry path, so every queued write
  /// (failed ones included) gets a fresh attempt budget and is sent right away.
  Future<void> retryAll() async {
    final scope = await _scope();
    if (scope == null) return;
    final context = _context;
    for (final record in await _unsentFor(scope)) {
      if (context != _context) return;
      await _retryOwned(record.id, scope);
    }
    if (context == _context) await _resendRequests(scope, retry: true);
  }

  /// Replays the offline request rows of [scope] through `syncRequests`, once
  /// per company holding a waiting row. With [retry] false the repository
  /// skips rows the server refused (they keep waiting for the user).
  Future<void> _resendRequests(QueueScope scope, {required bool retry}) async {
    final sync = syncRequests;
    if (sync == null) return;
    final companies = <String>{};
    final client = _client;
    final context = _context;
    for (final row in await _requestsFor(scope)) {
      final company = requestCompanyOf(row);
      if (company != null &&
          (client is! FrappeClient || client.queueOffice == company)) {
        companies.add(company);
      }
    }
    // Deterministic order: every run of «ارسال دوباره همه» resends the same
    // companies in the same sequence.
    final ordered = companies.toList()..sort();
    for (final company in ordered) {
      if (context != _context) return;
      await sync(company, retry: retry);
    }
    _notify();
  }

  /// Drops one queued write and the local row it mirrored, so no phantom draft
  /// survives the discard.
  Future<void> discard(String id) async {
    await discardReturning(id);
  }

  /// Removes a queued write and its local mirror like [discard], but returns the
  /// removed rows so the screen can offer an undo. Put them back with [restore].
  Future<List<LocalRecord>> discardReturning(String id) async {
    final context = _context;
    final record = await _local.get(id);
    if (record == null) return const [];
    final scope = await _scope();
    if (context != _context || scope == null || !_ownedBy(record, scope)) {
      // Another user's queued write: it is never listed here, so a discard of
      // it must leave the store untouched.
      return const [];
    }
    final removed = <LocalRecord>[record];
    final mirror = _mirrorOf(record.entityType, record.payload);
    if (mirror != null) {
      final candidates = await _local.list(entityType: mirror.entityType);
      for (final candidate in candidates
          .where((row) => mirror.matches(row) && _ownsMirror(row))) {
        removed.add(candidate);
      }
    }
    if (context != _context) return const [];
    if (record.payload[privateQueueMarker] == true) {
      await _privateVault.delete(record);
    }
    for (final row in removed) {
      await _local.delete(row.id);
    }
    if (record.payload[privateQueueMarker] == true) {
      await _privateVault.finishDeletion(record);
    }
    _notify();
    return removed;
  }

  /// Puts back rows removed by [discardReturning]: the undo of a discard.
  Future<void> restore(List<LocalRecord> records) async {
    if (records.isEmpty || records.first.payload[privateQueueMarker] == true) return;
    final context = _context;
    final scope = await _scope();
    if (scope == null || context != _context || !_ownedBy(records.first, scope)) {
      return;
    }
    final mirror = _mirrorOf(records.first.entityType, records.first.payload);
    for (final record in records) {
      if (context != _context || !isAuthenticated) return;
      if (!_ownedBy(record, scope) &&
          !(mirror?.matches(record) == true &&
              mirror!.entityType == record.entityType &&
              _ownsMirror(record))) {
        continue;
      }
      await _local.save(
        id: record.id,
        entityType: record.entityType,
        payload: record.payload,
        status: record.status,
        attempts: record.attempts,
        nextAttemptAt: record.nextAttemptAt,
      );
      if (record.lastError != null || record.remoteId != null) {
        await _local.setStatus(
          record.id,
          record.status,
          remoteId: record.remoteId,
          error: record.lastError,
          attempts: record.attempts,
          nextAttemptAt: record.nextAttemptAt,
        );
      }
    }
    _notify();
  }

  Future<OfflineSyncReport> _runAll() async {
    final context = _context;
    final report = await _run();
    if (context != _context) return report;
    await _syncQueuedRequests();
    if (context == _context) await afterSync?.call();
    return report;
  }

  /// Replays the offline requests along with the raw mutations, so a pending
  /// request does not linger after the network returns: the home bar counts it
  /// and must report it sent again once it actually reached the server.
  Future<void> _syncQueuedRequests() async {
    final scope = await _scope();
    if (scope == null) return;
    await _resendRequests(scope, retry: false);
  }

  Future<OfflineSyncReport> _run() async {
    var synced = 0;
    var failed = 0;
    final all = await _queued();
    final scope = await _scope();
    if (scope == null || all.isEmpty) {
      return OfflineSyncReport(synced: 0, failed: 0, remaining: all.length);
    }
    final owner = scope.owner;
    final server = scope.server;
    final api = _client;
    // A restored office may be a display hint. Confirm current access on the
    // server before replay, without changing the selected office.
    if (api is FrappeClient &&
        api.queueOffice == null &&
        all.any((row) =>
            queueRequiresOffice(row.entityType) &&
            row.payload['_asoud_owner'] == owner &&
            row.payload['_asoud_server'] == server)) {
      try {
        await api.callMethod('asoud_erp.api.v1.session.login_state');
      } on ApiException {
        // The office-bound operation remains pending until scope is confirmed.
      }
      if (await _scope() != scope) {
        return OfflineSyncReport(synced: 0, failed: 0, remaining: all.length);
      }
    }
    final context = _context;
    final mine = all.where((record) => _ownedBy(record, scope)).toList()
      ..sort(_queueOrder);
    final now = _clock();
    // A row the queue will not retry on its own still holds back everything
    // that writes the same server record; unrelated rows keep moving.
    final blocked = <String>{};

    rows:
    for (final record in mine) {
      if (context != _context ||
          await _scope() != scope ||
          context != _context) {
        break;
      }
      if (record.status == LocalSyncStatus.syncFailed &&
          record.nextAttemptAt == null) {
        // A validation failure waits for the user; only a manual retry sends it.
        _block(blocked, record);
        continue;
      }
      final key = _entityKey(record);
      if (key != null && blocked.contains(key)) continue;
      final deadline = record.nextAttemptAt;
      if (deadline != null && deadline.isAfter(now)) {
        // Backoff has not elapsed, so the prerequisite is still missing.
        _block(blocked, record);
        continue;
      }
      switch (await _replay(record, owner: owner, server: server)) {
        case _ReplayOutcome.synced:
          synced++;
        case _ReplayOutcome.failed:
          failed++;
          _block(blocked, record);
        case _ReplayOutcome.retryLater:
          break rows;
        case _ReplayOutcome.skipped:
          continue rows;
      }
    }

    return OfflineSyncReport(
      synced: synced,
      failed: failed,
      remaining: (await _queued()).length,
    );
  }

  Future<_ReplayOutcome> _replay(
    LocalRecord record, {
    required String owner,
    required String server,
  }) async {
    final queue = OfflineMutationStore.instance;
    if (!queue.tryReplay(record.id)) {
      return _ReplayOutcome.retryLater;
    }
    final context = _context;
    try {
      final current = await _local.get(record.id);
      if (context != _context) return _ReplayOutcome.retryLater;
      if (current == null ||
          !unsentQueueStatuses.contains(current.status) ||
          !_ownedBy(current, (owner: owner, server: server))) {
        return _ReplayOutcome.skipped;
      }
      return await _replayOwned(current);
    } finally {
      queue.releaseSend(record.id);
    }
  }

  Future<_ReplayOutcome> _replayOwned(LocalRecord record) async {
    if (privateUploadOperation(record.entityType, record.payload)) {
      await _local.setStatus(record.id, LocalSyncStatus.syncFailed,
          error: privateUploadReviewMessage);
      return _ReplayOutcome.failed;
    }
    if (!_canReplayPayload(record)) {
      await _reportIncompatible(record);
      return _ReplayOutcome.failed;
    }
    final context = _context;
    final selectsOffice =
        record.entityType == 'asoud_erp.api.v1.setup.set_default_office';
    final payload = Map<String, dynamic>.from(record.payload)
      ..remove('operation')
      ..remove('_asoud_owner')
      ..remove('_asoud_server')
      ..remove(queuedOfficeKey)
      ..remove(_replayKey);
    final dynamic response;
    try {
      response = await _client.replayOfflineMutation(
        mutationId: record.payload[_replayKey] as String? ?? record.id,
        operation: record.payload['operation'] as String,
        target: record.entityType,
        data: payload,
      );
    } catch (error) {
      if (error is ApiException && error.code == 'QUEUE_CONTEXT_CHANGED') {
        // The outcome is unknown to this context. Keep the same staged key
        // without applying the old response/error to the new office.
        return _ReplayOutcome.retryLater;
      }
      final attempt = record.attempts + 1;
      final message = offlineFailureMessage(error);
      if (_shouldPause(error)) {
        await _local.setStatus(
          record.id,
          LocalSyncStatus.pendingSync,
          error: message,
          attempts: attempt,
          nextAttemptAt: _clock().add(backoffFor(attempt)),
        );
        return _ReplayOutcome.retryLater;
      }
      // A validation failure is the user's to fix: no deadline, no auto retry.
      await _local.setStatus(
        record.id,
        LocalSyncStatus.syncFailed,
        error: message,
        attempts: attempt,
      );
      return _ReplayOutcome.failed;
    }
    if (context != _context && !selectsOffice) return _ReplayOutcome.retryLater;
    try {
      // Before the row is marked sent: if this stops half way, the same key
      // returns the same response and the rest is done again.
      await _rebaseLaterPartyEdits(record, response);
      await _local.setStatus(record.id, LocalSyncStatus.synced, attempts: 0);
    } catch (_) {
      // The response was validated but the local update failed. Leave the
      // original row recoverable; never replace the idempotency key.
      return _ReplayOutcome.retryLater;
    }
    if (context == _context) {
      await _reconcileDomainRecord(
          record.entityType, payload, response, context);
    }
    return _ReplayOutcome.synced;
  }

  bool _canReplayPayload(LocalRecord record) {
    final operation = record.payload['operation'];
    final replayKey = record.payload[_replayKey];
    return operation is String &&
        validQueuedOperation(operation, record.entityType) &&
        (replayKey == null || replayKey is String && replayKey.isNotEmpty) &&
        !hasQueueCredentials(record.payload);
  }

  Future<void> _reportIncompatible(LocalRecord record) => _local.setStatus(
      record.id, LocalSyncStatus.syncFailed,
      error:
          'قالب قدیمی این نوشته برای ارسال قابل تبدیل نیست. نوشته روی دستگاه حفظ شد.');

  /// Set on a queued edit whose revision was moved forward. The server ties a
  /// key to the payload it first saw, so changed content gets a new key.
  static const _replayKey = '_asoud_replay_key';

  /// A queued person edit moves the revision of its row, which would refuse the
  /// edits queued after it on top of it. Those made on the same base take the
  /// new revision. A refused edit moves nothing, so a change by someone else
  /// still refuses all of them.
  Future<void> _rebaseLaterPartyEdits(
      LocalRecord sent, dynamic response) async {
    if (!sent.entityType.endsWith('.party.save_party') || response is! Map) {
      return;
    }
    final name = sent.payload['name'];
    final base = sent.payload['revision'];
    final next = response['profile_revision'];
    if (name == null || base is! String || next is! String) return;
    for (final row in await _local.list(
        entityType: sent.entityType, statuses: unsentQueueStatuses)) {
      if (row.id == sent.id ||
          _queueOrder(row, sent) < 0 ||
          row.payload['name'] != name ||
          row.payload['revision'] != base ||
          queuedPayloadCompany(row.payload) !=
              queuedPayloadCompany(sent.payload) ||
          const ['_asoud_owner', '_asoud_server', queuedOfficeKey]
              .any((key) => row.payload[key] != sent.payload[key])) {
        continue;
      }
      // A base it shared with a sent edit cannot have reached the server under
      // its old key: the server would have refused the edit just sent.
      final queue = OfflineMutationStore.instance;
      final key = queue.reserveSend();
      queue.releaseSend(key);
      await _local.save(
          id: row.id,
          entityType: row.entityType,
          payload: {...row.payload, 'revision': next, _replayKey: key},
          status: row.status);
      // Saving drops the reason and keeps the old deadline; restore the one and
      // make the row due.
      await _local.setStatus(row.id, row.status,
          error: row.lastError, attempts: 0);
    }
  }

  bool _shouldPause(Object error) =>
      isRetryableOfflineFailure(error) ||
      (error is ApiException && error.kind == ApiFailureKind.unauthenticated);

  String _server() =>
      _client is FrappeClient ? _client.serverIdentity : 'injected-client';

  /// The server record a queued row writes. Rows that share it must reach the
  /// server in order, so the id inside the payload is part of the identity.
  static String? _entityKey(LocalRecord record) {
    for (final field in const ['name', 'id', 'record_id', 'docname']) {
      final value = record.payload[field]?.toString().trim();
      if (value != null && value.isNotEmpty) {
        return '${record.entityType}|$value';
      }
    }
    return null;
  }

  static void _block(Set<String> blocked, LocalRecord record) {
    final key = _entityKey(record);
    if (key != null) blocked.add(key);
  }

  Future<void> _reconcileDomainRecord(
    String target,
    Map<String, dynamic> payload,
    dynamic response,
    ({int session, int office})? context,
  ) async {
    final mirror = _mirrorOf(target, payload);
    if (mirror == null) return;
    final candidates = await _local.list(entityType: mirror.entityType);
    for (final candidate
        in candidates.where((row) => mirror.matches(row) && _ownsMirror(row))) {
      if (context != _context) return;
      await _local.setStatus(
        candidate.id,
        LocalSyncStatus.synced,
        remoteId: _remoteId(response),
      );
    }
  }

  bool _ownsMirror(LocalRecord row) {
    final client = _client;
    if (client is! FrappeClient ||
        !const {'party_profile', 'floating_detail'}.contains(row.entityType)) {
      return true;
    }
    final scope =
        client.officeCacheScope(company: queuedPayloadCompany(row.payload));
    return scope != null && row.payload['cache_scope'] == scope;
  }

  void _notify() {
    if (_changes.isClosed) return;
    _changes.add(null);
  }

  String? _remoteId(dynamic response) {
    if (response is! Map) return null;
    return (response['name'] ?? response['id'] ?? response['company'])
        ?.toString();
  }
}

/// The local row a queued write kept as its draft on this device.
_LocalMirror? _mirrorOf(String target, Map<String, dynamic> payload) {
  if (target.endsWith('.setup.save_office')) {
    final name = (payload['company'] ?? payload['company_name'])?.toString();
    return _LocalMirror(
        'office', (record) => record.payload['company']?.toString() == name);
  }
  if (target.endsWith('.setup.update_company_settings')) {
    final company = payload['company']?.toString();
    return _LocalMirror(
      'company_accounting_settings',
      (record) =>
          record.id == 'company-settings:${Uri.encodeComponent(company ?? '')}',
    );
  }
  if (target.endsWith('.setup.update_account_code_settings')) {
    final company = payload['company']?.toString();
    return _LocalMirror(
      'account_code_settings',
      (record) =>
          record.id == 'account-code:${Uri.encodeComponent(company ?? '')}',
    );
  }
  if (target.endsWith('.setup.create_fiscal_year')) {
    final company = payload['company']?.toString() ?? '';
    final year = payload['fiscal_year']?.toString();
    return _LocalMirror('fiscal_year:$company',
        (record) => record.payload['year']?.toString() == year);
  }
  if (target.contains('.account.create_account') ||
      target.contains('.account.update_account')) {
    final company = payload['company']?.toString() ?? '';
    final id = payload['account']?.toString();
    final title = payload['account_name']?.toString();
    return _LocalMirror(
        'account:$company',
        (record) =>
            (id != null && record.payload['id']?.toString() == id) ||
            record.payload['title']?.toString() == title);
  }
  if (target.endsWith('.detail_group.save_detail_group') ||
      target.endsWith('.detail_group.disable_detail_group')) {
    final id = payload['name']?.toString();
    final code = payload['group_code']?.toString();
    return _LocalMirror(
        'detail_group',
        (record) =>
            (id != null && record.payload['id']?.toString() == id) ||
            (code != null && record.payload['code']?.toString() == code));
  }
  if (target.endsWith('.party.save_party') ||
      target.endsWith('.party.disable_party')) {
    final id = payload['name']?.toString();
    final title = payload['display_name']?.toString();
    final identityRequestId = payload['identity_request_id'];
    return _LocalMirror('party_profile', (record) {
      if (id != null) return record.payload['id'] == id;
      if (identityRequestId != null) {
        return record.payload['identity_request_id'] == identityRequestId;
      }
      return title != null && record.payload['display_name'] == title;
    });
  }
  if (target.contains('.floating_detail.')) {
    final id = payload['name']?.toString();
    final title = payload['title']?.toString();
    final group = payload['detail_group']?.toString();
    return _LocalMirror(
        'floating_detail',
        (record) =>
            (id != null && record.payload['id']?.toString() == id) ||
            (title != null &&
                record.payload['title']?.toString() == title &&
                record.payload['group_id']?.toString() == group));
  }
  return null;
}

class _LocalMirror {
  const _LocalMirror(this.entityType, this.matches);

  final String entityType;
  final bool Function(LocalRecord) matches;
}
