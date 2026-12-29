import 'dart:async';
import 'dart:convert';
import 'dart:math';
import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/offline/offline_failure.dart';
import '../../../core/config/app_config.dart';
import '../../../core/offline/local_database_store.dart';
import '../../../core/offline/local_record.dart';
import '../domain/personnel_file.dart' show isLocalPersonnelId;
import '../domain/personnel_record.dart';
import 'demo/hr_demo_data.dart';
import 'personnel_cache.dart';
import 'organization_repository.dart';

bool _same(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((key) => b.containsKey(key) && _same(a[key], b[key]));
  }
  if (a is List && b is List) {
    return a.length == b.length &&
        List.generate(a.length, (i) => i).every((i) => _same(a[i], b[i]));
  }
  return a == b;
}

const financialPersonnelFields = {
  'base_salary',
  'housing_allowance',
  'transport_allowance',
  'other_allowances',
  'deductions',
  'net_salary'
};

const personnelFields = [
  'display_name',
  'first_name',
  'last_name',
  'alias_name',
  'birth_certificate_number',
  'birth_certificate_issue_place',
  'national_id',
  'birth_date',
  'employee_gender',
  'father_name',
  'mobile',
  'phone',
  'email',
  'province',
  'city',
  'address_line',
  'postal_code',
  'date_of_joining',
  'job_title',
  'department',
  'employment_type',
  'marital_status',
  'blood_group',
  'company_email',
  'emergency_contact_name',
  'emergency_phone',
  'emergency_relation',
  'reports_to',
  'final_confirmation_date',
  'contract_end_date',
  'notice_number_of_days',
  'base_salary',
  'housing_allowance',
  'transport_allowance',
  'other_allowances',
  'deductions',
  'net_salary',
  'secondary_phone',
  'website',
  'region',
  'neighborhood',
  'plaque',
  'unit',
  'latitude',
  'longitude',
  'operational_roles'
];

class PersonnelRepository {
  PersonnelRepository(this.client,
      {LocalRecordStore? local, HrDemoData? demoData})
      : local = local ?? localStoreFor(client),
        demoData = demoData ?? HrDemoData.at(DateTime.now());

  Future<Map<String, String>> departments(String company) async {
    final organization = OrganizationRepository(client, local: local);
    try {
      final result = await organization.units(company);
      return {for (final row in (result['units'] as List? ?? []).whereType<Map>())
        if (row['disabled'] != true && row['disabled'] != 1)
          '${row['name']}': '${row['display_name'] ?? row['department_name'] ?? row['title'] ?? row['name']}'};
    } finally {
      await organization.dispose();
    }
  }
  final FrappeApiClient client;
  final LocalRecordStore local;
  final HrDemoData demoData;
  String? _company;
  String? _user;
  bool _canHr = false;
  String get _server => client is FrappeClient
      ? (client as FrappeClient).serverIdentity
      : 'injected-client';
  StreamSubscription<bool>? _session;
  int _epoch = 0;
  Future<void>? _sync;
  Future<Map<String, dynamic>>? _listInFlight;
  void _selectCompany(String company) {
    if (_company == company) return;
    _company = company;
    _epoch++;
    _listInFlight = null;
  }

  /// Opens a different authorized company without moving the active list.
  PersonnelRepository scopedFor(String company) =>
      PersonnelRepository(client, local: local, demoData: demoData)
        .._selectCompany(company);

  ({int session, int office})? get _transportScope {
    final transport = client;
    return transport is FrappeClient ? transport.queueContext : null;
  }

  bool get _canCache {
    final transport = client;
    return transport is! FrappeClient ||
        (_company != null && transport.officeCacheScope(company: _company) != null);
  }

  void dispose() {
    _session?.cancel();
    _session = null;
    _user = null;
    _epoch++;
    _listInFlight = null;
  }

  bool _offline(Object error) =>
      error is TimeoutException || isRetryableOfflineFailure(error);

  Future<void> _identify() async {
    _session ??= client.authenticationChanges.listen((_) {
      _user = null;
      _epoch++;
      _listInFlight = null;
    });
    final epoch = _epoch;
    try {
      final user =
          await client.getCurrentUser().timeout(const Duration(seconds: 12));
      if (epoch != _epoch || !client.isAuthenticated) {
        throw StateError('نشست کاربر تغییر کرده است');
      }
      _user = user.userId;
      _canHr = user.roles
          .any((role) => role == 'HR Manager' || role == 'System Manager');
    } catch (error) {
      if (client is FrappeClient || !_offline(error) || _user == null) rethrow;
    }
  }

