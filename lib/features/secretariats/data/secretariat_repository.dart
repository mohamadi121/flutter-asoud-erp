import 'dart:convert';

import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/offline/local_database_store.dart';
import '../../../core/offline/local_record.dart';
import '../../../core/offline/offline_failure.dart';
import 'secretariat_registers.dart';
import 'secretariat_workflows.dart';

abstract interface class SecretariatRepository {
  Future<SecretariatPageData> list(
      {required String company,
      required SecretariatStatus status,
      required String search,
      int start = 0});
}

enum SecretariatStatus {
  all('کل دبیرخانه‌ها'),
  active('فعال'),
  inactive('غیرفعال');

  const SecretariatStatus(this.label);
  final String label;
}

Future<List<SecretariatEntry>?> loadActiveSecretariats(
    SecretariatRepository repository, String company,
    {required bool Function() isCurrent, bool includeInactive = false,
    void Function(SecretariatPageData)? onScope}) async {
  final entries = <String, SecretariatEntry>{};
  var start = 0;
  while (isCurrent()) {
    final page = await repository.list(company: company,
        status: includeInactive ? SecretariatStatus.all : SecretariatStatus.active,
        search: '', start: start);
    if (!isCurrent()) return null;
    if (page.offline || page.cached) {
      throw const ApiException(kind: ApiFailureKind.network,
          message: 'دسترسی فعلی به دبیرخانه‌ها تأیید نشد. دوباره تلاش کنید.');
    }
    for (final item in page.items) {
      if (includeInactive || item.active) entries[item.id] = item;
    }
    final next = page.nextStart;
    if (next == null) {
      onScope?.call(page);
      return entries.values.toList(growable: false);
    }
    if (next <= start) throw const ApiException.protocol();
    start = next;
  }
  return null;
}

class SecretariatEntry {
  SecretariatEntry.fromMap(Map row)
      : id = row['id'] as String,
        title = row['title'] as String,
        code = row['code'] as String,
        active = row['active'] as bool,
        entireCompany = row['coverage'] == 'Company',
        units = (row['units'] as List).cast<String>(),
        primaryContact = row['primary_contact'] as String?,
        memberCount = row['member_count'] as int?;

  final String id, title, code;
  final bool active, entireCompany;
  final List<String> units;
  final String? primaryContact;
  final int? memberCount;
}

class SecretariatDetails {
  SecretariatDetails.fromMap(Map row)
      : entry = SecretariatEntry.fromMap(row),
        officeName = row['company_name'] as String,
        branches = (row['branches'] as List).cast<String>(),
        numberingAbbreviation = row['numbering_abbreviation'] as String?,
        activeUnitCount = row['active_unit_count'] as int?,
        activeRegisterCount = row['active_register_count'] as int?,
        linkedWorkflowCount = row['linked_workflow_count'] as int?,
        modified = row['modified'] as String?,
        modifier = row['modified_by_label'] as String?,
        canEdit = row['can_edit'] == true,
        canManageSettings = row['can_manage_settings'] != false,
        letterCapabilities = Map<String, dynamic>.from(row['letter_capabilities'] as Map? ?? {}),
        letterScopeIssue = row['letter_scope_issue'] as String?,
        canManageMembers = (row['can_manage_members'] ?? row['can_edit']) == true,
        canReadWorkflow = row['can_read_workflow'] != false;

  final bool canManageSettings, canManageMembers, canReadWorkflow;
  final Map<String, dynamic> letterCapabilities;
  final String? letterScopeIssue;
  final SecretariatEntry entry;
  final String officeName;
  final List<String> branches;
  final String? numberingAbbreviation, modified, modifier;
  final int? activeUnitCount, activeRegisterCount, linkedWorkflowCount;
  final bool canEdit;
}

abstract interface class SecretariatDetailsRepository {
  Future<SecretariatDetails> details(String company, String id);
}

class SecretariatEditData {
  SecretariatEditData.fromMap(Map row)
      : details = SecretariatDetails.fromMap(row),
        modified = row['modified'] as String,
        contact = row['contact'] == null
            ? null
            : SecretariatChoice.fromMap(row['contact'] as Map),
        contactEligible =
            row['contact'] == null || row['contact']['eligible'] == true;

  final SecretariatDetails details;
  final String modified;
  final SecretariatChoice? contact;
  final bool contactEligible;
}

