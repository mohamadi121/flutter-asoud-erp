import '../../helpers/authorized_test_client.dart';
import 'dart:async';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:asoud_erp/features/hr/data/hr_onboarding_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_record.dart';
import 'package:asoud_erp/features/hr/presentation/cubit/personnel_cubit.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import '../../helpers/fake_local_record_store.dart';

class _Client extends Mock implements FrappeApiClient {}

class _Repository extends Mock implements PersonnelRepository {}

void main() {
  test('registration refresh waits for a running read and fetches the latest list', () async {
    final repository = _Repository();
    final old = Completer<Map<String, dynamic>>();
    var reads = 0;
    when(() => repository.list('office')).thenAnswer((_) async {
      reads++;
      return reads == 1 ? await old.future : {
        'rows': [{'id': 'EMP-2'}], 'can_edit': true,
      };
    });
    final cubit = PersonnelCubit(repository, 'office');
    addTearDown(cubit.close);
    final loading = cubit.load();
    final refreshed = cubit.refreshAfterRegistration();
    expect(reads, 1);
    old.complete({'rows': [{'id': 'EMP-1'}], 'can_edit': true});
    await loading;
    await refreshed;
    expect(reads, 2);
    expect(cubit.state.rows.single['id'], 'EMP-2');
  });

  test('employment-only registration keeps person, profile and employee ids separate', () async {
    final client = _Client();
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((call) async {
      expect(call.positionalArguments.single,
          'asoud_erp.api.v1.hr_onboarding.register_personnel');
      expect(call.namedArguments[#data], {
        'company': 'office', 'first_name': 'علی', 'last_name': 'احمدی',
        'account_mode': 'none', 'profile_id': 'P1', 'new_employment': true,
        'identity_request_id': 'registration-001',
      });
      return {
        'message': {'ok': true, 'data': {
          'person': 'P1', 'employee': 'EMP-2', 'user': null,
          'company': 'office', 'profile_id': 'P1', 'person_id': 'IDENTITY-1',
          'employee_id': 'EMP-2', 'user_id': null, 'company_id': 'office',
          'shared_person_code': '0001', 'branch_id': null,
          'reused_person': true, 'account_created': false, 'roles': [],
          'activation': null,
        }},
      };
    });
    final result = await HrOnboardingRepository(client).register(
        company: 'office', firstName: 'علی', lastName: 'احمدی',
        accountMode: 'none', profileId: 'P1', newEmployment: true,
        identityRequestId: 'registration-001');
    expect(result.profileId, 'P1');
    expect(result.personId, 'IDENTITY-1');
    expect(result.employee, 'EMP-2');
    expect(result.sharedPersonCode, '0001');
    expect(result.user, isNull);
  });

  test('account linking uses the Employee id and the existing User id', () async {
    final client = _Client();
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((call) async {
      expect(call.positionalArguments.single,
          'asoud_erp.api.v1.hr_onboarding.manage_personnel_account');
      expect(call.namedArguments[#data], {
        'company': 'office', 'employee_id': 'EMP-2',
        'account_mode': 'link', 'user_id': 'worker@example.test',
      });
      return {
        'message': {'ok': true, 'data': {
          'person': null, 'employee': 'EMP-2', 'user': 'worker@example.test',
          'company': 'office', 'profile_id': null, 'person_id': null,
          'employee_id': 'EMP-2', 'user_id': 'worker@example.test',
          'company_id': 'office', 'branch_id': null, 'shared_person_code': null,
          'account_created': false, 'activation': {'method': null},
        }},
      };
    });
    final result = await HrOnboardingRepository(client).manageAccount(
        company: 'office', employeeId: 'EMP-2', accountMode: 'link',
        userId: 'worker@example.test');
    expect(result.profileId, isNull);
    expect(result.employee, 'EMP-2');
    expect(result.user, 'worker@example.test');
    expect(result.accountCreated, isFalse);
  });

  test('employment settings preserve the revision and request id on retry', () async {
    final client = _Client();
    final writes = <Map<String, dynamic>>[];
    var reads = 0;
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((call) async {
      final method = call.positionalArguments.single as String;
      final data = call.namedArguments[#data] as Map<String, dynamic>;
      if (method.endsWith('get_personnel')) {
        expect(data, {'name': 'EMP-2'});
        reads++;
      } else {
        writes.add(data);
        if (writes.length == 1) {
          throw const ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
        }
      }
      return {
        'message': {'ok': true, 'data': {
          'employee_id': 'EMP-2', 'company_id': 'office', 'revision': 'REV-01',
        }},
      };
    });
    final repository = HrOnboardingRepository(client);
    Future<void> save() => repository.updateEmploymentSettings(
        company: 'office', employeeId: 'EMP-2', branchId: 'BR-001',
        employmentType: 'Full-time', requestId: 'settings-001');
    await expectLater(save(), throwsA(isA<ApiException>()));
    await save();
    expect(reads, 1);
    expect(writes, [
      {
        'name': 'EMP-2', 'revision': 'REV-01', 'request_id': 'settings-001',
        'values': {'branch': 'BR-001', 'employment_type': 'Full-time'},
      },
      {
        'name': 'EMP-2', 'revision': 'REV-01', 'request_id': 'settings-001',
        'values': {'branch': 'BR-001', 'employment_type': 'Full-time'},
      },
    ]);
  });

  test('personnel pages share one load and cache only a complete list', () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    when(() => client.authenticationChanges).thenAnswer((_) => const Stream.empty());
    when(() => client.getCurrentUser()).thenAnswer((_) async =>
        const FrappeUserContext(
            userId: 'hr', fullName: 'HR', roles: ['HR Manager']));
    final offsets = <String?>[];
    var changed = false;
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((call) async {
      final data = call.namedArguments[#data] as Map;
      final after = data['after'] as String?;
      offsets.add(after);
      if (changed && after != null) throw TimeoutException('offline');
      return {
        'message': {
          'data': {
            'rows': [
              if (after == null) {'id': 'P1', 'changed': changed}
              else {'id': 'EMP-2', 'employee_id': 'EMP-2', 'changed': changed},
            ],
            'can_edit': true,
            'next_cursor': after == null ? 'employee:001:opaque' : null,
          },
        },
      };
    });
    final repo = PersonnelRepository(client, local: FakeLocalRecordStore());
    addTearDown(repo.dispose);
    final first = repo.list('office');
    expect(identical(repo.list('office'), first), isTrue);
    final result = await first;
    expect(offsets, [null, 'employee:001:opaque']);
    expect((result['rows'] as List).map((row) => row['id']), ['P1', 'EMP-2']);
    changed = true;
    final cached = await repo.list('office');
    expect(cached['offline'], isTrue);
    expect(cached['rows'], result['rows']);
  });

  test(
      'financial values stay out of shared party cache including legacy entries',
      () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    when(() => client.authenticationChanges)
        .thenAnswer((_) => const Stream.empty());
    when(() => client.getCurrentUser()).thenAnswer((_) async =>
        const FrappeUserContext(
            userId: 'hr', fullName: 'HR', roles: ['HR Manager']));
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((call) async {
      if ((call.positionalArguments.first as String)
          .endsWith('list_personnel')) {
        return {
          'message': {
            'data': {'rows': [], 'can_edit': true}
          }
        };
      }
      return {
        'message': {
          'data': {
            'profile': {
              'id': 'P1',
              'company': 'office',
              'base_salary': 456,
              'display_name': 'Updated'
            },
            'can_edit': true,
            'records': [],
            'revision': '2'
          }
        }
      };
    });
    final store = FakeLocalRecordStore();
    await store.save(id: 'party:P1', entityType: 'party_profile', payload: {
      'company': 'office',
      'base_salary': 123,
      'display_name': 'Before'
    });
    final repo = PersonnelRepository(client, local: store);
    addTearDown(repo.dispose);
    await repo.list('office');
    await repo.update('P1', {'base_salary': 456}, '1');
    final shared = (await store.get('party:P1'))!.payload;
    expect(shared.containsKey('base_salary'), false);
    expect(shared['display_name'], 'Updated');
  });

  test(
      'local import requires explicit binding, survives repository reopen and cannot be remapped',
      () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    when(() => client.authenticationChanges)
        .thenAnswer((_) => const Stream.empty());
    when(() => client.getCurrentUser()).thenAnswer((_) async =>
        const FrappeUserContext(
            userId: 'hr', fullName: 'HR', roles: ['HR Manager']));
    final store = FakeLocalRecordStore();
    await store
        .save(id: 'party:LOCAL-1', entityType: 'party_profile', payload: {
      'id': 'LOCAL-1',
      'company': 'office',
      'roles': ['employee'],
      'display_name': 'علی',
    });
    await store.save(
        id: 'local-record-1',
        entityType: 'personnel_demo_record',
        payload: {
          'party': 'LOCAL-1',
          'content': {
            'kind': 'evaluation',
            'title': 'ارزیابی',
            'date': '2026-09-08',
            'score': 80
          },
        });
    final sent = <String>[];
    var online = false;
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((invocation) async {
      final method = invocation.positionalArguments.first as String;
      final data = invocation.namedArguments[#data] as Map;
      if (method.endsWith('get_personnel')) {
        return {
          'message': {
            'data': {
              'profile': {'id': data['name'], 'company': 'office'},
              'can_edit': true,
              'records': [],
              'revision': '1',
            }
          }
        };
      }
      if (!online) {
        throw const ApiException(
            kind: ApiFailureKind.network, message: 'offline');
      }
      sent.add('${data['request_id']}');
      expect(data['name'], 'REMOTE-1');
      return {
        'message': {
          'data': {'id': 'record-remote'}
        }
      };
    });
    final repo = PersonnelRepository(client, local: store);
    await repo.synchronize('office');
    expect(await repo.localImportCandidates(), hasLength(1));
    await repo.importLocalRecords('LOCAL-1', 'REMOTE-1');
    expect((await store.list(entityType: 'personnel_outbox')).single.status,
        LocalSyncStatus.pendingSync);
    repo.dispose();
    final reopened = PersonnelRepository(client, local: store);
    addTearDown(reopened.dispose);
    online = true;
    await reopened.synchronize('office');
    await reopened.importLocalRecords('LOCAL-1', 'REMOTE-1');
    expect(sent, hasLength(1));
    expect(await store.get('local-record-1'), isNotNull);
    await expectLater(
        reopened.importLocalRecords('LOCAL-1', 'REMOTE-2'), throwsStateError);
  });
  test(
      'authenticated offline edits persist, replay once and deny forbidden cache reads',
      () async {
    final client = _Client();
    final sessions = StreamController<bool>.broadcast(sync: true);
    addTearDown(sessions.close);
    when(() => client.authenticationChanges).thenAnswer((_) => sessions.stream);
    when(() => client.isAuthenticated).thenReturn(true);
    when(() => client.getCurrentUser()).thenAnswer((_) async =>
        const FrappeUserContext(
            userId: 'hr@example.com', fullName: 'HR', roles: ['HR Manager']));
    final store = FakeLocalRecordStore();
    final repo = PersonnelRepository(client, local: store);
    addTearDown(repo.dispose);
    Object? failure;
    int writes = 0;
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((invocation) async {
      if (failure != null) throw failure;
      final method = invocation.positionalArguments.first as String;
      if (method.endsWith('list_personnel')) {
        return {
          'message': {
            'data': {'rows': [], 'can_edit': true}
          }
        };
      }
      if (method.endsWith('update_personnel')) writes++;
      return {
        'message': {
          'data': {
            'profile': {'id': 'P1', 'display_name': 'قبل'},
            'records': [],
            'revision': '1',
            'can_edit': true
          }
        }
      };
    });
    await repo.list('office');
    await repo.detail('P1');
    failure =
        const ApiException(kind: ApiFailureKind.network, message: 'offline');
    final saved = await repo.update('P1', {'display_name': 'بعد'}, '1');
    expect(saved['pending_sync'], true);
    expect((await repo.detail('P1'))['profile']['display_name'], 'بعد');
    expect((await store.list(entityType: 'personnel_outbox')).single.status,
        LocalSyncStatus.pendingSync);
    await expectLater(
        repo.update('P1', {'display_name': 'سوم'}, '1'), throwsStateError);
    failure =
        const ApiException(kind: ApiFailureKind.forbidden, message: 'denied');
    await expectLater(repo.detail('P1'), throwsA(isA<ApiException>()));
    failure = null;
    await repo.syncPending();
    await repo.syncPending();
    expect(writes, 1);
    expect((await store.list(entityType: 'personnel_outbox')).single.status,
        LocalSyncStatus.synced);
  });

  test('offline cache never crosses authenticated users or logout boundaries',
      () async {
    final client = _Client();
    final sessions = StreamController<bool>.broadcast(sync: true);
    addTearDown(sessions.close);
    when(() => client.authenticationChanges).thenAnswer((_) => sessions.stream);
    when(() => client.isAuthenticated).thenReturn(true);
    var user = 'first';
    when(() => client.getCurrentUser()).thenAnswer((_) async =>
        FrappeUserContext(
            userId: user, fullName: user, roles: const ['Employee']));
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {
              'message': {
                'data': {'rows': [], 'can_edit': false}
              }
            });
    final repo = PersonnelRepository(client, local: FakeLocalRecordStore());
    addTearDown(repo.dispose);
    await repo.list('office');
    user = 'second';
    sessions.add(false);
    when(() => client.callMethod(any(), data: any(named: 'data'))).thenThrow(
        const ApiException(kind: ApiFailureKind.network, message: 'offline'));
    await expectLater(repo.list('office'), throwsA(isA<ApiException>()));
    sessions.add(false);
    when(() => client.getCurrentUser()).thenThrow(
        const ApiException(kind: ApiFailureKind.network, message: 'offline'));
    await expectLater(repo.list('office'), throwsA(isA<ApiException>()));
  });
  testWidgets('employee detail is read only and excludes financial fields',
      (tester) async {
    final repo = _Repository();
    when(() => repo.detail('self')).thenAnswer((_) async => {
          'profile': {
            'id': 'self',
            'display_name': 'علی',
            'job_title': 'کارشناس',
            'department': 'فروش',
            'bank_name': 'secret-bank',
            'iban': 'secret-iban'
          },
          'records': [],
          'revision': '1',
          'can_edit': false,
        });
    await tester.pumpWidget(
        MaterialApp(home: PersonnelDetailPage(id: 'self', repository: repo)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اطلاعات پرسنلی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اطلاعات فردی'));
    await tester.pumpAndSettle();
    expect(find.text('ویرایش'), findsNothing);
    expect(find.text('secret-bank'), findsNothing);
    expect(find.text('secret-iban'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('ویرایش اطلاعات'), findsNothing);
    expect(find.text('نام و نام خانوادگی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('filter combines query department and status with name and id ordering', () {
    const state = PersonnelState(rows: [
      {
        'id': 'match',
        'display_name': 'علی',
        'department': 'فروش',
        'job_title': 'کارشناس',
        'disabled': false
      },
      {
        'id': 'department-mismatch',
        'display_name': 'علی',
        'department': 'مالی',
        'job_title': 'حسابدار',
        'disabled': false
      },
      {
        'id': 'query-mismatch',
        'display_name': 'رضا',
        'department': 'فروش',
        'disabled': false
      },
      {
        'id': 'status-mismatch',
        'display_name': 'علی',
        'department': 'فروش',
        'disabled': true
      },
    ], query: 'علی', department: 'فروش', status: 'active');
    expect(state.visible.length, 1);
    expect(state.visible.map((row) => row['id']), ['match']);
    List<dynamic> matching(
            {String query = 'علی',
            String department = 'فروش',
            String status = 'active'}) =>
        PersonnelState(
                rows: state.rows,
                query: query,
                department: department,
                status: status)
            .visible
            .map((row) => row['id'])
            .toList();
    expect(matching(query: ''), ['query-mismatch', 'match']);
    expect(matching(query: 'رضا'), ['query-mismatch']);
    expect(matching(department: ''), ['department-mismatch', 'match']);
    expect(matching(department: 'مالی'), ['department-mismatch']);
    expect(matching(status: 'all'), ['match', 'status-mismatch']);
    expect(matching(status: 'inactive'), ['status-mismatch']);
  });
  test('record validation rejects impossible dates and attendance times', () {
    expect(
        () => validatePersonnelRecord({
              'kind': 'attendance',
              'title': 'کار',
              'date': '2026-09-08',
              'start': '16:00',
              'end': '08:00'
            }),
        throwsFormatException);
    expect(
        () => validatePersonnelRecord(
            {'kind': 'history', 'title': 'کار', 'date': '2026-02-31'}),
        throwsFormatException);
    expect(
        () => validatePersonnelRecord({
              'kind': 'evaluation',
              'title': 'ارزیابی',
              'date': '2026-09-08',
              'score': 80
            }),
        returnsNormally);
  });
  test('the offered record kinds are exactly the ones the server accepts', () {
    expect(
        personnelRecordKindLabels.keys.toSet(), personnelRecordKinds.toSet());
    for (final kind in personnelRecordKinds) {
      expect(personnelRecordKindLabel(kind), isNotEmpty);
      expect(personnelRecordKindLabel('$kind '), '$kind ');
    }
    expect(
        () => validatePersonnelRecord(
            {'kind': 'education', 'title': 'کار', 'date': '2026-02-01'}),
        throwsFormatException,
        reason: 'education is a document category, not a record kind');
  });
  test(
      'local demo uses shared party record but does not expose remote or financial data',
      () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(false);
    final store = FakeLocalRecordStore();
    for (final id in ['LOCAL-1', 'REMOTE-1']) {
      await store.save(id: 'party:$id', entityType: 'party_profile', payload: {
        'id': id,
        'company': 'office',
        'roles': ['employee'],
        'display_name': 'علی',
        'bank_name': 'private',
      });
    }
    final repo = PersonnelRepository(client, local: store);
    final list = await repo.list('office');
    expect((list['rows'] as List).length, 1);
    expect((list['rows'] as List).single.containsKey('bank_name'), isFalse);
    final detail = await repo.detail('LOCAL-1');
    await repo.update(
        'LOCAL-1', {'display_name': 'علی جدید'}, '${detail['revision']}');
    expect((await store.get('party:LOCAL-1'))!.payload['display_name'],
        'علی جدید');
    expect((await store.get('party:LOCAL-1'))!.payload['bank_name'], 'private');
    await repo.add(
        'LOCAL-1',
        {
          'kind': 'evaluation',
          'title': 'ارزیابی',
          'date': '2026-09-08',
          'score': 90
        },
        'unique-request');
    await repo.add(
        'LOCAL-1',
        {
          'score': 90,
          'date': '2026-09-08',
          'title': 'ارزیابی',
          'kind': 'evaluation'
        },
        'unique-request');
    await expectLater(
        repo.add(
            'LOCAL-1',
            {
              'score': 80,
              'date': '2026-09-08',
              'title': 'ارزیابی',
              'kind': 'evaluation'
            },
            'unique-request'),
        throwsStateError);
    final reopened = PersonnelRepository(client, local: store);
    await reopened.list('office');
    expect(((await reopened.detail('LOCAL-1'))['records'] as List).length, 2);
    await expectLater(reopened.detail('REMOTE-1'), throwsStateError);
  });
  testWidgets('personnel list search and inactive filter work on mobile',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repository();
    when(() => repo.departments('office')).thenAnswer((_) async => {
      'Sales - TST': 'فروش', 'مالی': 'مالی',
    });
    when(() => repo.localDemo).thenReturn(false);
    when(() => repo.list('office')).thenAnswer((_) async => {
          'can_edit': true,
          'rows': [
            {
              'id': 'a',
              'display_name': 'علی',
              'job_title': 'کارشناس',
              'department': 'Sales - TST',
              'department_label': 'فروش',
              'disabled': false
            },
            {
              'id': 'b',
              'display_name': 'رضا',
              'job_title': 'حسابدار',
              'department': 'مالی',
              'disabled': true
            },
          ]
        });
    await tester.pumpWidget(
        MaterialApp(home: PersonnelPage(company: 'office', repository: repo)));
    await tester.pumpAndSettle();
    expect(find.text('پرسنل'), findsOneWidget);
    await tester.tap(find.byTooltip('فیلتر وضعیت'));
    await tester.pumpAndSettle();
    expect(find.text('فیلتر وضعیت پرونده'), findsOneWidget);
    expect(find.text('همه واحدها'), findsNothing);
    await tester.tap(find.text('همه').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'واحد سازمانی'));
    await tester.pumpAndSettle();
    expect(find.text('همه واحدها'), findsOneWidget);
    expect(find.text('Sales - TST'), findsNothing);
    await tester.tap(find.text('فروش').last);
    await tester.pumpAndSettle();
    expect(find.text('رضا'), findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, 'فروش'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('همه واحدها'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'غیرفعال (۱)'));
    await tester.pumpAndSettle();
    expect(find.text('علی'), findsNothing);
    expect(find.text('رضا'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ناشناخته');
    await tester.pumpAndSettle();
    expect(find.text('پرسنلی با این مشخصات وجود ندارد.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('name-only personnel opens the existing editable file after re-entry',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repository();
    final person = <String, dynamic>{
      'id': 'party-1',
      'company': 'office',
      'display_name': 'سارا نمونه',
      'employee_code': 'party-1',
      'needs_employee_details': true,
      'disabled': false,
    };
    when(() => repo.localDemo).thenReturn(false);
    when(() => repo.list('office')).thenAnswer((_) async => {
          'can_edit': true,
          'rows': [person],
        });
    when(() => repo.detail('party-1')).thenAnswer((_) async => {
          'profile': person,
          'records': <Map<String, dynamic>>[],
          'revision': '1',
          'can_edit': true,
          'can_complete_employment': true,
        });
    when(() => repo.profileOptions('party-1')).thenAnswer((_) async => {});
    final client = _Client();
    when(() => repo.client).thenReturn(client);
    when(() => client.callAsoudMethod('asoud_erp.api.v1.party.get_geo_options'))
        .thenAnswer((_) async => {'provinces': <Map<String, dynamic>>[]});

    await tester.pumpWidget(
        withAuthorizedTestUser(MaterialApp(home: PersonnelPage(company: 'office', repository: repo))));
    await tester.pumpAndSettle();
    expect(find.byTooltip('افزودن پرسنل'), findsOneWidget);

    for (var visit = 0; visit < 2; visit++) {
      await tester.tap(find.text('سارا نمونه'));
      await tester.pumpAndSettle();
      expect(find.text('پرونده پرسنلی'), findsOneWidget);
      expect(find.text('همکاری ثبت نشده'), findsOneWidget);
      expect(find.text('party-1'), findsNothing);
      for (final tab in ['نمای کلی', 'اطلاعات پرسنلی', 'سوابق', 'مدارک']) {
        expect(find.text(tab), findsWidgets);
      }
      final completion = find.text('تکمیل اطلاعات استخدام');
      await tester.scrollUntilVisible(completion, 250);
      expect(completion, findsOneWidget);
      expect(find.textContaining('نیازمند تکمیل:'), findsOneWidget);
      await tester.tap(find.byTooltip('بازگشت'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('سارا نمونه'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'ویرایش اطلاعات'), findsNothing);
    await tester.tap(find.text('اطلاعات پرسنلی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اطلاعات فردی'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('ویرایش اطلاعات فردی'));
    await tester.pumpAndSettle();
    expect(find.text('ویرایش اطلاعات فردی'), findsOneWidget);
    expect(find.text('سارا'), findsOneWidget);
    expect(find.text('نمونه'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
