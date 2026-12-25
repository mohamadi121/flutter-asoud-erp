import 'dart:async';
import 'dart:convert';

import '../../../../core/network/api_exception.dart';
import '../../../../core/offline/local_database_store.dart';
import '../../../../core/offline/local_record.dart';
import '../../../../core/offline/offline_failure.dart';
import '../../domain/entities/office.dart';
import '../../domain/repositories/office_repository.dart';
import '../demo/office_demo_data.dart';
import '../models/office_model.dart';

class ServerFirstOfficeRepository
    implements
        OfficeRepository,
        BranchRepository,
        PersonPolicyRepository,
        LocalPreviewOfficeRepository,
        OfficeOrganizationOptions,
        FirstOfficeRepository {
  ServerFirstOfficeRepository(
    this._remote, {
    LocalRecordStore? local,
    this.localPreview,
    this.cacheIdentity,
    this.defaultOfficeTimeout = const Duration(seconds: 4),
  }) : _local = local ?? LocalDatabaseStore.instance;

  static const _entityType = 'office';
  static const _preferenceEntityType = 'office_preference';
  static const _defaultOfficeId = 'office_preference:default';
  final OfficeRepository _remote;

  @override
  Future<Map<String, dynamic>> savePolicy(String company, Map<String, dynamic> values) async {
    final remote = _remote;
    if (isLocalPreview || remote is! PersonPolicyRepository) {
      throw const ApiException.protocol();
    }
    return (remote as PersonPolicyRepository).savePolicy(company, values);
  }

  @override
  Future<String> createBranch(String company, String branch) async {
    final remote = _remote;
    if (isLocalPreview || remote is! BranchRepository) {
      throw const ApiException.protocol();
    }
    return (remote as BranchRepository).createBranch(company, branch);
  }
  final LocalRecordStore _local;
  final Duration defaultOfficeTimeout;
  final bool Function()? localPreview;
  final List<String> Function()? cacheIdentity;
  @override
  bool get isLocalPreview => localPreview?.call() ?? false;
  @override
  Future<List<OfficeOrganization>> officeOrganizations() {
    final remote = _remote;
    return !isLocalPreview && remote is OfficeOrganizationOptions
        ? (remote as OfficeOrganizationOptions).officeOrganizations()
        : Future.value(const <OfficeOrganization>[]);
  }
  String get _preferenceId =>
      !isLocalPreview && cacheIdentity != null ? '${_namespace}default' :
      '${isLocalPreview ? 'preview:' : ''}$_defaultOfficeId';
  String get _namespaceOrEmpty => cacheIdentity == null ? '' : _namespace;
  String get _namespace => 'office-v2:${Uri.encodeComponent(jsonEncode(cacheIdentity!()))}:';

  @override
  Future<Office> createOffice(Office office) async {
    if (isLocalPreview && await _local.get(_id(office.name)) != null) {
      throw const ApiException(
          kind: ApiFailureKind.conflict,
          message:
              'دفتری با این نام روی دستگاه وجود دارد؛ آن را ویرایش کنید یا نام دیگری بنویسید.');
    }
    return _write(
      office,
      () => _remote.createOffice(office),
    );
  }

  @override
  Future<Office> createFirstOffice(Office office) {
    final remote = _remote;
    return _write(
      office,
      () => remote is FirstOfficeRepository
          ? (remote as FirstOfficeRepository).createFirstOffice(office)
          : remote.createOffice(office),
    );
  }

  @override
  Future<Office> updateOffice(String id, Office office) async {
    // Company names also scope local personnel; do not orphan their records.
    if (isLocalPreview && id != office.name) {
      throw const ApiException(
          kind: ApiFailureKind.validation,
          message:
              'تغییر نام دفتر محلی فعلاً مجاز نیست؛ اطلاعات دیگر قابل ویرایش است.');
    }
    return _write(
      office,
      () => _remote.updateOffice(id, office),
    );
  }

  Future<Office> _write(
    Office draft,
    Future<Office> Function() writeRemote,
  ) async {
    if (isLocalPreview) {
      await _save(draft, LocalSyncStatus.localOnly);
      return draft;
    }
    try {
      final saved = await writeRemote();
      await _save(saved, LocalSyncStatus.synced);
      return saved;
    } catch (error) {
      if (!isRetryableOfflineFailure(error)) rethrow;
      await _save(draft, LocalSyncStatus.pendingSync);
      rethrow;
    }
  }

  @override
  Future<List<Office>> listOffices() async {
    if (isLocalPreview) {
      final local = await _localOffices();
      // Fresh preview: offer the demo company so every screen can be tried.
      // Never persisted; any created office replaces it.
      return local.isEmpty ? [demoPreviewOffice()] : local;
    }
    try {
      final scope = _namespaceOrEmpty;
      final remote = await _remote.listOffices();
      if (scope != _namespaceOrEmpty) throw const ApiException.protocol();
      if (scope.isNotEmpty) {
        final allowed = remote.map((office) => office.companyId).toSet();
        final records = await _local.list(entityType: _entityType);
        for (final record in records) {
          if (record.id.startsWith(scope) && record.status == LocalSyncStatus.synced &&
              !allowed.contains(record.payload['company'])) {
            await _local.delete(record.id);
          }
        }
        final preference = await _local.get('${scope}default');
        if (preference?.status == LocalSyncStatus.synced &&
            !allowed.contains(preference?.payload['company'])) {
          await _local.delete('${scope}default');
        }
      }
      for (final office in remote) {
        if (scope != _namespaceOrEmpty) throw const ApiException.protocol();
        await _cacheRemote(office);
      }
      final pending = await _localOffices(pendingOnly: true);
      if (scope != _namespaceOrEmpty) throw const ApiException.protocol();
      return _mergePending(remote, pending);
    } catch (error) {
      if (!isRetryableOfflineFailure(error)) rethrow;
      return _localOffices();
    }
  }

  @override
  Future<Office?> getDefaultOffice() async {
    if (isLocalPreview) {
      return await _localDefaultOffice() ??
          (await _localOffices()).firstOrNull ??
          demoPreviewOffice();
    }
    try {
      final scope = _namespaceOrEmpty;
      final office =
          await _remote.getDefaultOffice().timeout(defaultOfficeTimeout);
      if (scope != _namespaceOrEmpty) throw const ApiException.protocol();
      if (office != null) await _cacheRemote(office);
      if (scope != _namespaceOrEmpty) throw const ApiException.protocol();
      if (office != null) {
        await _saveDefaultName(office.companyId, status: LocalSyncStatus.synced);
      }
      if (office == null && scope.isNotEmpty) {
        final preference = await _local.get('${scope}default');
        if (preference?.status == LocalSyncStatus.synced) {
          await _local.delete('${scope}default');
        }
      }
      return office;
    } catch (error) {
      if (error is! TimeoutException && !isRetryableOfflineFailure(error)) {
        rethrow;
      }
      return await _localDefaultOffice() ?? (await _localOffices()).firstOrNull;
    }
  }

  @override
  Future<Office> setDefaultOffice(Office office) async {
    if (isLocalPreview) {
      await _save(office, LocalSyncStatus.localOnly);
      await _saveDefaultName(office.companyId, status: LocalSyncStatus.localOnly);
      return office;
    }
    final scope = _namespaceOrEmpty;
    try {
      final saved = await _remote.setDefaultOffice(office);
      if (scope != _namespaceOrEmpty) throw const ApiException.protocol();
      await _save(saved, LocalSyncStatus.synced);
      if (scope != _namespaceOrEmpty) throw const ApiException.protocol();
      await _saveDefaultName(saved.companyId, status: LocalSyncStatus.synced);
      return saved;
    } catch (error) {
      if (scope != _namespaceOrEmpty || !isRetryableOfflineFailure(error)) rethrow;
      await _save(office, LocalSyncStatus.pendingSync);
      rethrow;
    }
  }

  Future<void> _saveDefaultName(String name,
          {LocalSyncStatus status = LocalSyncStatus.synced}) =>
      _local.save(
        id: _preferenceId,
        entityType: _preferenceEntityType,
        payload: {'company': name},
        status: status,
      );

  Future<Office?> _localDefaultOffice() async {
    final preference = await _local.get(_preferenceId);
    final name = preference?.payload['company']?.toString();
    if (name == null || name.isEmpty) return null;
    final offices = await _localOffices();
    return offices.where((office) => office.companyId == name).firstOrNull;
  }

  Future<void> _save(Office office, LocalSyncStatus status) => _local.save(
        id: _id(office.companyId),
        entityType: _entityType,
        payload: _toPayload(office),
        status: status,
      );

  Future<void> _cacheRemote(Office office) async {
    final key = _id(office.companyId);
    final existing = await _local.get(key);
    if (key != _id(office.companyId)) throw const ApiException.protocol();
    if (existing != null &&
        const {LocalSyncStatus.localOnly, LocalSyncStatus.pendingSync, LocalSyncStatus.syncFailed}
            .contains(existing.status)) {
      return;
    }
    await _save(office, LocalSyncStatus.synced);
  }

  Future<List<Office>> _localOffices({bool pendingOnly = false}) async => (await _local.list(
        entityType: _entityType,
      ))
          .where((record) => !pendingOnly || record.status != LocalSyncStatus.synced)
          .where((record) =>
              (!isLocalPreview && cacheIdentity != null)
                  ? record.id == _id('${record.payload['company']}')
                  : localPreview == null ||
              (isLocalPreview
                  ? record.status == LocalSyncStatus.localOnly
                  : record.status != LocalSyncStatus.localOnly))
          .map((record) => OfficeModel.fromSetup(record.payload))
          .toList(growable: false);

  List<Office> _mergePending(List<Office> remote, List<Office> local) {
    final merged = <String, Office>{
      for (final office in remote) office.companyId: office,
    };
    for (final office in local) {
      merged[office.companyId] = office;
    }
    return merged.values.toList(growable: false);
  }

  String _id(String name) =>
      !isLocalPreview && cacheIdentity != null ? '$_namespace${Uri.encodeComponent(name.trim())}' :
      '${isLocalPreview ? 'preview:' : ''}office:${Uri.encodeComponent(name.trim())}';

  Map<String, dynamic> _toPayload(Office office) => {
        'company': office.companyId,
        'company_name': office.name,
        'office_type': office.type == OfficeType.legal ? 'Legal' : 'Personal',
        'national_id': office.nationalId,
        'economic_code': office.economicCode,
        'auto_generate_detail_code': office.generateDetailCode,
        'owner_full_name': office.ownerFullName,
        'registration_number': office.registrationNumber,
        'activity_type': office.activityType,
        'company_type': office.companyType,
        'parent_office': office.parentOffice,
        'parent_company': office.parentCompany,
        'is_group': office.isGroup,
        'structure': office.structure,
        'branches': office.branches,
        if (office.codingPolicy.isNotEmpty)
          'coding_policy': {...office.codingPolicy, 'can_edit': false, 'can_assign_manual': false},
        'phone': office.phone,
        'landline': office.landline,
        'email': office.email,
        'website': office.website,
        'province': office.province,
        'city': office.city,
        'address': office.address,
        'postal_code': office.postalCode,
        'fiscal_year': office.fiscalYear,
        'fiscal_year_start_month': office.fiscalYearStart.month,
        'chart_template': office.chartTemplate,
        'description': office.description,
        'modified': office.lastSyncedAt?.toIso8601String(),
        'complete': office.setupComplete,
        'office_saved': office.officeSaved ?? office.setupComplete,
        'accounting_saved': office.accountingSaved ?? office.setupComplete,
        'roles_saved': office.rolesSaved ?? office.setupComplete,
      };
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