abstract interface class SecretariatEditRepository {
  Future<SecretariatEditData> editData(String company, String id);
  Future<SecretariatPeople> editPeople(String company, String id, String search,
      {int start = 0});
  Future<SecretariatEditData> updateDetails(String company, String id,
      {required String modified,
      required String title,
      required String? contact,
      required bool active});
}

class SecretariatPageData {
  SecretariatPageData.fromMap(Map data, {this.offline = false, this.cached = false})
      : counts = {
          for (final status in SecretariatStatus.values)
            status: data['counts'][status.name] as int
        },
        items = [
          for (final row in data['items'] as List)
            SecretariatEntry.fromMap(row as Map)
        ],
        canCreate = data['can_create'] == true && data['can_manage_settings'] != false,
        canManageSettings = data['can_manage_settings'] != false,
        canReadLetters = data['can_read_letters'] != false,
        canReadInternal = data['can_read_internal'] != false,
        canCreateLetterDrafts = data['can_create_letter_drafts'] == true,
        total = data['total'] as int,
        nextStart = data['next_start'] as int?;

  final Map<SecretariatStatus, int> counts;
  final List<SecretariatEntry> items;
  final bool canCreate, canManageSettings, canReadLetters, canReadInternal, canCreateLetterDrafts;
  final int total;
  final int? nextStart;
  final bool offline, cached;
}

abstract interface class SecretariatOutboxRepository {
  Future<List<LocalRecord>> pendingCreates(String company);
}

class SecretariatChoice {
  SecretariatChoice.fromMap(Map row)
      : id = row['id'] as String,
        title = row['title'] as String,
        code = row['code'] as String?,
        unit = row['unit'] as String?;
  final String id, title;
  final String? code, unit;
}

typedef SecretariatPeople = ({List<SecretariatChoice> items, int? next});

abstract interface class SecretariatCreateRepository {
  Future<List<SecretariatChoice>> createOptions(String company);
  Future<SecretariatPeople> people(String company, String search,
      {int start = 0});
  Future<String> create(String company,
      {required String title,
      required bool wholeOffice,
      required List<String> departments,
      String? contact,
      required bool active,
      required String requestKey});
}

abstract interface class SecretariatMembershipRepository {
  Future<Map> membership(String action, String company, String id,
      [Map<String, dynamic> fields = const {}]);
}

class SecretariatCoverageUnit {
  const SecretariatCoverageUnit(this.id, this.title, this.issue);
  SecretariatCoverageUnit.fromMap(Map row)
      : this(row['id'] as String?, row['title'] as String,
            row['issue'] as String?);
  final String? id, issue;
  final String title;
}

class SecretariatCoverageSnapshot {
  SecretariatCoverageSnapshot.fromMap(Map row)
      : wholeOffice = row['coverage'] == 'Company',
        units = (row['units'] as List)
            .map((row) => SecretariatCoverageUnit.fromMap(row as Map))
            .toList();
  final bool wholeOffice;
  final List<SecretariatCoverageUnit> units;
}

class SecretariatCoverageData {
  SecretariatCoverageData.fromMap(Map row)
      : title = row['title'] as String,
        code = row['code'] as String,
        office = row['company_name'] as String,
        revision = row['revision'] as String,
        active = row['active'] == true,
        canEdit = row['can_edit'] == true,
        hasBranch = row['has_branch'] == true,
        current = SecretariatCoverageSnapshot.fromMap(row),
        options = (row['options'] as List)
            .map((row) => SecretariatChoice.fromMap(row as Map))
            .toList();
  final String title, code, office, revision;
  final bool active, canEdit, hasBranch;
  final SecretariatCoverageSnapshot current;
  final List<SecretariatChoice> options;
}

abstract interface class SecretariatCoverageRepository {
  Future<SecretariatCoverageData> coverage(String company, String id);
  Future<Map> coverageHistory(String company, String id);
  Future<SecretariatCoverageData> updateCoverage(String company, String id,
      {required String revision,
      required bool wholeOffice,
      required List<String> departments});
}

