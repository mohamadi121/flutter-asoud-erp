import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/utils/failure_message.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_task.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/pages/workflow_task_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class Client extends Fake implements FrappeApiClient {
  @override
  Stream<bool> get authenticationChanges => const Stream.empty();
  @override
  bool get isAuthenticated => true;
}

class Tasks extends Fake implements WorkflowTaskRepository {
  Tasks(this.load);
  final Future<WorkflowTaskDetail> Function() load;
  @override
  bool get isOfflinePreview => false;
  @override
  Future<WorkflowTaskDetail> getTask(String task) => load();
}

Future<void> open(WidgetTester tester, Tasks tasks) async {
  await tester.binding.setSurfaceSize(const Size(320, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MultiRepositoryProvider(
      providers: [
        RepositoryProvider<FrappeApiClient>.value(value: Client()),
        RepositoryProvider<WorkflowTaskRepository>.value(value: tasks),
      ],
      child: MaterialApp(
          theme: AsoudTheme.light,
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: const WorkflowTaskDetailPage(task: 'task'))));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a refused task shows a Persian reason, not the server error',
      (tester) async {
    await open(
        tester,
        Tasks(() => Future.error(const ApiException(
            kind: ApiFailureKind.forbidden,
            message: 'PermissionError',
            statusCode: 403))));

    expect(find.text('دسترسی محدود است'), findsOneWidget);
    expect(find.text(forbiddenFailureMessage), findsWidgets);
    expect(find.textContaining('PermissionError'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a masked value from an earlier stage is shown as confidential',
      (tester) async {
    await open(
        tester,
        Tasks(() async => const WorkflowTaskDetail(
                task: WorkflowTask(
                    id: 'task',
                    instance: 'instance',
                    stage: 'stage',
                    title: 'بررسی',
                    status: 'Completed'),
                stageType: 'Approval',
                previousData: [
                  WorkflowTaskDataSection(title: 'ثبت درخواست', values: [
                    WorkflowTaskDataValue(
                        key: 'salary', label: 'حقوق', value: 'محرمانه'),
                  ]),
                ])));

    await tester.scrollUntilVisible(find.text('محرمانه'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('محرمانه'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
