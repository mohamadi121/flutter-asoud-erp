import 'dart:async';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:asoud_erp/features/hr/data/frappe_hr_repository.dart';
import 'package:asoud_erp/features/hr/data/server_first_hr_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_models.dart';
import 'package:asoud_erp/features/hr/domain/hr_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_local_record_store.dart';

class _FrappeClient extends Mock implements FrappeClient {}

void main() {
  test('the own-profile read refuses an Employee from the previous office',
      () async {
    final client = _FrappeClient();
    when(() => client.queueOffice).thenReturn('new-office');
    when(() => client.callAsoudMethod('asoud_erp.api.v1.hr.get_my_profile', data: null))
        .thenAnswer((_) async => {
              'id': 'EMP-01', 'name': 'کارمند', 'company': 'previous-office',
            });
    final repository = FrappeHrRepository(client);
    await expectLater(repository.myProfile(), throwsA(isA<ApiException>().having(
        (error) => error.kind, 'kind', ApiFailureKind.forbidden)));
    when(() => client.queueOffice).thenReturn('previous-office');
    expect((await repository.myProfile()).id, 'EMP-01');
  });

  test('داشبورد HR بدون سرور به حالت خالی قابل استفاده برمی‌گردد', () async {
    final repository = ServerFirstHrRepository(_OfflineHrRepository(),
        local: FakeLocalRecordStore());

    final dashboard = await repository.dashboard('دفتر');

    expect(dashboard.employee.id, isEmpty);
    expect(dashboard.employee.company, 'دفتر');
  });

  test('داشبورد HR در انتظار سرور گیر نمی‌کند و محلی باز می‌شود', () async {
    final repository = ServerFirstHrRepository(
      _HangingHrRepository(),
      local: FakeLocalRecordStore(),
      dashboardTimeout: const Duration(milliseconds: 10),
    );

    final dashboard = await repository.dashboard('دفتر');

    expect(dashboard.employee.id, isEmpty);
    expect(dashboard.employee.company, 'دفتر');
  });

  test('پرسنل ثبت‌شده محلی در فهرست HR دیده می‌شود', () async {
    final local = FakeLocalRecordStore();
    await local.save(
      id: 'party:local-1',
      entityType: 'party_profile',
      payload: const {
        'id': 'local-1',
        'display_name': 'پرسنل محلی',
        'company': 'دفتر',
        'roles': ['employee'],
        'department': 'مالی',
      },
      status: LocalSyncStatus.pendingSync,
    );
    final repository =
        ServerFirstHrRepository(_OfflineHrRepository(), local: local);

    final team = await repository.team();

    expect(team.single.name, 'پرسنل محلی');
    expect(team.single.department, 'مالی');
  });

  test('پیش‌نویس گزارش کار در قطع اتصال روی گوشی باقی می‌ماند', () async {
    final local = FakeLocalRecordStore();
    final repository =
        ServerFirstHrRepository(_OfflineHrRepository(), local: local);
    final report = WorkReport(
        date: DateTime(2026, 8, 13),
        activities: const [WorkActivity(title: 'تحلیل', durationMinutes: 60)]);

    final saved = await repository.saveReport(report);
    final restored = await repository.reports();

    expect(saved.id, startsWith('local-'));
    expect(restored.single.activities.single.title, 'تحلیل');
    expect(local.records.values.single.status, LocalSyncStatus.pendingSync);
  });

  test('مکاتبه و اعلان از کش قدیمی راه دسترسی ندارند', () async {
    final local = FakeLocalRecordStore();
    final repository =
        ServerFirstHrRepository(_OfflineHrRepository(), local: local);
    const communication = HrCommunication(
        subject: 'درخواست',
        content: 'متن',
        recipients: ['manager@example.com']);

    await local.save(id: 'old', entityType: 'hr_communication',
        payload: communication.toJson(), status: LocalSyncStatus.synced);
    await expectLater(repository.sendCommunication(communication),
        throwsA(isA<ApiException>()));
    await expectLater(repository.communications(), throwsA(isA<ApiException>()));
    await expectLater(repository.notifications(), throwsA(isA<ApiException>()));
    expect(local.records.keys, ['old']); // No migration or new stored payload.
  });
}

class _OfflineHrRepository implements HrRepository {
  Never get offline => throw const ApiException(
      kind: ApiFailureKind.network, message: 'offline');
  @override
  Future<HrDashboard> dashboard(String company) async => offline;
  @override
  Future<HrEmployee> myProfile() async => offline;
  @override
  Future<List<HrEmployee>> team({String query = ''}) async => offline;
  @override
  Future<List<Map<String, dynamic>>> organization(String company) async =>
      offline;
  @override
  Future<List<WorkReport>> reports() async => offline;
  @override
  Future<WorkReport> saveReport(WorkReport report) async => offline;
  @override
  Future<List<HrCommunication>> communications({String box = 'inbox'}) async =>
      offline;
  @override
  Future<HrCommunication> sendCommunication(
          HrCommunication communication) async =>
      offline;
  @override
  Future<List<Map<String, dynamic>>> notifications() async => offline;
}

class _HangingHrRepository extends _OfflineHrRepository {
  @override
  Future<HrDashboard> dashboard(String company) =>
      Completer<HrDashboard>().future;
}