class ServerSecretariatRepository
    implements
        SecretariatRepository,
        SecretariatCreateRepository,
        SecretariatDetailsRepository,
        SecretariatEditRepository,
        SecretariatMembershipRepository,
        SecretariatCoverageRepository,
        SecretariatRegisterEditRepository,
        SecretariatNumberingRepository,
        SecretariatNumberingDraftRepository,
        SecretariatRegisterCreateRepository,
        SecretariatWorkflowsRepository,
        SecretariatRecoveryDesignRepository,
        SecretariatOutboxRepository {
  const ServerSecretariatRepository(this.client, {LocalRecordStore? local})
      : _local = local;
  final FrappeApiClient client;
  final LocalRecordStore? _local;
  LocalRecordStore get _store => _local ?? LocalDatabaseStore.instance;
  static const _cacheType = 'secretariat_list_cache';
  static const _numberingDraftType = 'secretariat_numbering_device_draft';

  String _numberingDraftId(String scope, String parent, String register) =>
      '$_numberingDraftType-$scope-${base64Url.encode(utf8.encode(jsonEncode([parent, register])))}';

  @override
  Future<NumberingDeviceDraft?> readNumberingDraft(
      String company, String parent, String register) async {
    final scope = _offlineScope(company);
    if (!client.isAuthenticated || scope == null) return null;
    final record = await _store.get(_numberingDraftId(scope.id, parent, register));
    if (scope != _offlineScope(company) || record?.entityType != _numberingDraftType) return null;
    final raw = record!.payload;
    final mark = raw['mark'], separator = raw['separator'], width = raw['width'], start = raw['start'];
    if (mark is! String || separator is! String || !['/', '-', '.'].contains(separator) ||
        width is! int || width < 3 || width > 6 || start is! String) {
      return null;
    }
    return (mark: mark, separator: separator, width: width, start: start);
  }

  @override
  Future<void> storeNumberingDraft(
      String company, String parent, String register, NumberingDeviceDraft values) async {
    final scope = _offlineScope(company);
    if (!client.isAuthenticated || scope == null) {
      throw const ApiException(kind: ApiFailureKind.unauthenticated,
          message: 'نشست معتبری برای ذخیره پیش‌نویس روی دستگاه در دسترس نیست.');
    }
    await _store.save(
      id: _numberingDraftId(scope.id, parent, register),
      entityType: _numberingDraftType,
      payload: {'mark': values.mark, 'separator': values.separator,
        'width': values.width, 'start': values.start},
    );
    if (scope != _offlineScope(company)) {
      throw const ApiException(kind: ApiFailureKind.unauthenticated,
          message: 'نشست یا دفتر جاری تغییر کرده است.');
    }
  }

  ({String user, String server, String id, ({int session, int office}) context})? _offlineScope(String company) {
    final api = client;
    if (api is! FrappeClient || isPersonnelRepresentation(api) ||
        company.trim().isEmpty || (api.queueOffice != null && api.queueOffice != company)) {
      return null;
    }
    final user = api.offlineSessionUserId;
    if (user == null || user.isEmpty) return null;
    final server = api.serverIdentity;
    final id = base64Url.encode(utf8.encode(jsonEncode([user, server, company])));
    return (user: user, server: server, id: 'secretariat-cache-$id', context: api.queueContext);
  }

  @override
  Future<List<LocalRecord>> pendingCreates(String company) async {
    final scope = _offlineScope(company);
    if (scope == null) return const [];
    final rows = await _store.list(entityType: secretariatCreateMethod, statuses: const {
      LocalSyncStatus.localOnly, LocalSyncStatus.pendingSync, LocalSyncStatus.syncFailed,
    });
    if (scope != _offlineScope(company)) return const [];
    return rows.where((row) => row.payload['_asoud_owner'] == scope.user &&
        row.payload['_asoud_server'] == scope.server && row.payload[queuedOfficeKey] == company &&
        row.payload['company'] == company).toList();
  }

  @override
  Future<Map> workflowLinks(String company, String id, String search,
          String direction, int start) =>
      _online(
          'list_links',
          company,
          {
            'secretariat_id': id,
            'search': search,
            'direction': direction,
            'start': start
          },
          module: 'secretariat_workflows');

  @override
  Future<Map> workflowChoices(
          String company, String id, String search, int start) =>
      _online('list_workflows', company,
          {'secretariat_id': id, 'search': search, 'start': start},
          module: 'secretariat_workflows');

  @override
  Future<Map> workflowContext(String company, String id, String definition) =>
      _online('get_context', company,
          {'secretariat_id': id, 'definition': definition},
          module: 'secretariat_workflows');

  @override
  Future<void> saveWorkflowLink(
          String company,
          String id,
          String definition,
          String stage,
          String revision,
          String direction,
          String policy,
          String? register,
          String requestKey) =>
      _saveLink(company, id, definition, stage, revision, direction, policy,
          register, requestKey, null);

  @override
  Future<void> saveWorkflowLinkWithRecovery(
          String company,
          String id,
          String definition,
          String stage,
          String revision,
          String direction,
          String policy,
          String? register,
          String requestKey,
          Map<String, Object> recoveryPolicy) =>
      _saveLink(company, id, definition, stage, revision, direction, policy,
          register, requestKey, recoveryPolicy);

  @override
  Future<Map> recoveryPeople(String company, String id, String definition,
          String stage, String search, int start) =>
      _online(
          'list_recovery_people',
          company,
          {
            'secretariat_id': id,
            'definition': definition,
            'stage': stage,
            'search': search,
            'start': start
          },
          module: 'secretariat_workflows');

  Future<void> _saveLink(
      String company,
      String id,
      String definition,
      String stage,
      String revision,
      String direction,
      String policy,
      String? register,
      String requestKey,
      Map<String, Object>? recoveryPolicy) async {
    await _online(
        'save_link',
        company,
        {
          'secretariat_id': id,
          'definition': definition,
          'stage': stage,
          'revision': revision,
          'direction': direction,
          'policy': policy,
          if (register != null) 'register_id': register,
          if (recoveryPolicy != null) 'recovery_policy': recoveryPolicy,
          'request_key': requestKey,
        },
        module: 'secretariat_workflows');
  }

  @override
  Future<SecretariatPageData> list(
      {required String company,
      required SecretariatStatus status,
      required String search,
      int start = 0}) async {
    final scope = _offlineScope(company);
    try {
      final data = await client.callAsoudMethod(
          'asoud_erp.api.v1.secretariats.list_secretariats',
          data: {'company': company, 'status': status.name, 'search': search, 'start': start});
      if (data is! Map || data['company'] != company) throw const ApiException.protocol();
      final page = SecretariatPageData.fromMap(data);
      if (scope != null && scope == _offlineScope(company) &&
          status == SecretariatStatus.all && search.isEmpty && start == 0) {
        try {
          // Do not keep personnel names or individual contacts in the offline list.
          await _store.save(id: scope.id, entityType: _cacheType, payload: {
            'counts': data['counts'], 'can_create': page.canCreate,
            'can_manage_settings': page.canManageSettings,
            'items': [for (final row in page.items) {
              'id': row.id, 'title': row.title, 'code': row.code, 'active': row.active,
              'coverage': row.entireCompany ? 'Company' : 'Selected', 'units': const <String>[],
            }],
          });
        } catch (_) {
          // Lack of local storage must not break a valid online response.
        }
        if (scope != _offlineScope(company)) throw FrappeClient.queueContextChanged;
      }
      return page;
    } on ApiException catch (error) {
      if (scope == null || scope != _offlineScope(company)) rethrow;
      if (!isRetryableOfflineFailure(error)) {
        // An online denial or scope conflict must not revive an old snapshot.
        try { await _store.delete(scope.id); } catch (_) {}
        rethrow;
      }
      final record = await _store.get(scope.id);
      if (scope != _offlineScope(company)) throw FrappeClient.queueContextChanged;
      final snapshot = record != null &&
              DateTime.now().difference(record.updatedAt) < const Duration(hours: 24)
          ? record.payload : null;
      final needle = search.trim().toLowerCase().replaceAll('ي', 'ی').replaceAll('ك', 'ک');
      String normalize(String value) => value.toLowerCase().replaceAll('ي', 'ی').replaceAll('ك', 'ک');
      final items = [for (final row in (snapshot?['items'] as List? ?? const []).whereType<Map>())
        if ((status == SecretariatStatus.all || (row['active'] == true) == (status == SecretariatStatus.active)) &&
            (normalize(row['title'] as String).contains(needle) || normalize(row['code'] as String).contains(needle))) row];
      final api = client;
      final mayResume = api is FrappeClient && api.canResumeSecretariatOffline(company);
      return SecretariatPageData.fromMap({
        'counts': snapshot?['counts'] ?? {'all': 0, 'active': 0, 'inactive': 0},
        'can_create': mayResume && snapshot?['can_create'] != false,
        'can_manage_settings': mayResume && snapshot?['can_manage_settings'] != false,
        'can_read_letters': false,
        'can_read_internal': false,
        'items': start == 0 ? items : const [], 'total': items.length,
      }, offline: true, cached: snapshot != null);
    }
  }

  Future<Map> _online(String action, String company, Map<String, dynamic> data,
      {String module = 'secretariats'}) async {
    if (!client.isAuthenticated) {
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated,
          message: 'ابتدا وارد حساب شوید.');
    }
    final response = await client.callMethod('asoud_erp.api.v1.$module.$action',
        data: {'company': company, ...data});
    final message = response['message'];
    if (message is! Map) throw const ApiException.protocol();
    final body = AsoudApiResponse<dynamic>.parse(
        Map<String, dynamic>.from(message), (value) => value).data;
    if (body is! Map ||
        (body['company'] ?? (body['secretariat'] as Map?)?['company']) !=
            company) {
      throw const ApiException.protocol();
    }
    return body;
  }

  @override
  Future<Map> membership(String action, String company, String id,
          [Map<String, dynamic> fields = const {}]) =>
      _online(action, company, {...fields, 'secretariat_id': id},
          module: 'secretariat_members');

  Future<Map> _registerRequest(String action, String company, String parent,
      Map<String, dynamic> fields) async {
    final data = await _online(
        action, company, {...fields, 'secretariat_id': parent},
        module: 'secretariat_registers');
    final header = data['secretariat'];
    if (header is! Map ||
        header['id'] != parent ||
        header['company'] != company) {
      throw const ApiException.protocol();
    }
    return data;
  }

  @override
  Future<SecretariatRegisterPageData> registers(
          String company, String secretariatId,
          {String search = '',
          RegisterStatus status = RegisterStatus.all,
          RegisterType type = RegisterType.all,
          int start = 0}) async =>
      SecretariatRegisterPageData.fromMap(await _registerRequest(
          'list_secretariat_registers', company, secretariatId, {
        'search': search,
        'status': status.name,
        'register_type': type.wire,
        'start': start
      }));

  @override
  Future<RegisterDetails> register(
      String company, String secretariatId, String registerId) async {
    final row = await _registerRequest('get_secretariat_register', company,
        secretariatId, {'register_id': registerId});
    return _decodeRegister(row, registerId);
  }

  RegisterDetails _decodeRegister(Map data, String id) {
    final item = RegisterDetails.fromMap(data);
    if (item.register.id != id || item.revision.isEmpty) {
      throw const ApiException.protocol();
    }
    return item;
  }

  @override
  Future<RegisterDetails> updateRegister(String company, String parent,
          String id, String revision, RegisterValues changes) async =>
      _decodeRegister(
          await _registerRequest(
              'update_secretariat_register', company, parent, {
            'register_id': id,
            'revision': revision,
            'register_name': changes.title,
            'register_code': changes.code,
            'register_type': changes.type.wire,
            'active': changes.active
          }),
          id);

  @override
  Future<RegisterHistory> registerHistory(
      String company, String parent, String id,
      {int start = 0}) async {
    final data = await _registerRequest('get_secretariat_register_history',
        company, parent, {'register_id': id, 'start': start});
    _decodeRegister(data, id);
    return RegisterHistory.fromMap(data);
  }

  @override
  Future<RegisterNumbering> numbering(
      String company, String parent, String id) async {
    final data = await _registerRequest('get_secretariat_numbering_settings',
        company, parent, {'register_id': id});
    _decodeRegister(data, id);
    return RegisterNumbering.fromMap(data);
  }

  @override
  Future<RegisterNumbering> saveNumbering(String company, String parent,
      String id, int year, String revision, NumberingValues values) async {
    final data = await _registerRequest(
        'save_secretariat_numbering_settings', company, parent, {
      'register_id': id,
      'year': year,
      'revision': revision,
      'shared_abbreviation': values.shared,
      'register_abbreviation': values.mark,
      'separator': values.separator,
      'digit_width': values.width,
      'start_number': values.start,
    });
    _decodeRegister(data, id);
    return RegisterNumbering.fromMap(data);
  }

  @override
  Future<RegisterHistory> numberingHistory(
      String company, String parent, String id,
      {int start = 0}) async {
    final data = await _registerRequest('get_secretariat_numbering_history',
        company, parent, {'register_id': id, 'start': start});
    _decodeRegister(data, id);
    return RegisterHistory.fromMap(data);
  }

  @override
  Future<RegisterSecretariat> registerCreateContext(
          String company, String id) async =>
      RegisterSecretariat.fromMap((await _registerRequest(
              'get_register_create_context', company, id, {}))['secretariat']
          as Map);

  @override
  Future<String> suggestRegisterCode(
      String company, String id, RegisterType type) async {
    final response = await _registerRequest('suggest_secretariat_register_code',
        company, id, {'register_type': type.wire});
    if (response['type'] != type.wire || response['code'] is! String) {
      throw const ApiException.protocol();
    }
    return response['code'] as String;
  }

  @override
  Future<SecretariatRegister> createRegister(
      String company, String id, RegisterDraft draft) async {
    final response =
        await _registerRequest('create_secretariat_register', company, id, {
      'register_name': draft.title,
      'register_code': draft.code,
      'register_type': draft.type.wire,
      'active': draft.active,
      'request_key': draft.requestKey,
    });
    final item = SecretariatRegister.fromMap(response['register'] as Map);
    if (item.id.isEmpty ||
        item.title != draft.title ||
        item.code != draft.code ||
        item.type != draft.type ||
        item.active != draft.active) {
      throw const ApiException.protocol();
    }
    return item;
  }

  Future<Map> _coverage(String action, String company, String id,
      [Map<String, dynamic> fields = const {}]) async {
    final result = await _online(
        action, company, {...fields, 'secretariat_id': id},
        module: 'secretariat_coverage');
    if (result['id'] != id) throw const ApiException.protocol();
    return result;
  }

  @override
  Future<SecretariatCoverageData> coverage(String company, String id) async =>
      SecretariatCoverageData.fromMap(
          await _coverage('get_coverage', company, id));

  @override
  Future<Map> coverageHistory(String company, String id) =>
      _coverage('get_coverage_history', company, id);

  @override
  Future<SecretariatCoverageData> updateCoverage(String company, String id,
          {required String revision,
          required bool wholeOffice,
          required List<String> departments}) async =>
      SecretariatCoverageData.fromMap(
          await _coverage('update_coverage', company, id, {
        'revision': revision,
        'coverage': wholeOffice ? 'Company' : 'Selected',
        'departments': departments,
      }));

  List<SecretariatChoice> _choices(dynamic source) =>
      [for (final row in source as List) SecretariatChoice.fromMap(row as Map)];

  @override
  Future<SecretariatDetails> details(String company, String id) async {
    final data =
        await _online('get_secretariat', company, {'secretariat_id': id});
    if (data['id'] != id) throw const ApiException.protocol();
    return SecretariatDetails.fromMap(data);
  }

  SecretariatEditData _editData(Map data, String id) {
    if (data['id'] != id || data['modified'] is! String) {
      throw const ApiException.protocol();
    }
    return SecretariatEditData.fromMap(data);
  }

  @override
  Future<SecretariatEditData> editData(String company, String id) async =>
      _editData(
          await _online(
              'get_secretariat_edit', company, {'secretariat_id': id}),
          id);

  @override
  Future<SecretariatPeople> editPeople(String company, String id, String search,
      {int start = 0}) async {
    final data = await _online('list_edit_people', company,
        {'secretariat_id': id, 'search': search, 'start': start});
    return (items: _choices(data['items']), next: data['next_start'] as int?);
  }

  @override
  Future<SecretariatEditData> updateDetails(String company, String id,
          {required String modified,
          required String title,
          required String? contact,
          required bool active}) async =>
      _editData(
          await _online('update_secretariat', company, {
            'secretariat_id': id,
            'modified': modified,
            'title': title,
            'primary_contact': contact,
            'active': active,
          }),
          id);

  @override
  Future<List<SecretariatChoice>> createOptions(String company) async {
    final scope = _offlineScope(company);
    try {
      return _choices((await _online('get_create_options', company, {}))['units']);
    } on ApiException catch (error) {
      if (scope == null || scope != _offlineScope(company) || !isRetryableOfflineFailure(error)) rethrow;
      return const [];
    }
  }

  @override
  Future<SecretariatPeople> people(String company, String search,
      {int start = 0}) async {
    final data = await _online(
        'list_create_people', company, {'search': search, 'start': start});
    return (items: _choices(data['items']), next: data['next_start'] as int?);
  }

  @override
  Future<String> create(String company,
      {required String title,
      required bool wholeOffice,
      required List<String> departments,
      String? contact,
      required bool active,
      required String requestKey}) async {
    final payload = <String, dynamic>{
      'title': title,
      'coverage': wholeOffice ? 'Company' : 'Selected',
      'departments': departments,
      if (contact != null) 'primary_contact': contact,
      'active': active,
      'request_key': requestKey
    };
    final api = client;
    final data = api is FrappeClient && !isPersonnelRepresentation(api)
        ? await api.queueSecretariatCreate({'company': company, ...payload})
        : await _online('create_secretariat', company, payload);
    final code = data is Map ? data['code'] : null;
    if (data is! Map || data['id'] is! String || code is! String || code.isEmpty) {
      throw const ApiException.protocol();
    }
    return code;
  }
}
