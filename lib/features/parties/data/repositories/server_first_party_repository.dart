import '../../../../core/offline/local_database_store.dart';
import '../../../../core/offline/local_record.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/offline/offline_failure.dart';
import '../../../../core/utils/identity_request_id.dart';
import '../../domain/entities/party_profile.dart';
import '../../domain/repositories/party_repository.dart';
import '../demo/party_demo_data.dart';
import 'frappe_party_repository.dart';

/// A save that carried bank numbers while the server could not be reached.
const bankOfflineCode = 'BANK_NEEDS_CONNECTION';

class ServerFirstPartyRepository
    implements PartyRepository, LocalPersonnelSuggestions, PartyIdentityReviewRepository, PartyDirectoryRepository {
  ServerFirstPartyRepository(this._remote,
      {LocalRecordStore? local, this.localPreview})
      : _local = local ?? LocalDatabaseStore.instance;

  final PartyRepository _remote;
  final _creationKeys = Expando<String>();
  final LocalRecordStore _local;
  final bool Function()? localPreview;
  bool get _isPreview => localPreview?.call() ?? false;
  FrappeClient? get _transport {
    final remote = _remote;
    final client = remote is FrappePartyRepository ? remote.client : null;
    return client is FrappeClient ? client : null;
  }
  String? _scope([String? company]) {
    final client = _transport;
    return _isPreview || client == null ? '' : client.officeCacheScope(company: company);
  }

  void _checkScope(({int session, int office})? context) {
    if (_transport?.queueContext != context) throw FrappeClient.queueContextChanged;
  }
  PartyIdentityReviewRepository? get _identityRemote {
    final remote = _remote;
    return !_isPreview && remote is PartyIdentityReviewRepository
        ? remote as PartyIdentityReviewRepository : null;
  }

  @override
  bool get supportsOnlineIdentityReview => _identityRemote?.supportsOnlineIdentityReview == true;

  @override
  Future<IdentityReviewOptions> identityReviewOptions(String company, String profile) =>
      _identityRemote!.identityReviewOptions(company, profile);

  @override
  Future<void> reviewIdentity(String profile, {String? source}) =>
      _identityRemote!.reviewIdentity(profile, source: source);
  @override
  bool get supportsLocalSuggestions => _isPreview;

  @override
  Future<void> suggestLocalPersonnel(String company) async {
    if (!_isPreview || company.trim().isEmpty) {
      throw StateError(
          'برای پیشنهاد محلی، ابتدا دفتر حالت نمونه را انتخاب کنید.');
    }
    const titles = ['حسابدار', 'کارشناس منابع انسانی', 'کارشناس فروش'];
    final existing = await _localProfiles();
    for (var index = 0; index < titles.length; index++) {
      if (!_isPreview) {
        throw StateError('حالت کار تغییر کرد؛ دوباره تلاش کنید.');
      }
      final id = 'LOCAL-SAMPLE-${Uri.encodeComponent(company)}-${index + 1}';
      final marker =
          'پرسنل پیشنهادی نمونه ${index + 1}؛ اطلاعات غیرواقعی و قابل ویرایش.';
      if (existing.any((person) =>
          person.id == id ||
          (person.company == company && person.description == marker))) {
        continue;
      }
      await _saveProfile(
          PartyProfile(
            id: id,
            company: company,
            kind: PartyKind.individual,
            displayName: 'پرسنل نمونه ${index + 1}',
            roles: const {PartyRole.employee},
            jobTitle: titles[index],
            description: marker,
          ),
          LocalSyncStatus.localOnly);
    }
  }

  PartyDirectoryRepository get _onlineDirectory => _remote as PartyDirectoryRepository;

  @override
  Future<Map<String, dynamic>> related(String company, String id, String section, {int start = 0}) async {
    final context = _transport?.queueContext;
    final result = await _onlineDirectory.related(company, id, section, start: start);
    _checkScope(context);
    return result;
  }

  @override
  Future<void> saveRelated(String company, String id, String section, Map<String, dynamic> values,
      {String? record, String? revision, String? requestId}) async {
    final context = _transport?.queueContext;
    await _onlineDirectory.saveRelated(company, id, section, values, record: record, revision: revision, requestId: requestId);
    _checkScope(context);
  }

  @override
  Future<void> setStatus(PartyProfile profile, bool disabled, String reason) async {
    final context = _transport?.queueContext;
    await _onlineDirectory.setStatus(profile, disabled, reason);
    _checkScope(context);
  }

  @override
  Future<Map<String, dynamic>> importRows(String company, List<Map<String, dynamic>> rows, {required bool preview}) async {
    final context = _transport?.queueContext;
    final result = await _onlineDirectory.importRows(company, rows, preview: preview);
    _checkScope(context);
    return result;
  }

  @override
  Future<Map<String, dynamic>> exportPage(String company, Map<String, dynamic> filters) async {
    final context = _transport?.queueContext;
    final result = await _onlineDirectory.exportPage(company, filters);
    _checkScope(context);
    return result;
  }

  Future<void> _redactStoredFinance(String? company) async {
    if (_isPreview) return;
    final scope = _scope(company);
    if (scope == null) return;
    const keys = ['bank_name', 'iban', 'account_number', 'card_number', 'account_holder',
      'credit_limit', 'opening_balance', 'balance_type'];
    for (final record in await _local.list(entityType: 'party_profile')) {
      if (!_inScope(record, scope) || record.status == LocalSyncStatus.localOnly || !keys.any(record.payload.containsKey)) continue;
      final payload = Map<String, dynamic>.from(record.payload);
      keys.forEach(payload.remove);
      payload['bank_unavailable'] = true;
      await _local.save(id: record.id, entityType: record.entityType, payload: payload,
          status: record.status, attempts: record.attempts, nextAttemptAt: record.nextAttemptAt);
    }
  }

  @override
  Future<PartyPage> page({String? company, PartyRole? role, String? search,
      int start = 0, String status = 'all', PartyKind? kind, String? review}) async {
    await _redactStoredFinance(company);
    final Object remote = _remote;
    if (_isPreview || remote is! PartyDirectoryRepository) {
      final rows = (await list(company: company, role: role, search: search))
          .where((row) => (kind == null || row.kind == kind) &&
              (status == 'all' || row.disabled == (status == 'inactive'))).toList();
      final items = rows.skip(start).take(30).toList();
      return (items: items, total: rows.length,
          nextStart: start + items.length < rows.length ? start + items.length : null,
          allowedActions: {'create': _isPreview, 'read': true});
    }
    final context = _transport?.queueContext;
    final result = await remote.page(company: company, role: role, search: search,
        start: start, status: status, kind: kind, review: review);
    _checkScope(context);
    return result;
  }

  @override
  Future<PartyProfile> getParty(String company, String id) async {
    final Object remote = _remote;
    if (!_isPreview && remote is PartyDirectoryRepository) {
      final context = _transport?.queueContext;
      final value = await remote.getParty(company, id);
      _checkScope(context);
      return value;
    }
    return (await list(company: company)).firstWhere((row) => row.id == id);
  }

  @override
  Future<List<PartyProfile>> list({
    String? company,
    PartyRole? role,
    String? search,
  }) async {
    await _redactStoredFinance(company);
    if (_isPreview) {
      final local = await _localProfiles();
      // Fresh preview: demo customers and suppliers so the party screens
      // can be tried. Never persisted; any saved party replaces them.
      final rows = local.isEmpty ? demoParties() : local;
      return _filter(rows, company, role, search).map((row) => _copyProfile(row,
          allowedActions: const {'write': true, 'read_codes': true, 'manage_codes': true})).toList();
    }
    final context = _transport?.queueContext;
    final scope = _scope(company);
    try {
      final remote =
          await _remote.list(company: company, role: role, search: search);
      final shown = <PartyProfile>[];
      for (final profile in remote) {
        _checkScope(context);
        final scoped = _scope(profile.company);
        if (scope == null || scoped != scope) {
          shown.add(profile);
          continue;
        }
        await _cacheProfile(profile, scope);
        shown.add(profile);
      }
      _checkScope(context);
      return shown;
    } catch (error) {
      // A cached record cannot prove that the current user still has access.
      // Pending drafts remain stored separately and are never treated as rows
      // authorized by a successful server page.
      rethrow;
    }
  }

  @override
  Future<PartyProfile> save(
    PartyProfile profile, {
    PartyRole? primaryRole,
    Set<String> detailGroups = const {},
  }) async {
    final requestId = _remote is FrappePartyRepository && !_isPreview &&
            profile.id == null &&
            (profile.company?.isNotEmpty ?? false)
        ? profile.identityRequestId ?? (_creationKeys[profile] ??= newIdentityRequestId())
        : profile.identityRequestId;
    final draft = _copyProfile(
      profile,
      id: profile.id?.isNotEmpty == true
          ? profile.id
          : 'LOCAL-${DateTime.now().microsecondsSinceEpoch}',
      detailGroups: detailGroups,
      identityRequestId: requestId,
    );
    if (_isPreview) {
      final details = <FloatingDetail>[];
      // Validate every group before allocating any local codes.
      for (final group in detailGroups) {
        await _nextLocalCode(group);
      }
      for (final group in detailGroups) {
        details.add(await createDetail(
            title: draft.displayName,
            type: switch (
                primaryRole ?? draft.roles.firstOrNull ?? PartyRole.other) {
              PartyRole.customer => 'Customer',
              PartyRole.supplier => 'Supplier',
              PartyRole.employee => 'Employee',
              PartyRole.shareholder => 'Shareholder',
              PartyRole.other => 'Other',
            },
            detailGroup: group,
            profileId: draft.id!));
      }
      final saved = _copyProfile(draft, floatingDetails: details);
      await _saveProfile(saved, LocalSyncStatus.localOnly);
      return saved;
    }
    final context = _transport?.queueContext;
    final scope = _scope(profile.company);
    try {
      final saved = await _remote.save(
        requestId == profile.identityRequestId
            ? profile
            : _copyProfile(profile, identityRequestId: requestId),
        primaryRole: primaryRole,
        detailGroups: detailGroups,
      );
      _checkScope(context);
      if (scope != null && _scope(saved.company) == scope) {
        await _saveProfile(saved, LocalSyncStatus.synced, scope: scope);
      }
      return saved;
    } catch (error) {
      if (!isRetryableOfflineFailure(error)) rethrow;
      if (profile.manualPersonCode != null) {
        throw const ApiException(kind: ApiFailureKind.validation,
            message: 'ثبت کد دستی به اتصال سرور نیاز دارد. با همین اطلاعات دوباره تلاش کنید.');
      }
      if (profile.bankChanged == true || (_transport != null &&
          profile.bankChanged != false &&
          (profile.id?.isEmpty ?? true) &&
          [profile.iban, profile.accountNumber, profile.cardNumber].any((value) => value != null))) {
        throw const ApiException(
            kind: ApiFailureKind.validation,
            code: bankOfflineCode,
            message:
                'اطلاعات بانکی فقط با اتصال به سرور ذخیره می‌شود و چیزی ثبت نشد. اتصال را بررسی کنید و دوباره ذخیره کنید.');
      }
      _checkScope(context);
      if (scope == null || (_transport != null && !isQueuedOffline(error))) rethrow;
      await _saveProfile(draft, LocalSyncStatus.pendingSync, scope: scope);
      return _copyProfile(draft, pendingSync: true);
    }
  }

  @override
  Future<String> previewNextCode(String detailGroup) async {
    if (_isPreview) return _nextLocalCode(detailGroup);
    try {
      return await _remote.previewNextCode(detailGroup);
    } catch (error) {
      if (!isRetryableOfflineFailure(error)) rethrow;
      if (_transport != null) rethrow;
      return _nextLocalCode(detailGroup);
    }
  }

  Future<String> _nextLocalCode(String detailGroup) async {
    final groups =
        (await _local.list(entityType: 'detail_group')).where(_visibleRecord);
    final group = groups
        .where((r) =>
            r.payload['id'] == detailGroup ||
            (r.payload['id'] == '' && r.payload['code'] == detailGroup))
        .firstOrNull;
    final startCode = group?.payload['code']?.toString();
    final start = int.tryParse(startCode ?? '');
    if (start == null || group?.payload['disabled'] == true) {
      throw StateError('گروه تفصیلی فعال با کد عددی انتخاب کنید.');
    }
    final details = await _localDetails(detailGroup: detailGroup);
    final codes =
        details.map((item) => int.tryParse(item.code)).whereType<int>();
    final last = codes.fold(start - 1, (a, b) => a > b ? a : b);
    return (last + 1).toString().padLeft(startCode!.length, '0');
  }

  @override
  Future<List<FloatingDetail>> availableDetails({String? group, String? search, int start = 0}) async {
    if (_isPreview) {
      return (await listDetails(detailGroup: group, search: search))
        .where((row) => row.linkedDocument == null || row.linkedDocument!.isEmpty).skip(start).take(30).toList();
    }
    final context = _transport?.queueContext;
    final result = await _onlineDirectory.availableDetails(group: group, search: search, start: start);
    _checkScope(context);
    return result;
  }

  @override
  Future<List<FloatingDetail>> listDetails({
    String? detailGroup,
    String? search,
  }) async {
    if (_isPreview) {
      return _filterDetails(await _localDetails(), detailGroup, search);
    }
    final context = _transport?.queueContext;
    final remote = await _remote.listDetails(detailGroup: detailGroup, search: search);
    _checkScope(context);
    for (final detail in remote) {
      _checkScope(context);
      await _cacheDetail(detail);
    }
    _checkScope(context);
    return remote;
  }

  @override
  Future<FloatingDetail> createDetail({
    required String title,
    required String type,
    required String detailGroup,
    required String profileId,
  }) async {
    if (_isPreview) {
      final existing = (await _localDetails(detailGroup: detailGroup))
          .where((item) => item.linkedDocument == profileId)
          .firstOrNull;
      if (existing != null) {
        final updated = FloatingDetail(
            id: existing.id,
            code: existing.code,
            title: title,
            type: type,
            groupId: existing.groupId,
            groupTitle: existing.groupTitle,
            linkedDocument: profileId);
        await _saveDetail(updated, LocalSyncStatus.localOnly);
        return updated;
      }
      final code = await _nextLocalCode(detailGroup);
      final draft = FloatingDetail(
          id: 'LOCAL-PREVIEW-$detailGroup-$code',
          code: code,
          title: title,
          type: type,
          groupId: detailGroup,
          linkedDocument: profileId);
      await _saveDetail(draft, LocalSyncStatus.localOnly);
      return draft;
    }
    try {
      final saved = await _remote.createDetail(
        title: title,
        type: type,
        detailGroup: detailGroup,
        profileId: profileId,
      );
      await _saveDetail(saved, LocalSyncStatus.synced);
      return saved;
    } catch (error) {
      if (!isRetryableOfflineFailure(error)) rethrow;
      if (_transport != null) rethrow;
      final code = await previewNextCode(detailGroup);
      final draft = FloatingDetail(
        id: 'LOCAL-$detailGroup-$code',
        code: code,
        title: title,
        type: type,
        groupId: detailGroup,
        linkedDocument: profileId,
        linkedDoctype: 'ASOUD Party Profile',
      );
      await _saveDetail(draft, LocalSyncStatus.pendingSync);
      rethrow;
    }
  }

  @override
  Future<void> disableParty(String id) async {
    if (_isPreview) {
      await _setPartyDisabled(id, LocalSyncStatus.localOnly);
      return;
    }
    try {
      await _remote.disableParty(id);
      await _setPartyDisabled(id, LocalSyncStatus.synced);
    } catch (error) {
      if (!isRetryableOfflineFailure(error)) rethrow;
      if (!isQueuedOffline(error)) rethrow;
      await _setPartyDisabled(id, LocalSyncStatus.pendingSync);
      rethrow;
    }
  }

  @override
  Future<void> linkDetail(
      {required String detailId, required String profileId}) async {
    if (_isPreview) {
      await _setDetailLink(detailId, profileId, LocalSyncStatus.localOnly);
      return;
    }
    try {
      await _remote.linkDetail(detailId: detailId, profileId: profileId);
      await _setDetailLink(detailId, profileId, LocalSyncStatus.synced);
    } catch (error) {
      if (!isRetryableOfflineFailure(error)) rethrow;
      if (!isQueuedOffline(error)) rethrow;
      await _setDetailLink(detailId, profileId, LocalSyncStatus.pendingSync);
      rethrow;
    }
  }

  Future<void> _cacheProfile(PartyProfile value, String scope) async {
    final existing = await _local.get(_profileId(value, scope));
    if (_isPending(existing)) return;
    await _saveProfile(value, LocalSyncStatus.synced, scope: scope);
  }

  Future<void> _cacheDetail(FloatingDetail value) async {
    final scope = _scope();
    if (scope == null) return;
    final existing = await _local.get(_detailId(value, scope));
    if (_isPending(existing)) return;
    await _saveDetail(value, LocalSyncStatus.synced, scope: scope);
  }

  bool _isPending(LocalRecord? record) =>
      record != null &&
      const {LocalSyncStatus.localOnly, LocalSyncStatus.pendingSync, LocalSyncStatus.syncFailed}
          .contains(record.status);

  Future<void> _saveProfile(PartyProfile value, LocalSyncStatus status, {String? scope}) async {
    scope ??= _scope(value.company);
    if (scope == null) return;
    final payload = _profileToMap(value);
    // Outside the device-only demo, bank numbers are never written to disk.
    if (status != LocalSyncStatus.localOnly) {
      const ['bank_name', 'iban', 'account_number', 'card_number', 'account_holder',
        'credit_limit', 'opening_balance', 'balance_type'].forEach(payload.remove);
      payload['bank_unavailable'] = true;
    }
    if (scope.isNotEmpty) {
      payload['cache_scope'] = scope;
      payload.remove('account_holder');
    }
    await _local.save(
      id: _profileId(value, scope),
      entityType: 'party_profile',
      payload: payload,
      status: status,
    );
  }

  Future<void> _saveDetail(FloatingDetail value, LocalSyncStatus status, {String? scope}) async {
    scope ??= _scope();
    if (scope == null) return;
    await _local.save(
        id: _detailId(value, scope),
        entityType: 'floating_detail',
        payload: {..._detailToMap(value), if (scope.isNotEmpty) 'cache_scope': scope},
        status: status,
      );
  }

  Future<List<PartyProfile>> _localProfiles({String? scope, String? company}) async {
    scope ??= _scope(company);
    if (scope == null) return const [];
    return (await _local.list(entityType: 'party_profile'))
          .where((row) => _visibleRecord(row) && _inScope(row, scope!))
          .map((record) => _profileFromMap(record.payload))
          .toList(growable: false);
  }

  Future<List<FloatingDetail>> _localDetails({String? detailGroup}) async {
    final scope = _scope();
    if (scope == null) return const [];
    return (await _local.list(entityType: 'floating_detail'))
          .where((row) => _visibleRecord(row) && _inScope(row, scope))
          .map((record) => _detailFromMap(record.payload))
          .where((item) => detailGroup == null || item.groupId == detailGroup)
          .toList(growable: false);
  }

  bool _inScope(LocalRecord row, String scope) =>
      (row.payload['cache_scope'] ?? '') == scope;

  bool _visibleRecord(LocalRecord record) =>
      localPreview == null ||
      (_isPreview
          ? record.status == LocalSyncStatus.localOnly
          : record.status != LocalSyncStatus.localOnly);

  Future<void> _setPartyDisabled(String id, LocalSyncStatus status) async {
    final profile =
        (await _localProfiles()).where((item) => item.id == id).firstOrNull;
    if (profile != null) {
      await _saveProfile(_copyProfile(profile, disabled: true), status);
    }
  }

  Future<void> _setDetailLink(
    String id,
    String profileId,
    LocalSyncStatus status,
  ) async {
    final detail =
        (await _localDetails()).where((item) => item.id == id).firstOrNull;
    if (detail == null) return;
    await _saveDetail(
      FloatingDetail(
        id: detail.id,
        code: detail.code,
        title: detail.title,
        type: detail.type,
        groupId: detail.groupId,
        groupTitle: detail.groupTitle,
        linkedDocument: profileId,
        linkedDoctype: 'ASOUD Party Profile',
      ),
      status,
    );
  }

  List<PartyProfile> _filter(List<PartyProfile> values, String? company,
          PartyRole? role, String? search) =>
      values.where((item) {
        final query = search?.trim().toLowerCase();
        return (company == null || item.company == company) &&
            (role == null || item.roles.contains(role)) &&
            (query == null ||
                query.isEmpty ||
                item.displayName.toLowerCase().contains(query));
      }).toList(growable: false);

  List<FloatingDetail> _filterDetails(
          List<FloatingDetail> values, String? group, String? search) =>
      values.where((item) {
        final query = search?.trim().toLowerCase();
        return (group == null || item.groupId == group) &&
            (query == null ||
                query.isEmpty ||
                item.title.toLowerCase().contains(query) ||
                item.code.contains(query));
      }).toList(growable: false);

  String _profileId(PartyProfile value, String scope) =>
      'party:${scope.isEmpty ? '' : '$scope:'}${Uri.encodeComponent(_profileKey(value))}';
  String _profileKey(PartyProfile value) => value.id?.isNotEmpty == true
      ? value.id!
      : '${value.company}:${value.kind.name}:${value.displayName}';
  String _detailId(FloatingDetail value, String scope) =>
      'detail:${scope.isEmpty ? '' : '$scope:'}${Uri.encodeComponent(_detailKey(value))}';
  String _detailKey(FloatingDetail value) =>
      value.id.isNotEmpty ? value.id : '${value.groupId}:${value.code}';

  Map<String, dynamic> _detailToMap(FloatingDetail value) => {
        'id': value.id,
        'code': value.code,
        'title': value.title,
        'type': value.type,
        'group_id': value.groupId,
        'group_title': value.groupTitle,
        'linked_document': value.linkedDocument,
        'linked_doctype': value.linkedDoctype,
      };
  FloatingDetail _detailFromMap(Map<String, dynamic> value) => FloatingDetail(
        id: value['id']?.toString() ?? '',
        code: value['code']?.toString() ?? '',
        title: value['title']?.toString() ?? '',
        type: value['type']?.toString() ?? '',
        groupId: value['group_id']?.toString() ?? '',
        groupTitle: value['group_title']?.toString(),
        linkedDocument: value['linked_document']?.toString(),
        linkedDoctype: value['linked_doctype']?.toString(),
      );

  Map<String, dynamic> _profileToMap(PartyProfile value) => {
        'id': value.id,
        'company': value.company,
        'identity_request_id': value.identityRequestId,
        'person_id': value.personId,
        'branch_id': value.branchId,
        'personnel_number': value.personnelNumber,
        'kind': value.kind.name,
        'display_name': value.displayName,
        'first_name': value.firstName,
        'last_name': value.lastName,
        'shared_person_code': value.sharedPersonCode,
        'code_review_required': value.codeReviewRequired,
        'identity_review_required': value.identityReviewRequired,
        'identity_verification_status': value.identityVerificationStatus,
        'roles': value.roles.map((e) => e.name).toList(),
        'national_id': value.nationalId,
        'nationality': value.nationality,
        'residence_country': value.residenceCountry,
        'foreign_identifier': value.foreignIdentifier,
        'mobile': value.mobile,
        'phone': value.phone,
        'email': value.email,
        'website': value.website,
        'province': value.province,
        'city': value.city,
        'address': value.address,
        'postal_code': value.postalCode,
        'bank_name': value.bankName,
        'iban': value.iban,
        'account_number': value.accountNumber,
        'birth_date': value.birthDate,
        'employee_gender': value.employeeGender,
        'date_of_joining': value.dateOfJoining,
        'father_name': value.fatherName,
        'birth_certificate_number': value.birthCertificateNumber,
        'birth_certificate_issue_place': value.birthCertificateIssuePlace,
        'employment_type': value.employmentType,
        'job_title': value.jobTitle,
        'department': value.department,
        'alias_name': value.aliasName,
        'manager_name': value.managerName,
        'registration_number': value.registrationNumber,
        'economic_code': value.economicCode,
        'founding_date': value.foundingDate,
        'secondary_phone': value.secondaryPhone,
        'credit_limit': value.creditLimit,
        'card_number': value.cardNumber,
        'account_holder': value.accountHolder,
        'region': value.region,
        'neighborhood': value.neighborhood,
        'plaque': value.plaque,
        'unit': value.unit,
        'latitude': value.latitude,
        'longitude': value.longitude,
        'description': value.description,
        'opening_balance': value.openingBalance,
        'balance_type': value.balanceType,
        'detail_groups': value.detailGroups.toList(),
        'floating_details': value.floatingDetails.map(_detailToMap).toList(),
        'employee_roles': value.employeeRoles.toList(),
        'employee': value.employee,
        'bank_hidden': value.bankHidden,
        'profile_revision': value.revision,
        'operational_roles': value.operationalRoles?.toList(),
        'disabled': value.disabled,
      };

  PartyProfile _profileFromMap(Map<String, dynamic> value) => PartyProfile(
        identityRequestId: value['identity_request_id'] as String?,
        personId: value['person_id'] as String?,
        branchId: value['branch_id'] as String?,
        personnelNumber: value['personnel_number'] as String?,
        id: value['id']?.toString(),
        company: value['company']?.toString(),
        kind: PartyKind.values.byName(value['kind'] as String),
        displayName: value['display_name']?.toString() ?? '',
        firstName: value['first_name']?.toString(),
        lastName: value['last_name']?.toString(),
        sharedPersonCode: value['shared_person_code']?.toString(),
        codeReviewRequired: value['code_review_required'] == true,
        identityReviewRequired: value['identity_review_required'] == true,
        identityVerificationStatus: value['identity_verification_status']?.toString(),
        roles: (value['roles'] as List? ?? const [])
            .map((e) => PartyRole.values.byName(e.toString()))
            .toSet(),
        nationalId: value['national_id']?.toString(),
        nationality: value['nationality']?.toString(),
        residenceCountry: value['residence_country']?.toString(),
        foreignIdentifier: value['foreign_identifier']?.toString(),
        mobile: value['mobile']?.toString(),
        phone: value['phone']?.toString(),
        email: value['email']?.toString(),
        website: value['website']?.toString(),
        province: value['province']?.toString(),
        city: value['city']?.toString(),
        address: value['address']?.toString(),
        postalCode: value['postal_code']?.toString(),
        bankName: value['bank_name']?.toString(),
        iban: value['iban']?.toString(),
        accountNumber: value['account_number']?.toString(),
        birthDate: value['birth_date']?.toString(),
        employeeGender: value['employee_gender']?.toString(),
        dateOfJoining: value['date_of_joining']?.toString(),
        fatherName: value['father_name']?.toString(),
        birthCertificateNumber: value['birth_certificate_number']?.toString(),
        birthCertificateIssuePlace:
            value['birth_certificate_issue_place']?.toString(),
        employmentType: value['employment_type']?.toString(),
        jobTitle: value['job_title']?.toString(),
        department: value['department']?.toString(),
        aliasName: value['alias_name']?.toString(),
        managerName: value['manager_name']?.toString(),
        registrationNumber: value['registration_number']?.toString(),
        economicCode: value['economic_code']?.toString(),
        foundingDate: value['founding_date']?.toString(),
        secondaryPhone: value['secondary_phone']?.toString(),
        creditLimit: (value['credit_limit'] as num?)?.toDouble(),
        cardNumber: value['card_number']?.toString(),
        accountHolder: value['account_holder']?.toString(),
        region: value['region']?.toString(),
        neighborhood: value['neighborhood']?.toString(),
        plaque: value['plaque']?.toString(),
        unit: value['unit']?.toString(),
        latitude: (value['latitude'] as num?)?.toDouble(),
        longitude: (value['longitude'] as num?)?.toDouble(),
        description: value['description']?.toString(),
        openingBalance: (value['opening_balance'] as num?)?.toDouble(),
        balanceType: value['balance_type']?.toString(),
        detailGroups: (value['detail_groups'] as List? ?? const [])
            .map((e) => e.toString())
            .toSet(),
        floatingDetails: (value['floating_details'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => _detailFromMap(Map<String, dynamic>.from(item)))
            .toList(),
        employeeRoles: (value['employee_roles'] as List? ?? const [])
            .map((e) => e.toString())
            .toSet(),
        disabled: value['disabled'] == true,
        employee: value['employee']?.toString(),
        revision: value['profile_revision']?.toString(),
        operationalRoles: (value['operational_roles'] as List?)
            ?.map((e) => e.toString())
            .toSet(),
        bankUnavailable: value['bank_unavailable'] == true,
        bankHidden: value['bank_hidden'] == true,
      );

  PartyProfile _copyProfile(PartyProfile value,
          {String? id,
          String? identityRequestId,
          Set<String>? detailGroups,
          List<FloatingDetail>? floatingDetails,
          bool? disabled,
          Map<String, bool>? allowedActions,
          bool? pendingSync}) =>
      PartyProfile(
        id: id ?? value.id,
        identityRequestId: identityRequestId ?? value.identityRequestId,
        personId: value.personId,
        branchId: value.branchId,
        userId: value.userId,
        personnelNumber: value.personnelNumber,
        manualPersonCode: value.manualPersonCode,
        bankChanged: value.bankChanged,
        canReviewIdentity: value.canReviewIdentity,
        pendingSync: pendingSync ?? value.pendingSync,
        sharedPersonCode: value.sharedPersonCode,
        codeReviewRequired: value.codeReviewRequired,
        identityReviewRequired: value.identityReviewRequired,
        identityVerificationStatus: value.identityVerificationStatus,
        company: value.company,
        allowedActions: allowedActions ?? value.allowedActions,
      kind: value.kind,
        displayName: value.displayName,
        firstName: value.firstName,
        lastName: value.lastName,
        roles: value.roles,
        nationalId: value.nationalId,
        nationality: value.nationality,
        residenceCountry: value.residenceCountry,
        foreignIdentifier: value.foreignIdentifier,
        mobile: value.mobile,
        phone: value.phone,
        email: value.email,
        website: value.website,
        province: value.province,
        city: value.city,
        address: value.address,
        postalCode: value.postalCode,
        bankName: value.bankName,
        iban: value.iban,
        accountNumber: value.accountNumber,
        birthDate: value.birthDate,
        employeeGender: value.employeeGender,
        dateOfJoining: value.dateOfJoining,
        fatherName: value.fatherName,
        birthCertificateNumber: value.birthCertificateNumber,
        birthCertificateIssuePlace: value.birthCertificateIssuePlace,
        employmentType: value.employmentType,
        jobTitle: value.jobTitle,
        department: value.department,
        aliasName: value.aliasName,
        managerName: value.managerName,
        registrationNumber: value.registrationNumber,
        economicCode: value.economicCode,
        foundingDate: value.foundingDate,
        secondaryPhone: value.secondaryPhone,
        creditLimit: value.creditLimit,
        cardNumber: value.cardNumber,
        accountHolder: value.accountHolder,
        region: value.region,
        neighborhood: value.neighborhood,
        plaque: value.plaque,
        unit: value.unit,
        latitude: value.latitude,
        longitude: value.longitude,
        description: value.description,
        openingBalance: value.openingBalance,
        balanceType: value.balanceType,
        employeeRoles: value.employeeRoles,
        detailGroups: detailGroups ?? value.detailGroups,
        floatingDetails: floatingDetails ?? value.floatingDetails,
        disabled: disabled ?? value.disabled,
        employee: value.employee,
        revision: value.revision,
        operationalRoles: value.operationalRoles,
        operationalRolesChanged: value.operationalRolesChanged,
        bankUnavailable: value.bankUnavailable,
        bankHidden: value.bankHidden,
      );
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
