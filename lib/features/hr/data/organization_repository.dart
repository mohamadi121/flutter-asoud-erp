import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import '../../../core/network/frappe_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/offline/local_database_store.dart';
import '../../../core/offline/local_record.dart';
import '../../../core/offline/offline_failure.dart';
import '../domain/organization_chart.dart';

class OrganizationSnapshot {
  const OrganizationSnapshot(this.rows, this.revision, this.pending,
      {this.server, this.rejected = false, this.warnings = const []});
  final List<OrgPosition> rows;
  final int revision;
  final bool pending, rejected;
  final OrganizationSnapshot? server;
  final List<String> warnings;
}

class OrganizationEmployee {
  const OrganizationEmployee(this.id, this.displayName,
      {this.personnelCode = ''});
  final String id, displayName, personnelCode;
}

class OrganizationRepository {
  OrganizationRepository(this.client, {LocalRecordStore? local})
      : local = local ?? localStoreFor(client) {
    _session = client.authenticationChanges.listen((_) {
      _epoch++;
      _photos.clear();
    });
  }
  final FrappeApiClient client;
  final LocalRecordStore local;
  void invalidateEmployeePhotos() => _photos.clear();
  Future<Map<String, String>> designations(String company) async {
    final result = await designationOptions(company);
    return {
      for (final row in (result['designations'] as List? ?? const []).whereType<Map>())
        '${row['name']}': '${row['designation_name']}',
    };
  }

  Future<Map<String, dynamic>> designationOptions(String company) async {
    final (_, epoch) = await _scope(company);
    final result = await _call('list_designations', {'company': company});
    _check(epoch);
    return result;
  }

  Future<(String, String)> addDesignation(String company, String title) async {
    final (_, epoch) = await _scope(company, write: true);
    final result = await _call('save_designation', {'company': company, 'title': title});
    _check(epoch);
    final name = result['name'], label = result['designation_name'];
    if (name is! String || label is! String) throw const ApiException.protocol();
    return (name, label);
  }
  Future<Map<String, dynamic>> correctDesignations(String company,
      List<Map<String, dynamic>> changes, {String? previewToken}) async {
    final (_, epoch) = await _scope(company, write: true);
    final result = await _call('save_designation', {
      'company': company, 'changes': changes,
      'preview': previewToken == null ? 1 : 0,
      'confirmed': previewToken == null ? 0 : 1,
      if (previewToken != null) 'expected_preview': previewToken,
    });
    _check(epoch);
    return result;
  }
  Future<Map<String, dynamic>> previewImport(
      String company, Map<String, dynamic> payload) async {
    final (_, epoch) = await _scope(company, write: true);
    final result =
        await _call('preview_import', {'company': company, 'payload': payload});
    _check(epoch);
    return result;
  }

  Future<void> applyImport(
      String company, Map<String, dynamic> payload, int revision) async {
    final (_, epoch) = await _scope(company, write: true);
    await _call('apply_import',
        {'company': company, 'payload': payload, 'revision': revision});
    _check(epoch);
  }

  /// Session-scoped photo cache. Each employee is requested at most once: the
  /// future itself is cached, so concurrent reads share it, and a null (no
  /// photo) answer or a failure is kept too until the session changes.
  Future<Uint8List?> employeePhoto(String company, String employee) {
    if (_photoCompany != company) {
      _photos.clear();
      _photoCompany = company;
    }
    final key = '$company\n$employee';
    final cached = _photos.remove(key);
    if (cached != null) {
      // Re-insert so this entry becomes the most recently used one.
      _photos[key] = cached;
      return cached;
    }
    final photo = _fetchPhoto(company, employee);
    _photos[key] = photo;
    return photo;
  }

  static const maxPhotoRequests = 4;
  int _activePhotos = 0;
  final _photoQueue = <Completer<void>>[];

  Future<void> _acquirePhotoSlot() async {
    if (_activePhotos < maxPhotoRequests) {
      _activePhotos++;
      return;
    }
    final turn = Completer<void>();
    _photoQueue.add(turn);
    await turn.future;
  }

  void _releasePhotoSlot() {
    if (_photoQueue.isEmpty) {
      _activePhotos--;
    } else {
      _photoQueue.removeAt(0).complete();
    }
  }

  Future<Uint8List?> _fetchPhoto(String company, String employee) async {
    await _acquirePhotoSlot();
    try {
      return await _fetchPhotoNow(company, employee);
    } finally {
      _releasePhotoSlot();
    }
  }

