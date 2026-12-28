import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/office_setup/domain/entities/office.dart';
import 'package:asoud_erp/features/office_setup/domain/repositories/office_repository.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_task.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/pages/cartable_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Api extends Mock implements FrappeApiClient {
  @override
  Stream<bool> get authenticationChanges => const Stream.empty();
}

class _Offices extends Mock implements OfficeRepository {}

/// A task repository that returns a distinct task per office, so a stale row
/// from the previous office would be visible after a switch.
class _Tasks implements WorkflowTaskRepository {
  final Map<String, List<WorkflowTask>> byOffice = {
    'شرکت الف': [
      WorkflowTask(
          id: 'WFT-A',
          instance: 'WFI-A',
          stage: 'S',
          title: 'بررسی الف',
          status: 'Open'),
    ],
    'شرکت ب': [
      WorkflowTask(
          id: 'WFT-B',
          instance: 'WFI-B',
          stage: 'S',
          title: 'بررسی ب',
          status: 'Open'),
    ],
  };
  final List<String> requestedCompanies = [];

  @override
  bool get isOfflinePreview => false;

  @override
  Future<List<WorkflowTask>> getMyTasks(
      {String status = 'Open',
      String? company,
      bool allOffices = false}) async {
    requestedCompanies.add(company ?? '');
    if (allOffices) {
      return byOffice.values.expand((list) => list).toList();
    }
    return byOffice[company ?? ''] ?? const [];
  }

  @override
  Future<List<WorkflowInstanceSummary>> getMyInstances({String? status}) async =>
      const [];
  @override
  Future<WorkflowInstanceDetail> getInstance(String instance) async =>
      throw UnimplementedError();
  @override
  Future<WorkflowTaskDetail> getTask(String task) async =>
      throw UnimplementedError();
  @override
  Future<void> saveDraft(String task, Map<String, dynamic> values) async {}
  @override
  Future<String> uploadAttachment(
      {required String task,
      required String filename,
      required List<int> bytes}) async =>
      '';
  @override
  Future<void> completeTask(
      {required String task,
      required String action,
      String? comment,
      Map<String, dynamic> response = const {}}) async {}
}

Office _office(String name) => Office(
    name: name,
    type: OfficeType.legal,
    fiscalYearStart: DateTime(2026, 3, 21));

