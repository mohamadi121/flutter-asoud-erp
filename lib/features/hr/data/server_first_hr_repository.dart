import 'dart:async';
import 'dart:convert';

import '../../../core/network/frappe_client.dart';
import '../../../core/offline/local_database_store.dart';
import '../../../core/offline/local_record.dart';
import '../../../core/offline/offline_failure.dart';
import '../domain/hr_models.dart';
import '../domain/hr_repository.dart';
import 'frappe_hr_repository.dart';

typedef _HrCacheScope = ({
  String prefix,
  bool cacheable,
  bool offline,
  void Function() check,
});

class ServerFirstHrRepository implements HrRepository, ScopedWorkReportRepository {
  ServerFirstHrRepository(
    this.remote, {
    LocalRecordStore? local,
    this.dashboardTimeout = const Duration(seconds: 4),
  }) : local = local ?? LocalDatabaseStore.instance;
  final HrRepository remote;
  final LocalRecordStore local;
  final Duration dashboardTimeout;

  Future<_HrCacheScope> _scope([String? company]) async {
    final remote = this.remote;
    final client = remote is FrappeHrRepository ? remote.client : null;
    if (client is! FrappeClient) {
      return (prefix: '', cacheable: true, offline: true, check: () {});
    }
    final context = client.queueContext;
    void check() {
      if (context != client.queueContext || !client.isAuthenticated) {
        throw FrappeClient.queueContextChanged;
      }
    }
    final owner = client.localStorageUserId ?? (await client.getCurrentUser()).userId;
    check();
    final office = client.queueOffice;
    final target = company ?? office;
    final cacheable = office != null && target == office;
    return (
      prefix: 'hr:${Uri.encodeComponent(jsonEncode([client.serverIdentity, owner, target]))}:',
      cacheable: cacheable,
      offline: cacheable && client.offlineSessionUserId == owner,
      check: check,
    );
  }

  @override
  Future<HrDashboard> dashboard(String company) async {
    final scope = await _scope(company);
    final id = '${scope.prefix}hr-dashboard:${Uri.encodeComponent(company)}';
    try {
      final value = await remote.dashboard(company).timeout(dashboardTimeout);
      scope.check();
      if (scope.cacheable) {
        await local.save(
          id: id,
          entityType: '${scope.prefix}hr_dashboard:$company',
          payload: _dashboardToJson(value, scope),
          status: LocalSyncStatus.synced,
        );
      }
      scope.check();
      return value;
    } catch (error) {
      if (!_canUseLocalFallback(error) || !scope.offline) rethrow;
      final cached = await local.get(id);
      scope.check();
      if (cached != null) {
        return HrDashboard.fromJson({...cached.payload}
          ..remove('unread_notifications')
          ..remove('unread_communications'));
      }
      return HrDashboard(
        employee: HrEmployee(id: '', name: '', company: company),
      );
    }
  }

  bool _canUseLocalFallback(Object error) =>
      error is TimeoutException || isRetryableOfflineFailure(error);

  @override
  Future<HrEmployee> myProfile() async {
    final scope = await _scope();
    try {
      final value = await remote.myProfile();
      scope.check();
      if (scope.cacheable) {
        await local.save(
          id: '${scope.prefix}hr-profile:me',
          entityType: '${scope.prefix}hr_profile',
          payload: _employeeCache(value, scope),
          status: LocalSyncStatus.synced,
        );
      }
      scope.check();
      return value;
    } catch (error) {
      if (!isRetryableOfflineFailure(error) || !scope.offline) rethrow;
      final cached = await local.get('${scope.prefix}hr-profile:me');
      scope.check();
      return cached == null
          ? const HrEmployee(id: '', name: '', company: '')
          : HrEmployee.fromJson(cached.payload);
    }
  }