  Future<Uint8List?> _fetchPhotoNow(String company, String employee) async {
    final (_, epoch) = await _scope(company);
    final result = await _call(
        'employee_photo', {'company': company, 'employee': employee});
    _check(epoch);
    return result['content'] == null
        ? null
        : base64Decode(result['content'] as String);
  }

  Future<Map<String, dynamic>> units(String company) async {
    final (key, epoch) = await _scope(company);
    Map<String, dynamic> data;
    try {
      data = await _call('list_units', {'company': company});
      _check(epoch);
      await local.save(
          id: '$key:units',
          entityType: 'organization_units',
          payload: data,
          status: LocalSyncStatus.synced);
    } catch (e) {
      _check(epoch);
      if (e is! TimeoutException && !isRetryableOfflineFailure(e)) rethrow;
      final cached = await local.get('$key:units');
      if (cached == null) rethrow;
      data = cached.payload;
    }
    _check(epoch);
    return data;
  }

  Future<Map<String, dynamic>> saveUnit(String company, Map<String, dynamic> payload) async {
    final (_, epoch) = await _scope(company, write: true);
    // Explicit online writes only: do not report a queued unit as created.
    final result = await _call('save_unit', {'company': company, 'payload': payload});
    _check(epoch);
    return result;
  }

  Future<Map<String, dynamic>> previewDeletePosition(String company, String code, int revision) async {
    final (_, epoch) = await _scope(company, write: true);
    final result = await _call('preview_delete_position', {'company': company, 'code': code, 'revision': revision});
    _check(epoch);
    return result;
  }

  Future<Map<String, dynamic>> previewDeleteUnit(
      String company, String name, String modified) async {
    final (_, epoch) = await _scope(company, write: true);
    final result = await _call('preview_delete_unit',
        {'company': company, 'name': name, 'modified': modified});
    _check(epoch);
    return result;
  }

  Future<void> deleteUnit(String company, String name, String modified) async {
    final (_, epoch) = await _scope(company, write: true);
    await _call('delete_unit',
        {'company': company, 'name': name, 'modified': modified});
    _check(epoch);
  }

  late final StreamSubscription<bool> _session;
  int _epoch = 0;
  final _photos = <String, Future<Uint8List?>>{};
  String? _photoCompany;
  Stream<bool> get authenticationChanges => client.authenticationChanges;
  Future<void> dispose() async {
    _epoch++;
    _photos.clear();
    await _session.cancel();
  }

