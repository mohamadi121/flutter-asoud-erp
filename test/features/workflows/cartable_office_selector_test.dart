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

class _Api extends Mock implements FrappeApiClient {}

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

void main() {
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