Future<void> _pump(WidgetTester tester, double width, _Tasks tasks) async {
  await tester.binding.setSurfaceSize(Size(width, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final api = _Api();
  when(() => api.isAuthenticated).thenReturn(true);
  when(() => api.getCurrentUser()).thenAnswer((_) async =>
      const FrappeUserContext(
          userId: 'employee@example.com', fullName: 'کارمند', roles: []));
  when(() => api.callAsoudMethod(any(), data: any(named: 'data')))
      .thenAnswer((_) async =>
          throw StateError('directives are not part of this test'));
  final offices = _Offices();
  when(() => offices.listOffices()).thenAnswer((_) async =>
      [_office('شرکت الف'), _office('شرکت ب')]);
  await tester.pumpWidget(MultiRepositoryProvider(
    providers: [
      RepositoryProvider<FrappeApiClient>.value(value: api),
      RepositoryProvider<WorkflowTaskRepository>.value(value: tasks),
      RepositoryProvider<OfficeRepository>.value(value: offices),
    ],
    child: MaterialApp(
      theme: AsoudTheme.light,
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const CartablePage(company: 'شرکت الف'),
    ),
  ));
  await tester.pumpAndSettle();
}

class _PagedTasks extends _Tasks implements WorkflowPagedRepository, WorkflowInstanceSummariesRepository {
  bool failSummaries = false;
  @override
  Future<List<WorkflowInstanceSummary>> getInstanceSummaries(List<String> names) async {
    if (failSummaries) throw StateError('summary failed');
    return [];
  }
  final calls = <String>[];
  bool failPage = true;
  @override
  Future<WorkflowPage<WorkflowTask>> getTasksPage({String status = 'Open', String? company,
      bool allOffices = false, String cursor = '0', String query = '',
      bool cartableCounts = false, String? documentType, String? sortOrder, String? view, Map<String, String> filters = const {}}) async {
    calls.add('$status:$cursor:$query');
    if (status != 'Open') return const WorkflowPage([]);
    if (cursor == '1' && failPage) throw StateError('page failed');
    WorkflowTask row(String id) => WorkflowTask(id: id, instance: failSummaries ? 'WFI-$id' : '', stage: '', title: id, status: 'Open');
    return WorkflowPage(cursor == '0' ? [row('first$query')] : [row('first$query'), row('second$query')],
      nextCursor: cursor == '0' ? '1' : null, total: 99,
      counts: const {'open': 99, 'action': 99, 'overdue': 0});
  }
  @override
  Future<WorkflowPage<WorkflowInstanceSummary>> getInstancesPage({String? status, String cursor = '0',
      String? company, bool allOffices = false, String query = '',
      String? documentType, String? sortOrder, String? view, Map<String, String> filters = const {}}) async => const WorkflowPage([]);
}

void main() {
  testWidgets('a summary outage does not discard a successful next task page', (tester) async {
    final tasks = _PagedTasks()..failPage = false..failSummaries = true;
    await _pump(tester, 390, tasks);
    expect(find.text('first'), findsOneWidget);
    await tester.ensureVisible(find.byType(TextButton).last);
    await tester.pumpAndSettle();
    if (!tasks.calls.contains('Open:1:')) {
      await tester.tap(find.byType(TextButton).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('second'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cartable debounces search and forwards only the final query', (tester) async {
    final tasks = _PagedTasks();
    await _pump(tester, 390, tasks);
    final search = find.byWidgetPredicate((w) => w is TextField && w.controller?.text == '');
    await tester.enterText(search.first, 'first-query');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField).first, 'last-query');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(tasks.calls.where((c) => c.endsWith(':first-query')), isEmpty);
    expect(tasks.calls.where((c) => c == 'Open:0:last-query'), hasLength(1));
  });

  testWidgets('cartable keeps rows after page error and retries only the failed cursor', (tester) async {
    final tasks = _PagedTasks();
    await _pump(tester, 390, tasks);
    expect(tasks.calls.where((c) => c == 'Open:1:'), isEmpty);
    expect(find.text('first'), findsOneWidget);
    await tester.ensureVisible(find.byType(TextButton).last);
    await tester.pumpAndSettle();
    if (!tasks.calls.contains('Open:1:')) {
      await tester.tap(find.byType(TextButton).last);
      await tester.pumpAndSettle();
    }
    expect(tasks.calls.where((c) => c == 'Open:1:'), hasLength(1));
    expect(find.text('first'), findsOneWidget);
    tasks.failPage = false;
    await tester.tap(find.byType(TextButton).last);
    await tester.pumpAndSettle();
    expect(tasks.calls.where((c) => c == 'Open:1:'), hasLength(2));
    expect(tasks.calls.where((c) => c == 'Completed:0:'), hasLength(1));
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the office selector appears with two offices and defaults to the active one',
      (tester) async {
    for (final width in [320.0, 390.0]) {
      final tasks = _Tasks();
      await _pump(tester, width, tasks);
      // The active office's task is shown by default.
      expect(find.text('بررسی الف'), findsOneWidget);
      // The selector is present because the user has two permitted offices.
      expect(find.byType(DropdownButton<String>), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('switching office reloads the list and clears the old rows',
      (tester) async {
    final tasks = _Tasks();
    await _pump(tester, 390, tasks);
    expect(find.text('بررسی الف'), findsOneWidget);

    // Open the selector and choose the second office.
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شرکت ب'));
    await tester.pumpAndSettle();

    // The new office's task is shown and the old office's row is gone.
    expect(find.text('بررسی ب'), findsOneWidget);
    expect(find.text('بررسی الف'), findsNothing);
    // The repository was asked for the new office.
    expect(tasks.requestedCompanies.last, 'شرکت ب');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the all-offices option loads every permitted office',
      (tester) async {
    final tasks = _Tasks();
    await _pump(tester, 390, tasks);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('همه دفاتر مجاز'));
    await tester.pumpAndSettle();
    // Both offices' tasks are shown.
    expect(find.text('بررسی الف'), findsOneWidget);
    expect(find.text('بررسی ب'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
