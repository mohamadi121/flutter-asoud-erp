import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/workflows/data/repositories/frappe_workflow_task_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockClient extends Mock implements FrappeClient {}

Map<String, dynamic> _row(String name) => {
      'name': name,
      'workflow_instance': 'WFI-1',
      'workflow_stage': 'S-1',
      'task_title': 'بررسی',
      'status': 'Open',
    };

void main() {
  late _MockClient client;
  setUp(() => client = _MockClient());

  test('getMyTasks passes the active office as company', () async {
    when(() => client.callAsoudMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {'items': [_row('T-1')], 'next_cursor': null});
    final repo = FrappeWorkflowTaskRepository(client);
    await repo.getMyTasks(company: 'شرکت الف');
    verify(() => client.callAsoudMethod(
            'asoud_erp.api.v1.workflow_runtime.list_my_workflow_tasks',
            data: {
              'status': 'Open', 'cartable_counts': true,
              'company': 'شرکت الف',
              'start': '0',
              'paged': true,
            })).called(1);
  });

  test('getMyTasks passes all_offices=1 and omits company', () async {
    when(() => client.callAsoudMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {'items': [_row('T-1')], 'next_cursor': null});
    final repo = FrappeWorkflowTaskRepository(client);
    await repo.getMyTasks(allOffices: true);
    verify(() => client.callAsoudMethod(
            'asoud_erp.api.v1.workflow_runtime.list_my_workflow_tasks',
            data: {
              'status': 'Open', 'cartable_counts': true,
              'all_offices': 1,
              'start': '0',
              'paged': true,
            })).called(1);
  });

  test('getMyTasks with no scope sends neither company nor all_offices',
      () async {
    when(() => client.callAsoudMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {'items': [_row('T-1')], 'next_cursor': null});
    final repo = FrappeWorkflowTaskRepository(client);
    await repo.getMyTasks();
    verify(() => client.callAsoudMethod(
            'asoud_erp.api.v1.workflow_runtime.list_my_workflow_tasks',
            data: {'status': 'Open', 'cartable_counts': true, 'start': '0', 'paged': true})).called(1);
  });

  test('getMyTaskCount reads meta.total from one paged call', () async {
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {
              'message': {
                'ok': true,
                'data': {'items': [_row('T-1')], 'next_cursor': null},
                'meta': {'api_version': 'v1', 'total': 7},
              },
            });
    final repo = FrappeWorkflowTaskRepository(client);
    final count = await repo.getMyTaskCount(company: 'شرکت الف');
    expect(count, 7);
    verify(() => client.callMethod(
            'asoud_erp.api.v1.workflow_runtime.list_my_workflow_tasks',
            data: {
              'status': 'Open',
              'start': 0,
              'paged': true,
              'company': 'شرکت الف',
            })).called(1);
  });

  test('getMyTaskCount covers every office with all_offices=1', () async {
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {
              'message': {
                'ok': true,
                'data': {'items': const [], 'next_cursor': null},
                'meta': {'api_version': 'v1', 'total': 3},
              },
            });
    final repo = FrappeWorkflowTaskRepository(client);
    final count = await repo.getMyTaskCount(allOffices: true);
    expect(count, 3);
    verify(() => client.callMethod(
            'asoud_erp.api.v1.workflow_runtime.list_my_workflow_tasks',
            data: {
              'status': 'Open',
              'start': 0,
              'paged': true,
              'all_offices': 1,
            })).called(1);
  });
}