  String _key(String action, Map<String, dynamic> data) =>
      'personnel-cache:${Uri.encodeComponent(jsonEncode([
            _user,
            _server,
            _company,
            action,
            data
          ]))}';

  Future<Map<String, dynamic>> _remote(
      String action, Map<String, dynamic> data) async {
    final scope = _transportScope;
    final response = await client
        .callMethod('asoud_erp.api.v1.personnel.$action', data: data)
        .timeout(const Duration(seconds: 12));
    if (scope != _transportScope) throw FrappeClient.queueContextChanged;
    final message = response['message'];
    Map<String, dynamic> parse(Object? value) {
      if (value is! Map) throw const ApiException.protocol();
      return Map<String, dynamic>.from(value);
    }
    final result = message is Map && !message.containsKey('ok')
        ? parse(message['data'])
        : AsoudApiResponse<Map<String, dynamic>>.fromFrappe(response, parse).data;
    if (action == 'get_personnel' || action == 'update_personnel') {
      final profile = result['profile'];
      final company = result['company_id'] ??
          (profile is Map ? profile['company_id'] ?? profile['company'] : null);
      if (_company != null && company != null && company != _company) {
        throw FrappeClient.queueContextChanged;
      }
    }
    return result;
  }

  Future<void> syncPending() =>
      _sync ??= _replay().whenComplete(() => _sync = null);

  Future<void> synchronize(String company) async {
    _selectCompany(company);
    await syncPending();
  }

  String _requestId() =>
      'hr-${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';

  Future<List<Map<String, dynamic>>> localImportCandidates() async {
    if (localDemo) return [];
    await _identify();
    final transport = client;
    final scope = transport is FrappeClient ? transport.officeCacheScope(company: _company) : null;
    return (await local.list(entityType: 'party_profile'))
        .where((r) =>
            '${r.payload['id']}'.startsWith('LOCAL-') &&
            r.payload['company'] == _company &&
            (transport is! FrappeClient ||
                (r.payload['cache_scope'] == null && r.status == LocalSyncStatus.localOnly) ||
                (scope != null && r.payload['cache_scope'] == scope)) &&
            (r.payload['roles'] as List? ?? []).contains('employee'))
        .map((r) => _profile(r.payload))
        .toList();
  }

  Future<Map<String, int>> previewLocalImport(String localId) async {
    final candidates = await localImportCandidates();
    if (!candidates.any((person) => person['id'] == localId)) {
      throw StateError('پروندهٔ مبدأ در دفتر جاری در دسترس نیست.');
    }
    final counts = <String, int>{};
    for (final record in await local.list(entityType: 'personnel_demo_record')) {
      if (record.payload['party'] != localId) continue;
      final content = Map<String, dynamic>.from(record.payload['content'] as Map);
      validatePersonnelRecord(content);
      counts.update('${content['kind']}', (count) => count + 1,
          ifAbsent: () => 1);
    }
    return counts;
  }

  /// Explicitly binds one local person to a server profile. Never matches names.
  /// Only records are imported; personal/financial master data is not overwritten.
  Future<void> importLocalRecords(String localId, String remoteId) async {
    if (localDemo) {
      throw StateError('برای انتقال سوابق، ورود به سرور لازم است.');
    }
    await _identify();
    final epoch = _epoch;
    final owner = _user;
    final source = await _demoPerson(localId);
    final target = await _remote('get_personnel', {'name': remoteId});
    if (epoch != _epoch || !client.isAuthenticated) {
      throw StateError('نشست تغییر کرده است');
    }
    if (target['can_edit'] != true ||
        (target['profile'] as Map)['company'] != _company) {
      throw StateError('دسترسی به پرونده مقصد مجاز نیست');
    }
    final key = 'personnel-import:${Uri.encodeComponent(jsonEncode([
          _server,
          _company,
          source.id
        ]))}';
    final existing = await local.get(key);
    if (existing != null &&
        (existing.payload['remote'] != remoteId ||
            existing.payload['owner'] != _user)) {
      throw StateError(
          'این پرسنل محلی قبلاً به پرونده یا حساب دیگری متصل شده است.');
    }
    final requests =
        Map<String, dynamic>.from(existing?.payload['requests'] as Map? ?? {});
    final records = (await local.list(entityType: 'personnel_demo_record'))
        .where((r) => r.payload['party'] == localId)
        .toList();
    for (final record in records) {
      validatePersonnelRecord(
          Map<String, dynamic>.from(record.payload['content'] as Map));
      requests.putIfAbsent(record.id, _requestId);
    }
    await local.save(id: key, entityType: 'personnel_import', payload: {
      'owner': owner,
      'server': _server,
      'company': _company,
      'remote': remoteId,
      'source': localId,
      'requests': requests,
    });
    for (final record in records) {
      if (epoch != _epoch || !client.isAuthenticated) {
        throw StateError('نشست تغییر کرده است');
      }
      final id = 'personnel-import-record:${requests[record.id]}';
      if (await local.get(id) != null) continue;
      await local.save(
          id: id,
          entityType: 'personnel_outbox',
          status: LocalSyncStatus.pendingSync,
          payload: {
            'owner': owner,
            'server': _server,
            'company': _company,
            'action': 'add_record',
            'data': {
              'name': remoteId,
              'payload': record.payload['content'],
              'request_id': requests[record.id]
            }
          });
    }
    await syncPending();
  }

  Future<void> retryFailed(String personId) async {
    await _identify();
    final target = await _remote('get_personnel', {'name': personId});
    if (target['can_edit'] != true ||
        (target['profile'] as Map)['company'] != _company) {
      throw StateError('دسترسی به پرونده مجاز نیست');
    }
    for (final item in await _pending()) {
      if (item.status == LocalSyncStatus.syncFailed &&
          (item.payload['data'] as Map)['name'] == personId) {
        await local.setStatus(item.id, LocalSyncStatus.pendingSync);
      }
    }
    await syncPending();
  }

  Future<void> _replay() async {
    if (localDemo) return;
    await _identify();
    if (!_canCache) return;
    final owner = _user;
    final epoch = _epoch;
    final scope = _transportScope;
    final pending = (await local.list(
            entityType: 'personnel_outbox',
            statuses: {
          LocalSyncStatus.pendingSync,
          LocalSyncStatus.syncFailed
        }))
        .where((r) =>
            r.payload['owner'] == owner &&
            r.payload['server'] == _server &&
            r.payload['company'] == _company)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    for (final item in pending) {
      if (_epoch != epoch || !client.isAuthenticated || scope != _transportScope) return;
      if (item.status == LocalSyncStatus.syncFailed) return;
      try {
        final response = await _remote(item.payload['action'] as String,
            Map<String, dynamic>.from(item.payload['data'] as Map));
        if (_epoch != epoch || scope != _transportScope) return;
        if (item.payload['action'] == 'update_personnel') {
          await _sharedProfile(response, LocalSyncStatus.synced);
        }
        if (item.payload['action'] == 'update_record') {
          await local.save(
              id: _key('get_record',
                  {'name': (item.payload['data'] as Map)['record_name']}),
              entityType: 'personnel_cache',
              payload: personnelCacheMap(response),
              status: LocalSyncStatus.synced);
        }
        await local.setStatus(item.id, LocalSyncStatus.synced);
      } catch (error) {
        if (_epoch != epoch || scope != _transportScope) return;
        if (_offline(error)) return;
        await local.setStatus(item.id, LocalSyncStatus.syncFailed,
            error: offlineFailureMessage(error));
        // Do not replay subsequent edits across a rejected revision/permission boundary.
        return;
      }
    }
  }

  bool get localDemo => AppConfig.offlineDemoMode && !client.isAuthenticated;

  Future<void> _sharedProfile(
      Map<String, dynamic> detail, LocalSyncStatus status) async {
    final profile = detail['profile'];
    if (profile is! Map || profile['id'] == null) return;
    if (profile.containsKey('profile_id') && profile['profile_id'] != profile['id']) return;
    final transport = client;
    final scope = transport is FrappeClient ? transport.officeCacheScope(company: _company) : '';
    if (scope == null) return;
    final person =
        await local.get('party:${scope.isEmpty ? '' : '$scope:'}${Uri.encodeComponent('${profile['id']}')}');
    if (person == null || person.payload['company'] != _company) return;
    await local.save(
        id: person.id,
        entityType: person.entityType,
        status: status,
        payload: {
          for (final entry in person.payload.entries)
            if (!financialPersonnelFields.contains(entry.key))
              entry.key: entry.value,
          for (final field in personnelFields
              .where((field) => !financialPersonnelFields.contains(field)))
            if (profile.containsKey(field) && (scope.isEmpty ||
                !const {'national_id', 'birth_certificate_number'}.contains(field)))
              (field == 'address_line' ? 'address' : field): profile[field],
        });
  }

  Future<List<LocalRecord>> _pending() async =>
      (await local.list(entityType: 'personnel_outbox', statuses: {
        LocalSyncStatus.pendingSync,
        LocalSyncStatus.syncFailed,
      }))
          .where((r) =>
              r.payload['owner'] == _user &&
              r.payload['server'] == _server &&
              r.payload['company'] == _company)
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  Future<Map<String, dynamic>> _overlay(String action,
      Map<String, dynamic> data, Map<String, dynamic> result) async {
    final pending = await _pending();
    final merged = Map<String, dynamic>.from(result);
    if (pending.isNotEmpty) merged['pending_sync'] = true;
    if (pending.any((r) => r.status == LocalSyncStatus.syncFailed)) {
      merged['sync_failed'] = true;
    }
    for (final item in pending) {
      final input = item.payload['data'] as Map;
      if (action == 'get_personnel' && data['name'] == input['name']) {
        if (item.payload['action'] == 'update_personnel') {
          merged['profile'] = {
            ...(merged['profile'] as Map),
            ...(input['values'] as Map)
          };
        } else {
          final content = input['payload'] as Map;
          final recordId = item.payload['action'] == 'update_record'
              ? input['record_name']
              : item.id;
          merged['records'] = [
            ...(merged['records'] as List).where((r) => r['name'] != recordId),
            {
              'name': recordId,
              'kind': content['kind'],
              'title': content['title'],
              'record_date': content['date'],
              'pending_sync': true
            },
          ];
          if (content['kind'] == 'photo') {
            merged['profile'] = {
              ...(merged['profile'] as Map),
              'photo_record': recordId
            };
          }
        }
      }
      if (action == 'get_record' &&
          item.payload['action'] == 'update_record' &&
          data['name'] == input['record_name']) {
        merged.addAll(Map<String, dynamic>.from(input['payload'] as Map));
        merged['_can_edit'] = false;
        merged['pending_sync'] = true;
      }
      if (action == 'list_personnel' &&
          item.payload['action'] == 'update_personnel') {
        merged['rows'] = (merged['rows'] as List)
            .map((row) => row['id'] == input['name']
                ? {...(row as Map), ...(input['values'] as Map)}
                : row)
            .toList();
      }
    }
    if (!_canHr && merged['profile'] is Map) {
      merged['profile'] = Map<String, dynamic>.from(merged['profile'] as Map)
        ..removeWhere((key, _) => financialPersonnelFields.contains(key));
    }
    return merged;
  }

  Future<Map<String, dynamic>> call(
      String action, Map<String, dynamic> data) async {
    if (localDemo) return _demo(action, data);
    await _identify();
    final epoch = _epoch;
    final scope = _transportScope;
    bool current() => epoch == _epoch && client.isAuthenticated && scope == _transportScope;
    final cacheKey = _key(action, data);
    final read = action.startsWith('get_') || action == 'list_personnel';
    if (action == 'get_record' &&
        ('${data['name']}'.startsWith('personnel-outbox:') ||
            '${data['name']}'.startsWith('personnel-import-record:'))) {
      final item = await local.get('${data['name']}');
      if (item == null ||
          item.payload['owner'] != _user ||
          item.payload['server'] != _server ||
          item.payload['company'] != _company) {
        throw StateError('دسترسی به سابقه مجاز نیست');
      }
      final input = item.payload['data'] as Map;
      // Revalidate access online, or require this session's already-authorized cache offline.
      await call('get_personnel', {'name': input['name']});
      return Map<String, dynamic>.from(input['payload'] as Map);
    }
    if (action == 'update_personnel' &&
        (await _pending()).any((r) =>
            r.payload['action'] == action &&
            (r.payload['data'] as Map)['name'] == data['name'])) {
      throw StateError(
          'ویرایش قبلی هنوز همگام نشده است؛ ابتدا وضعیت آن را بررسی کنید.');
    }
    if (action == 'update_record' &&
        (await _pending()).any((r) =>
            r.payload['action'] == action &&
            (r.payload['data'] as Map)['record_name'] == data['record_name'])) {
      throw StateError('ویرایش قبلی سابقه هنوز همگام نشده است.');
    }
    Map<String, dynamic> result;
    try {
      result = action == 'list_personnel'
          ? await _readListPages(data, epoch)
          : await _remote(action, data);
    } catch (error) {
      if (read && error is ApiException && (error.kind == ApiFailureKind.forbidden || error.isUnauthorized)) {
        if (current()) await local.delete(cacheKey);
      }
      final payload = data['payload'];
      if (payload is Map && payload['file'] is String && (payload['file'] as String).isNotEmpty) {
        rethrow;
      }
      if (!_offline(error) || !current()) {
        rethrow;
      }
      if (!_canCache) rethrow;
      if (read) {
        final cached = await local.get(cacheKey);
        if (cached == null || !current()) rethrow;
        return _overlay(action, data, {...personnelCacheMap(cached.payload), 'offline': true});
      }
      final detail =
          await local.get(_key('get_personnel', {'name': data['name']}));
      if (detail == null || detail.payload['can_edit'] != true || !current()) rethrow;
      if (action == 'update_record') {
        final cachedRecord =
            await local.get(_key('get_record', {'name': data['record_name']}));
        if (cachedRecord == null ||
            cachedRecord.payload['_can_edit'] != true ||
            cachedRecord.payload['_revision'] != data['revision'] ||
            cachedRecord.payload['kind'] != (data['payload'] as Map)['kind']) {
          rethrow;
        }
        if (!(detail.payload['records'] as List)
            .any((r) => r['name'] == data['record_name'])) {
          rethrow;
        }
      }
      final pending = await local.list(
          entityType: 'personnel_outbox',
          statuses: {LocalSyncStatus.pendingSync, LocalSyncStatus.syncFailed});
      if (action == 'update_personnel' &&
          pending.any((r) =>
              r.payload['owner'] == _user &&
              r.payload['server'] == _server &&
              r.payload['company'] == _company &&
              (r.payload['data'] as Map)['name'] == data['name'] &&
              r.payload['action'] == action)) {
        throw StateError(
            'ویرایش قبلی هنوز همگام نشده است؛ ابتدا وضعیت آن را بررسی کنید.');
      }
      final id = 'personnel-outbox:${Uri.encodeComponent(jsonEncode([
            _user,
            _server,
            _company,
            data['request_id']
          ]))}';
      final existing = await local.get(id);
      if (existing != null && !_same(existing.payload['data'], data)) {
        throw StateError('شناسه درخواست تکراری با اطلاعات متفاوت');
      }
      await local.save(
          id: id,
          entityType: 'personnel_outbox',
          payload: {
            'owner': _user,
            'server': _server,
            'company': _company,
            'action': action,
            'data': data,
          },
          status: LocalSyncStatus.pendingSync);
      final content = Map<String, dynamic>.from(detail.payload);
      if (action == 'update_personnel') {
        content['profile'] = {
          ...(content['profile'] as Map),
          ...(data['values'] as Map)
        };
      } else {
        final payload = Map<String, dynamic>.from(data['payload'] as Map);
        final recordId =
            action == 'update_record' ? '${data['record_name']}' : id;
        await local.save(
            id: _key('get_record', {'name': recordId}),
            entityType: 'personnel_cache',
            payload: {...personnelCacheMap(payload), '_can_edit': false, 'pending_sync': true},
            status: LocalSyncStatus.pendingSync);
        content['records'] = [
          ...(content['records'] as List).where((r) => r['name'] != recordId),
          {
            'name': recordId,
            'kind': payload['kind'],
            'title': payload['title'],
            'record_date': payload['date'],
            'pending_sync': true
          },
        ];
      }
      content['offline'] = true;
      content['pending_sync'] = true;
      await local.save(
          id: detail.id,
          entityType: 'personnel_cache',
          payload: personnelCacheMap(content),
          status: LocalSyncStatus.pendingSync);
      if (action == 'update_personnel') {
        await _sharedProfile(content, LocalSyncStatus.pendingSync);
      }
      return action == 'update_personnel'
          ? content
          : {'id': id, 'pending_sync': true};
    }
    if (!current()) {
      throw StateError('نشست کاربر تغییر کرده است');
    }
    if (read && _canCache) {
      await local.save(
          id: cacheKey,
          entityType: 'personnel_cache',
          payload: personnelCacheMap(result),
          status: LocalSyncStatus.synced);
    }
    if (action == 'update_record' && _canCache) {
      await local.save(
          id: _key('get_record', {'name': data['record_name']}),
          entityType: 'personnel_cache',
          payload: personnelCacheMap(result),
          status: LocalSyncStatus.synced);
    }
    if (action == 'update_personnel') {
      await _sharedProfile(result, LocalSyncStatus.synced);
    }
    return read ? _overlay(action, data, result) : result;
  }

  Future<Map<String, dynamic>> _readListPages(
      Map<String, dynamic> data, int epoch) async {
    final rows = <String, Map<String, dynamic>>{};
    final cursors = <String>{};
    var cursor = '';
    var canEdit = true;
    while (true) {
      final page = await _remote('list_personnel', {
        ...data,
        'limit_page_length': 100,
        if (cursor.isNotEmpty) 'after': cursor,
      });
      if (epoch != _epoch || !client.isAuthenticated) {
        throw StateError('دفتر یا نشست کاربر تغییر کرده است.');
      }
      final items = page['rows'];
      if (items is! List) throw const ApiException.protocol();
      for (final item in items) {
        if (item is! Map) throw const ApiException.protocol();
        final row = Map<String, dynamic>.from(item);
        final id = PersonnelReference.fromJson(row).routeId;
        if (id == null) throw const ApiException.protocol();
        rows[id] = {...row, 'id': id};
      }
      canEdit = canEdit && page['can_edit'] == true;
      final next = page['next_cursor'];
      // Older servers omit the cursor and already return the full list.
      if (next == null) {
        return {...page, 'can_edit': canEdit, 'rows': rows.values.toList()};
      }
      if (next is! String || next.isEmpty || !cursors.add(next)) {
        throw const ApiException.protocol();
      }
      cursor = next;
    }
  }

  Future<Map<String, dynamic>> list(String company) {
    _selectCompany(company);
    final running = _listInFlight;
    if (running != null) return running;
    late final Future<Map<String, dynamic>> request;
    request = _loadList(company, _epoch).whenComplete(() {
      if (identical(_listInFlight, request)) _listInFlight = null;
    });
    return _listInFlight = request;
  }

  Future<Map<String, dynamic>> _loadList(String company, int epoch) async {
    if (!localDemo) await syncPending();
    if (_epoch != epoch) throw StateError('دفتر یا نشست کاربر تغییر کرده است.');
    return call('list_personnel', {'company': company});
  }

  Future<Map<String, dynamic>> detail(String id) =>
      call('get_personnel', {'name': id});
  Future<Map<String, dynamic>> profileOptions(String id) =>
      call('get_profile_options', {'name': id});
  Future<Map<String, dynamic>> recordOptions(String id) =>
      call('get_record_options', {'name': id});
  Future<Map<String, dynamic>> record(String id) =>
      call('get_record', {'name': id});
  Future<Map<String, dynamic>> update(
          String id, Map<String, dynamic> values, String revision) =>
      call('update_personnel', {
        'name': id,
        'values': values,
        'revision': revision,
        'request_id': 'profile-${DateTime.now().microsecondsSinceEpoch}'
      });
  /// Gender, birth date and joining date go together: the server then creates and
  /// links the Employee. That is never queued for later.
  Future<void> completeEmployment(
      String id, Map<String, dynamic> values, String revision) async {
    if (!client.isAuthenticated || isLocalPersonnelId(id)) {
      throw StateError('برای تکمیل اطلاعات استخدام به حساب سازمانی متصل شوید.');
    }
    await _identify();
    await _remote('update_personnel', {
      'name': id,
      'values': values,
      'revision': revision,
      'request_id': _requestId(),
    });
  }

  Future<void> add(
      String id, Map<String, dynamic> payload, String requestId) async {
    validatePersonnelRecord(payload);
    if (requestId.length < 8 || requestId.length > 100) {
      throw const FormatException('شناسه درخواست نامعتبر است');
    }
    await call('add_record',
        {'name': id, 'payload': payload, 'request_id': requestId});
  }

  /// Keep the previous portrait until the same personnel-record API confirms
  /// the write. A photo replacement is not an offline queued mutation.
  Future<void> savePortrait(String id, String file, String requestId) async {
    if (!client.isAuthenticated || isLocalPersonnelId(id)) {
      throw StateError('برای ذخیره عکس به حساب سازمانی متصل شوید.');
    }
    final payload = <String, dynamic>{
      'kind': 'photo',
      'title': 'تصویر پرسنل',
      'date': DateTime.now().toIso8601String().substring(0, 10),
      'file': file,
      'filename': 'personnel-portrait.png',
    };
    validatePersonnelRecord(payload);
    await _identify();
    await _remote('add_record',
        {'name': id, 'payload': payload, 'request_id': requestId});
  }

  Future<void> removePortrait(String id, String expectedPhoto) async {
    if (!client.isAuthenticated || isLocalPersonnelId(id)) {
      throw StateError('برای حذف عکس از پرونده به حساب سازمانی متصل شوید.');
    }
    await _identify();
    final result = await _remote('remove_personnel_portrait', {
      'name': id,
      'expected_photo': expectedPhoto,
      'request_id': _requestId(),
    });
    if (result['removed'] != true || result['profile_id'] != id) {
      throw const ApiException.protocol();
    }
  }

  Future<void> updateRecord(String personId, String recordId,
      Map<String, dynamic> payload, String revision, String requestId) async {
    validatePersonnelRecord(payload);
    if (revision.isEmpty || requestId.length < 8 || requestId.length > 100) {
      throw const FormatException('اطلاعات نسخه سابقه نامعتبر است.');
    }
    await call('update_record', {
      'name': personId,
      'record_name': recordId,
      'payload': payload,
      'revision': revision,
      'request_id': requestId
    });
  }

  Future<LocalRecord> _demoPerson(String id) async {
    final record = await local.get('party:${Uri.encodeComponent(id)}');
    if (!id.startsWith('LOCAL-') ||
        record == null ||
        record.payload['company'] != _company ||
        !(record.payload['roles'] as List? ?? []).contains('employee')) {
      throw StateError('فقط پرسنل محلی همین دفتر در حالت تست قابل دسترسی است.');
    }
    return record;
  }

  Map<String, dynamic> _profile(Map<String, dynamic> p) => {
        'id': p['id'],
        'company': p['company'],
        'disabled': p['disabled'] == true,
        for (final field in personnelFields)
          field: p[field == 'address_line' ? 'address' : field] ?? '',
      };
  Future<Map<String, dynamic>> _demo(
      String action, Map<String, dynamic> data) async {
    final id = '${data['name'] ?? ''}';
    if (demoData.isSeeded(id)) return _demoProfile(action, id);
    if (action == 'list_personnel') {
      final rows = (await local.list(entityType: 'party_profile')).where((r) =>
          '${r.payload['id']}'.startsWith('LOCAL-') &&
          r.payload['company'] == _company &&
          (r.payload['roles'] as List? ?? []).contains('employee'));
      return {
        'rows': [
          for (final row in demoData.rows())
            if (row['company'] == _company) row,
          ...await Future.wait(
              rows.map((r) async => await _withPhoto(_profile(r.payload)))),
        ],
        'can_edit': true
      };
    }
    if (action == 'get_record' && demoData.isDemoRecord('${data['name']}')) {
      final record = demoData.record('${data['name']}');
      if (record == null) throw StateError('سابقه یافت نشد');
      return {...record, '_can_edit': false};
    }
    if (action == 'get_record') {
      final record = await local.get('${data['name']}');
      if (record == null || record.entityType != 'personnel_demo_record') {
        throw StateError('سابقه یافت نشد');
      }
      await _demoPerson('${record.payload['party']}');
      final content =
          Map<String, dynamic>.from(record.payload['content'] as Map);
      final editable = !content.containsKey('_update') &&
          !content.containsKey('_record_update');
      content.remove('_update');
      content.remove('_record_update');
      return {
        ...content,
        '_id': record.id,
        '_revision': record.updatedAt.toIso8601String(),
        '_can_edit': editable
      };
    }
    final person = await _demoPerson('${data['name']}');
    if (action == 'get_personnel') {
      final records = (await local.list(entityType: 'personnel_demo_record'))
          .where((r) => r.payload['party'] == data['name']);
      return {
        'profile': await _withPhoto(_profile(person.payload)),
        'can_edit': true,
        'revision': person.updatedAt.toIso8601String(),
        'records': records
            .map((r) => {
                  'name': r.id,
                  'kind': (r.payload['content'] as Map)['kind'],
                  'title': (r.payload['content'] as Map)['title'],
                  'record_date': (r.payload['content'] as Map)['date']
                })
            .toList()
      };
    }
    if (action == 'update_personnel') {
      if (person.updatedAt.toIso8601String() != data['revision']) {
        throw StateError('پرونده تغییر کرده است');
      }
      final values = Map<String, dynamic>.from(data['values'] as Map);
      if (values.keys.any((key) => !personnelFields.contains(key))) {
        throw StateError('فیلد غیرمجاز');
      }
      await local.save(
          id: person.id,
          entityType: person.entityType,
          payload: {
            for (final entry in person.payload.entries)
              if (!financialPersonnelFields.contains(entry.key))
                entry.key: entry.value,
            for (final e in values.entries)
              (e.key == 'address_line' ? 'address' : e.key): e.value,
          },
          status: LocalSyncStatus.localOnly);
      await local.save(
          id: 'personnel-demo:audit-${DateTime.now().microsecondsSinceEpoch}',
          entityType: 'personnel_demo_record',
          payload: {
            'party': data['name'],
            'content': {
              'kind': 'history',
              'title': 'ویرایش اطلاعات پرسنلی',
              'date': DateTime.now().toIso8601String().substring(0, 10),
              'notes': values.keys.join('، '),
              '_update': true
            }
          },
          status: LocalSyncStatus.localOnly);
      return _demo('get_personnel', {'name': data['name']});
    }
    if (action == 'update_record') {
      final record = await local.get('${data['record_name']}');
      if (record == null ||
          record.entityType != 'personnel_demo_record' ||
          record.payload['party'] != data['name']) {
        throw StateError('سابقه متعلق به این پرسنل نیست.');
      }
      final previous = record.payload['content'] as Map;
      final next = Map<String, dynamic>.from(data['payload'] as Map);
      if (previous.containsKey('_update') ||
          previous.containsKey('_record_update') ||
          previous['kind'] != next['kind']) {
        throw StateError('ویرایش این سابقه مجاز نیست.');
      }
      final receiptId = 'personnel-demo-edit:${data['request_id']}';
      final receipt = await local.get(receiptId);
      if (receipt != null) {
        if (!_same(receipt.payload['request'], data)) {
          throw StateError('شناسه درخواست تکراری با اطلاعات متفاوت');
        }
        return _demo('get_record', {'name': record.id});
      }
      if (record.updatedAt.toIso8601String() != data['revision']) {
        throw StateError('سابقه تغییر کرده است؛ دوباره باز کنید.');
      }
      await local.save(
          id: record.id,
          entityType: record.entityType,
          payload: {...record.payload, 'content': next},
          status: LocalSyncStatus.localOnly);
      await local.save(
          id: receiptId,
          entityType: 'personnel_demo_record',
          payload: {
            'party': data['name'],
            'request': data,
            'content': {
              'kind': 'history',
              'title': 'ویرایش سابقه پرسنلی',
              'date': DateTime.now().toIso8601String().substring(0, 10),
              'notes': next['title'],
              '_record_update': true,
            }
          },
          status: LocalSyncStatus.localOnly);
      return _demo('get_record', {'name': record.id});
    }
    if (action == 'add_record') {
      final key = 'personnel-demo:${data['request_id']}';
      final existing = await local.get(key);
      if (existing != null) {
        if (existing.payload['party'] != data['name'] ||
            !_same(existing.payload['content'], data['payload'])) {
          throw StateError('شناسه درخواست تکراری با اطلاعات متفاوت');
        }
        return {'id': key};
      }
      await local.save(
          id: key,
          entityType: 'personnel_demo_record',
          payload: {'party': data['name'], 'content': data['payload']},
          status: LocalSyncStatus.localOnly);
      return {'id': key};
    }
    throw StateError('عملیات ناشناخته');
  }

  /// Sample profiles are read-only mirrors of the server payload: they can be
  /// browsed and their files opened, but never edited or added to.
  Map<String, dynamic> _demoProfile(String action, String id) {
    if (action == 'get_personnel') return demoData.detail(id);
    if (action == 'get_record') {
      final record = demoData.record(id);
      if (record == null) throw StateError('سابقه یافت نشد');
      return {...record, '_can_edit': false};
    }
    throw StateError('پرونده‌های نمونه فقط برای مشاهده هستند.');
  }

  Future<Map<String, dynamic>> _withPhoto(Map<String, dynamic> profile) async {
    final records = (await local.list(entityType: 'personnel_demo_record'))
        .where((r) =>
            r.payload['party'] == profile['id'] &&
            (r.payload['content'] as Map)['kind'] == 'photo')
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return {
      ...profile,
      'photo_record': records.isEmpty ? null : records.first.id
    };
  }
}
