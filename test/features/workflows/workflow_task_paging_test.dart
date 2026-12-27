import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/workflows/data/repositories/frappe_workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/data/repositories/preview_workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
  });

  test('search scope and server totals survive cursor transport', () async {
    final requests = <Map<String, dynamic>>[];
    when(() => client.callAsoudMethod(any(), data: any(named: 'data'))).thenAnswer((inv) async {
      requests.add(inv.namedArguments[#data] as Map<String, dynamic>);
      return {'items': [_row('T-1')], 'next_cursor': null, 'total': 501,
        'cartable_counts': {'open': 900, 'action': 700, 'overdue': 20}};
    });
    final repo = FrappeWorkflowTaskRepository(client);
    final page = await repo.getTasksPage(company: 'A', query: 'needle', cartableCounts: true,
        documentType: 'Purchase Order', sortOrder: 'priority');
    expect(page.total, 501);
    expect(page.counts?['open'], 900);
    expect(requests.single['company'], 'A');
    expect(requests.single['query'], 'needle');
    expect(requests.single['cartable_counts'], isTrue);
    expect(requests.single['document_type'], 'Purchase Order');
    expect(requests.single['sort_order'], 'priority');
    await repo.getInstancesPage(company: 'B', query: 'sent',
        documentType: '__no_document__', sortOrder: 'oldest');
    expect(requests.last['company'], 'B');
    expect(requests.last['query'], 'sent');
    expect(requests.last['document_type'], '__no_document__');
    expect(requests.last['sort_order'], 'oldest');
  });

  test('old server list response is accepted and marked partial', () async {
    when(() => client.callAsoudMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => [_row('T-1'), _row('T-2')]);
    final repo = FrappeWorkflowTaskRepository(client);
    final tasks = await repo.getMyTasks();
    expect(tasks.map((t) => t.id), ['T-1', 'T-2']);
    expect(repo.listsAreComplete, isFalse);
  });

  test('first page is returned immediately and preview forwards the cursor',
      () async {
    when(() => client.callAsoudMethod(any(), data: any(named: 'data')))
        .thenAnswer((inv) async {
      final data = inv.namedArguments[#data] as Map<String, dynamic>;
      return data['start'] == '0'
          ? {'items': [_row('T-1')], 'next_cursor': '1'}
          : {'items': [_row('T-2')], 'next_cursor': null};
    });
    final remote = FrappeWorkflowTaskRepository(client);
    final preview = PreviewWorkflowTaskRepository(remote);
    final WorkflowTaskRepository asInterface = preview;
    expect(asInterface, isA<CompleteWorkflowLists>());
    final first = await preview.getTasksPage();
    expect(first.items.map((t) => t.id), ['T-1']);
    expect(first.nextCursor, '1');
    expect(preview.listsAreComplete, isFalse);
    final second = await preview.getTasksPage(cursor: first.nextCursor!);
    expect(second.items.map((t) => t.id), ['T-2']);
    expect(second.nextCursor, isNull);
  });
}