  @override
  Future<List<HrEmployee>> team({String query = ''}) async {
    final scope = await _scope();
    try {
      final values = await remote.team(query: query);
      scope.check();
      for (final value in values) {
        if (!scope.cacheable) break;
        scope.check();
        await local.save(
          id: '${scope.prefix}hr-employee:${value.id}',
          entityType: '${scope.prefix}hr_employee',
          payload: _employeeCache(value, scope),
          status: LocalSyncStatus.synced,
        );
      }
      scope.check();
      return values;
    } catch (error) {
      if (!isRetryableOfflineFailure(error) || !scope.offline) rethrow;
      final values = (await local.list(entityType: '${scope.prefix}hr_employee'))
          .map((record) => HrEmployee.fromJson(record.payload));
      scope.check();
      if (scope.prefix.isNotEmpty) {
        return values.where((item) => query.isEmpty || item.name.contains(query)).toList();
      }
      final partyEmployees = (await local.list(entityType: 'party_profile'))
          .where((record) => (record.payload['roles'] as List? ?? const [])
              .map((role) => role.toString())
              .contains('employee'))
          .map((record) => HrEmployee(
                id: record.payload['id']?.toString() ?? '',
                name: record.payload['display_name']?.toString() ?? '',
                company: record.payload['company']?.toString() ?? '',
                department: record.payload['department']?.toString() ?? '',
                designation: record.payload['job_title']?.toString() ?? '',
                phone: record.payload['mobile']?.toString() ?? '',
                email: record.payload['email']?.toString() ?? '',
              ));
      return [...values, ...partyEmployees]
          .where((item) => query.isEmpty || item.name.contains(query))
          .toList(growable: false);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> organization(String company) async {
    final scope = await _scope(company);
    final id = '${scope.prefix}hr-organization:${Uri.encodeComponent(company)}';
    try {
      final values = await remote.organization(company);
      scope.check();
      if (scope.cacheable) {
        await local.save(
          id: id,
          entityType: '${scope.prefix}hr_organization:$company',
          payload: {'items': values},
          status: LocalSyncStatus.synced,
        );
      }
      scope.check();
      return values;
    } catch (error) {
      if (!isRetryableOfflineFailure(error) || !scope.offline) rethrow;
      final cached = await local.get(id);
      scope.check();
      return (cached?.payload['items'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
    }
  }

  @override
  Future<List<WorkReport>> reports() async {
    final scope = await _scope();
    try {
      final values = await remote.reports();
      scope.check();
      for (final value in values) {
        await _saveReport(value, LocalSyncStatus.synced, scope);
      }
      return _mergeReports(values, await _localReports(scope));
    } catch (error) {
      if (!isRetryableOfflineFailure(error) || !scope.offline) rethrow;
      return _localReports(scope);
    }
  }

  @override
  Future<WorkReportBatch> reportsForOffice(String company,
      {required int start, required int length}) async {
    final scope = await _scope(company);
    final source = remote;
    try {
      final WorkReportBatch page;
      if (source is ScopedWorkReportRepository) {
        page = await source.reportsForOffice(company, start: start, length: length);
      } else {
        final items = await source.reports();
        page = WorkReportBatch(items.skip(start).take(length).toList(),
          hasMore: items.length > start + length);
      }
      scope.check();
      for (final value in page.items) {
        // The freshly fetched status is authoritative but cannot erase
        // unsent local work or known activity details with a summary.
        await _saveReport(value, LocalSyncStatus.synced, scope, preservePending: true);
      }
      scope.check();
      if (start != 0 || !scope.cacheable) return page;
      final cached = await local.list(entityType: '${scope.prefix}hr_work_report');
      scope.check();
      final localDrafts = cached.where((row) => row.status != LocalSyncStatus.synced)
          .map((row) => WorkReport.fromJson(row.payload))
          .where((report) => report.id.startsWith('local-'));
      return WorkReportBatch([...localDrafts, ...page.items], hasMore: page.hasMore);
    } catch (error) {
      if (!isRetryableOfflineFailure(error) || !scope.offline) rethrow;
      final cached = (await _localReports(scope)).toList();
      cached.sort((a, b) {
        final date = b.date.compareTo(a.date);
        return date == 0 ? b.id.compareTo(a.id) : date;
      });
      return WorkReportBatch(cached.skip(start).take(length).toList(),
        hasMore: cached.length > start + length, cached: true);
    }
  }

  @override
  Future<WorkReport> saveReport(WorkReport report) => _saveScopedReport(report);

  @override
  Future<WorkReport> saveReportForOffice(String company, WorkReport report) =>
      _saveScopedReport(report, company: company);

  Future<WorkReport> _saveScopedReport(WorkReport report, {String? company}) async {
    final scope = await _scope(company);
    try {
      final source = remote;
      final saved = company != null && source is ScopedWorkReportRepository
          ? await source.saveReportForOffice(company, report) : await source.saveReport(report);
      scope.check();
      await _saveReport(saved, LocalSyncStatus.synced, scope);
      scope.check();
      return saved;
    } catch (error) {
      if (!isRetryableOfflineFailure(error) || !scope.offline) rethrow;
      final localValue = report.id.isEmpty
          ? WorkReport(
              id: 'local-${DateTime.now().microsecondsSinceEpoch}',
              date: report.date,
              status: report.status,
              activities: report.activities,
              totalMinutes: report.activities
                  .fold(0, (sum, item) => sum + item.durationMinutes),
              managerComment: report.managerComment)
          : report;
      await _saveReport(localValue, LocalSyncStatus.pendingSync, scope);
      if (scope.prefix.isNotEmpty) rethrow;
      return localValue;
    }
  }

  Future<void> _saveReport(WorkReport value, LocalSyncStatus status, _HrCacheScope scope,
      {bool preservePending = false}) async {
    scope.check();
    if (!scope.cacheable) return;
    final id = '${scope.prefix}hr-report:${value.id}';
    var payload = {...value.toJson(), 'total_minutes': value.totalMinutes,
      'manager_comment': value.managerComment};
    if (preservePending) {
      final existing = await local.get(id);
      scope.check();
      if (existing != null && existing.status != LocalSyncStatus.synced) return;
      if (existing != null && value.activities.isEmpty &&
          existing.payload['status'] == value.status) {
        final activities = existing.payload['activities'];
        if (activities is List && activities.isNotEmpty) {
          payload = {...payload, 'activities': activities};
        }
      }
    }
    await local.save(id: id, entityType: '${scope.prefix}hr_work_report',
          payload: payload, status: status);
  }

  Future<List<WorkReport>> _localReports(_HrCacheScope scope) async {
    if (!scope.cacheable) return const [];
    final rows = await local.list(entityType: '${scope.prefix}hr_work_report');
    scope.check();
    return rows
          .map((e) => WorkReport.fromJson(e.payload))
          .toList();
  }

  Map<String, dynamic> _employeeCache(HrEmployee value, _HrCacheScope scope) =>
      value.toJson()..removeWhere((key, _) => scope.prefix.isNotEmpty &&
          const {'cell_number', 'personal_email', 'user_id'}.contains(key));
  List<WorkReport> _mergeReports(
          List<WorkReport> remoteValues, List<WorkReport> localValues) =>
      <String, WorkReport>{
        for (final e in remoteValues) e.id: e,
        for (final e in localValues) e.id: e
      }.values.toList();

  @override
  Future<List<HrCommunication>> communications({String box = 'inbox'}) =>
      remote.communications(box: box);

  @override
  Future<HrCommunication> sendCommunication(HrCommunication value) =>
      remote.sendCommunication(value);
  @override
  Future<List<Map<String, dynamic>>> notifications() => remote.notifications();

  Map<String, dynamic> _dashboardToJson(HrDashboard value, _HrCacheScope scope) => {
        'employee': _employeeCache(value.employee, scope),
        'pending_tasks': value.pendingTasks,
        'today_report': value.todayReportStatus == null
            ? null
            : {'status': value.todayReportStatus},
        'manager_access': value.managerAccess,
        'access': value.access,
        'office_roles': value.officeRoles,
        'employment_state': value.employmentState,
      };
}