  Future<(String, int)> _scope(String company, {bool write = false}) async {
    final epoch = _epoch;
    // Allow the client's bounded transport to reach its authenticated offline
    // fallback; a shorter outer timeout would skip that fallback entirely.
    final user =
        await client.getCurrentUser().timeout(const Duration(seconds: 40));
    _check(epoch);
    final allowed = {
      'System Manager',
      'HR Manager',
      'Administrator',
      if (!write) 'HR User'
    };
    final isAllowed = user.permissions.contains('business.scope_checked')
        ? user.permissionCompany == company && user.permissions.contains(write ? 'organization.manage' : 'organization.read')
        : user.isSystemAdmin || user.roles.any(allowed.contains);
    if (user.userId.isEmpty || !isAllowed) {
      throw const ApiException(
          kind: ApiFailureKind.forbidden,
          message: 'دسترسی به ساختار سازمانی مجاز نیست.');
    }
    final server = client is FrappeClient
        ? (client as FrappeClient).serverIdentity
        : 'injected-client-${identityHashCode(client)}';
    // Never adopt ownerless legacy cache entries.
    return (
      'org-v2:${Uri.encodeComponent(jsonEncode([
            server,
            user.userId,
            company
          ]))}',
      epoch
    );
  }

  void _check(int epoch) {
    if (_epoch != epoch || !client.isAuthenticated) {
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated,
          message: 'نشست تغییر کرده است؛ دوباره وارد شوید.');
    }
  }

  OrganizationSnapshot decode(Map<String, dynamic> data, bool pending,
      {OrganizationSnapshot? server, bool rejected = false}) {
    final rawRevision = data['revision'];
    final revision = rawRevision is num
        ? rawRevision.toInt()
        : int.tryParse(rawRevision?.toString() ?? '0') ?? 0;
    final rawRows = data['rows'];
    if (rawRows != null && rawRows is! List) {
      throw const ApiException.protocol();
    }
    final rows = (rawRows is List ? rawRows : const [])
        .whereType<Map>()
        .map((e) => OrgPosition.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    validateOrganization(rows);
    return OrganizationSnapshot(rows, revision, pending,
        server: server,
        rejected: rejected,
        warnings: (data['warnings'] as List? ?? const [])
            .map((e) => e.toString())
            .toList());
  }

  Future<Map<String, dynamic>> _call(
      String method, Map<String, dynamic> data) async {
    // Reads stay on the raw transport; they must never be staged as mutations.
    final response = await client
        .callMethod('asoud_erp.api.v1.organization.$method', data: data)
        .timeout(const Duration(seconds: 15));
    final envelope = response['message'];
    if (envelope is! Map ||
        envelope['meta'] is! Map ||
        (envelope['meta'] as Map)['api_version'] != 'v1') {
      throw const ApiException.protocol();
    }
    return AsoudApiResponse<Map<String, dynamic>>.parse(
        Map<String, dynamic>.from(envelope),
        (value) => Map<String, dynamic>.from(value as Map)).data;
  }

  Future<Map<String, dynamic>> _write(
      String method, Map<String, dynamic> data) async {
    // Chart writes go through the shared offline queue so they are staged
    // and replayed automatically; the queue rethrows while offline and the
    // local draft stays pending for the manual "همگام‌سازی" replay.
    final value = await client
        .callAsoudMethod('asoud_erp.api.v1.organization.$method', data: data)
        .timeout(const Duration(seconds: 15));
    if (value is! Map) throw const ApiException.protocol();
    return Map<String, dynamic>.from(value);
  }

  bool _offlineFailure(Object e) =>
      e is TimeoutException ||
      isRetryableOfflineFailure(e) ||
      isQueuedOffline(e);

  /// Marks staged queue rows for an already-applied chart as synced so the
  /// automatic replay does not send the same rows a second time. Matching on
  /// company plus the exact row payload keeps other companies' drafts intact.
  Future<void> _supersedeStaged(String company, List<OrgPosition>? rows,
      {String? owner, String? server}) async {
    final fingerprint = rows == null ? null : jsonEncode(rows.map((row) => row.toJson()).toList());
    final staged = await local.list(statuses: {
      LocalSyncStatus.localOnly,
      LocalSyncStatus.pendingSync,
      LocalSyncStatus.syncFailed,
    });
    for (final record in staged) {
      if (record.payload['operation'] is! String) continue;
      if (!record.entityType.endsWith('.save_chart')) continue;
      if (owner != null && record.payload['_asoud_owner'] != owner) continue;
      if (server != null && record.payload['_asoud_server'] != server) continue;
      final payload = record.payload['payload'];
      if (payload is! Map) continue;
      if ('${payload['company']}' != company) continue;
      if (fingerprint != null && jsonEncode(payload['rows']) != fingerprint) continue;
      await local.setStatus(record.id, LocalSyncStatus.synced);
    }
  }

  Future<OrganizationSnapshot> load(String company) async {
    if (!client.isAuthenticated) {
      return const OrganizationSnapshot([], 0, false);
    }
    final (key, epoch) = await _scope(company);
    final cached = await local.get(key);
    final draft = await local.get('$key:draft');
    _check(epoch);
    late final OrganizationSnapshot server;
    try {
      final data = await _call('get_chart', {'company': company});
      _check(epoch);
      server = decode(data, false);
      await local.save(
          id: key,
          entityType: 'organization_chart',
          payload: data,
          status: LocalSyncStatus.synced);
    } catch (e) {
      _check(epoch);
      if (e is! TimeoutException && !isRetryableOfflineFailure(e)) rethrow;
      if (draft != null) {
        return decode(draft.payload, true,
            rejected: draft.status == LocalSyncStatus.syncFailed);
      }
      return cached == null
          ? const OrganizationSnapshot([], 0, false)
          : decode(cached.payload, false);
    }
    _check(epoch);
    return draft == null
        ? server
        : decode(draft.payload, true,
            server: server,
            rejected: draft.status == LocalSyncStatus.syncFailed);
  }

  Future<bool> _hasPendingStagedChart(String company, {String? owner, String? server}) async {
    final staged = await local.list(statuses: {
      LocalSyncStatus.localOnly,
      LocalSyncStatus.pendingSync,
      LocalSyncStatus.syncFailed,
    });
    for (final record in staged) {
      if (record.payload['operation'] is! String) continue;
      if (!record.entityType.endsWith('.save_chart')) continue;
      if (owner != null && record.payload['_asoud_owner'] != owner) continue;
      if (server != null && record.payload['_asoud_server'] != server) continue;
      final payload = record.payload['payload'];
      if (payload is! Map) continue;
      if ('${payload['company']}' != company) continue;
      return true;
    }
    return false;
  }

  Future<OrganizationSnapshot> resetChart(String company, int revision) async {
    final (key, epoch) = await _scope(company, write: true);
    final user = await client.getCurrentUser();
    _check(epoch);
    final server = client is FrappeClient ? (client as FrappeClient).serverIdentity : null;
    if (await _hasPendingStagedChart(company, owner: user.userId, server: server)) {
      throw const ApiException(
          kind: ApiFailureKind.validation,
          message: 'تغییرات ساختار آفلاینِ ارسال‌نشده وجود دارد؛ ابتدا آن‌ها را همگام‌سازی یا حذف کنید.');
    }
    final data = await _call('reset_chart', {'company': company, 'revision': revision});
    _check(epoch);
    if (data['reset'] != true || (data['rows'] as List?)?.isNotEmpty != false) {
      throw const ApiException.protocol();
    }
    final result = decode(data, false);
    await local.save(id: key, entityType: 'organization_chart', payload: data,
        status: LocalSyncStatus.synced);
    await local.delete('$key:draft');
    await _supersedeStaged(company, null, owner: user.userId,
        server: client is FrappeClient ? (client as FrappeClient).serverIdentity : null);
    _check(epoch);
    return result;
  }

  Future<List<OrganizationEmployee>> employees(String company) async {
    final (key, epoch) = await _scope(company);
    Map<String, dynamic> data;
    try {
      data = await _call('list_employees', {'company': company});
      _check(epoch);
      await local.save(
          id: '$key:people',
          entityType: 'organization_people',
          payload: data,
          status: LocalSyncStatus.synced);
    } catch (e) {
      _check(epoch);
      if (e is! TimeoutException && !isRetryableOfflineFailure(e)) rethrow;
      final cached = await local.get('$key:people');
      if (cached == null) rethrow;
      data = cached.payload;
    }
    _check(epoch);
    return (data['employees'] as List)
        .map((e) => OrganizationEmployee(
            e['id'] as String, e['display_name'] as String,
            personnelCode: e['personnel_code'] as String? ?? ''))
        .toList();
  }

  Future<OrganizationSnapshot> save(
      String company, List<OrgPosition> rows, int revision) async {
    validateOrganization(rows);
    final (key, epoch) = await _scope(company, write: true);
    final payload = {
      'company': company,
      'rows': rows.map((e) => e.toJson()).toList(),
      'revision': revision
    };
    if (rows.any((row) =>
        row.reportingChanges.isNotEmpty || row.assignmentChanges.isNotEmpty)) {
      final data = await _call('save_chart', {'payload': payload});
      _check(epoch);
      final snapshot = decode(data, false);
      await local.save(id: key, entityType: 'organization_chart',
          payload: data, status: LocalSyncStatus.synced);
      _check(epoch);
      return snapshot;
    }
    await local.save(
        id: '$key:draft',
        entityType: 'organization_draft',
        payload: payload,
        status: LocalSyncStatus.pendingSync);
    _check(epoch);
    try {
      final data = await _write('save_chart', {'payload': payload});
      _check(epoch);
      final snapshot = decode(data, false);
      await local.save(
          id: key,
          entityType: 'organization_chart',
          payload: data,
          status: LocalSyncStatus.synced);
      await local.delete('$key:draft');
      await _supersedeStaged(company, rows);
      _check(epoch);
      return snapshot;
    } catch (e) {
      _check(epoch);
      if (_offlineFailure(e)) {
        return OrganizationSnapshot(rows, revision, true);
      }
      await local.setStatus('$key:draft', LocalSyncStatus.syncFailed,
          error: e is ApiException ? e.message : 'ذخیره توسط سرور تأیید نشد.');
      rethrow;
    }
  }

  // Called only after the user reviews both versions. The rejected draft is
  // archived before switching; adopting a revision does not itself send a write.
  Future<OrganizationSnapshot> resolve(
      String company, OrganizationSnapshot draft,
      {required bool useServer}) async {
    final server = draft.server;
    if (server == null) throw StateError('ابتدا نسخه سرور را بازخوانی کنید.');
    final (key, epoch) = await _scope(company, write: true);
    final archived = {
      'rows': draft.rows.map((e) => e.toJson()).toList(),
      'revision': draft.revision,
      'company': company
    };
    await local.save(
        id: '$key:archive:${DateTime.now().microsecondsSinceEpoch}',
        entityType: 'organization_draft_archive',
        payload: archived,
        status: LocalSyncStatus.localOnly);
    _check(epoch);
    if (useServer) {
      await local.delete('$key:draft');
      return server;
    }
    await local.save(
        id: '$key:draft',
        entityType: 'organization_draft',
        payload: {...archived, 'revision': server.revision},
        status: LocalSyncStatus.pendingSync);
    _check(epoch);
    return OrganizationSnapshot(draft.rows, server.revision, true,
        server: server);
  }
}
