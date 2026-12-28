import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_task.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/pages/cartable_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Api extends Mock implements FrappeApiClient {
  @override
  Stream<bool> get authenticationChanges => const Stream.empty();
}

/// A repository that answers the missing-instance summaries through the batch
/// method (PA-032) and records what it was asked for.
class _BatchTasks implements WorkflowTaskRepository, WorkflowInstanceSummariesRepository {
  _BatchTasks(this.open);
  final List<WorkflowTask> open;
  final List<String> batchRequests = [];

  @override
  bool get isOfflinePreview => false;

  @override
  Future<List<WorkflowTask>> getMyTasks({String status = 'Open', String? company, bool allOffices = false}) async =>
      status == 'Open' ? open : const [];

  @override
  Future<List<WorkflowInstanceSummary>> getMyInstances({String? status}) async =>
      const [
        WorkflowInstanceSummary(
            id: 'WFI-9', subject: 'درخواست تجهیزات', status: 'Completed'),
      ];

  @override
  Future<WorkflowInstanceDetail> getInstance(String instance) async =>
      throw UnimplementedError();

  @override
  Future<List<WorkflowInstanceSummary>> getInstanceSummaries(
      List<String> names) async {
    batchRequests.addAll(names);
    // The server returns only the accessible summaries; here both are readable.
    return [
      WorkflowInstanceSummary(
          id: 'WFI-1',
          subject: 'درخواست خرید لپ‌تاپ',
          status: 'Running',
          currentStageTitle: 'بررسی'),
      WorkflowInstanceSummary(
          id: 'WFI-2',
          subject: 'درخواست مرخصی',
          status: 'Running',
          currentStageTitle: 'تأیید'),
    ];
  }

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

Future<_BatchTasks> _pump(WidgetTester tester, double width, {_Api? client}) async {
  // Tall enough that both lazy cards are built, not just the first.
  await tester.binding.setSurfaceSize(Size(width, client == null ? 1600 : 960));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final api = client ?? _Api();
  when(() => api.isAuthenticated).thenReturn(true);
  when(() => api.getCurrentUser()).thenAnswer((_) async =>
      const FrappeUserContext(
          userId: 'employee@example.com', fullName: 'کارمند', roles: []));
  when(() => api.callAsoudMethod(any(), data: any(named: 'data')))
      .thenAnswer((_) async => throw StateError('directives are not part of this test'));
  final repository = _BatchTasks(const [
    WorkflowTask(
        id: 'WFT-1',
        instance: 'WFI-1',
        stage: 'S-1',
        title: 'بررسی',
        status: 'Open'),
    WorkflowTask(
        id: 'WFT-2',
        instance: 'WFI-2',
        stage: 'S-1',
        title: 'تأیید',
        status: 'Open'),
  ]);
  await tester.pumpWidget(MultiRepositoryProvider(
    providers: [
      RepositoryProvider<FrappeApiClient>.value(value: api),
      RepositoryProvider<WorkflowTaskRepository>.value(value: repository),
    ],
    child: RepaintBoundary(key: const ValueKey('capture-cartable'), child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AsoudTheme.light,
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const CartablePage(company: 'شرکت'),
    )),
  ));
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _capture(WidgetTester tester, String state, double width) async {
  if (!Platform.environment.containsKey('ASOUD_CAPTURE_PHASE652C')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('capture-cartable')));
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('../runtime-checks/phase652c-$state-${width.toInt()}.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  if (Platform.environment.containsKey('ASOUD_CAPTURE_PHASE652C')) {
    TestWidgetsFlutterBinding.ensureInitialized();
    setUpAll(() async {
      await (FontLoader('Vazirmatn')
        ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'))).load();
      await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
  }
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('guarded recovery is a separate scope in the same cartable at $width', (tester) async {
      final api = _Api();
      final row = {
        'task': 'TASK-44', 'action_label': 'ثبت نامه وارده',
        'secretariat': 'دبیرخانه آزمون', 'assignee': 'مسئول قبلی', 'company': 'شرکت',
      };
      const prefix = 'asoud_erp.api.v1.workflow_runtime.';
      Map<String, dynamic> envelope(Map<String, dynamic> data) =>
          {'message': {'ok': true, 'data': data}};
      var canView = true;
      var reassigned = false;
      when(() => api.callMethod(any(), data: any(named: 'data'))).thenAnswer((call) async {
        final method = call.positionalArguments.single as String;
        final args = call.namedArguments[#data] as Map;
        expect(args['company'], 'شرکت');
        if (method == '${prefix}list_task_recovery') {
          return envelope({
            'available': canView, 'count': reassigned ? 0 : 1,
            'items': canView && !reassigned && args['query'] != 'نام محرمانه' ? [row] : [],
          });
        }
        if (method == '${prefix}get_task_recovery') {
          expect(args['task'], 'TASK-44');
          return envelope({...row, 'revision': 'opaque-revision', 'candidates': [
            {'user': 'replacement', 'name': 'مجری جایگزین آزمون'}
          ]});
        }
        expect(method, '${prefix}recover_secretariat_task');
        expect(args['task'], 'TASK-44');
        expect(args['assignee'], 'replacement');
        expect(args['revision'], 'opaque-revision');
        expect(args['reason'], 'ثبت درخواست بازیابی');
        reassigned = true;
        return envelope({'reassigned': true});
      });
      await _pump(tester, width, client: api);
      expect(find.text('درخواست مرخصی'), findsOneWidget);
      await _capture(tester, 'cartable', width);
      await tester.tap(find.text('تعیین تکلیف'));
      await tester.pumpAndSettle();
      expect(find.text('درخواست مرخصی'), findsNothing);
      expect(find.text('ثبت نامه وارده'), findsOneWidget);
      await _capture(tester, 'list', width);
      final search = find.widgetWithText(TextField, 'جست‌وجوی وظایف تعیین تکلیف');
      await tester.enterText(search, 'نام محرمانه');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('وظیفه‌ای برای تعیین تکلیف وجود ندارد.'), findsOneWidget);
      await _capture(tester, 'empty', width);
      await tester.enterText(search, '');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ثبت نامه وارده'));
      await tester.pumpAndSettle();
      expect(find.text('تعیین تکلیف مدیریتی'), findsOneWidget);
      expect(find.text('انجام کار'), findsNothing);
      await _capture(tester, 'detail', width);
      await tester.tap(find.text('انتخاب مجری جایگزین'));
      await tester.pumpAndSettle();
      await _capture(tester, 'picker', width);
      await tester.tap(find.text('مجری جایگزین آزمون'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأیید و واگذاری وظیفه'));
      await tester.pumpAndSettle();
      final confirm = find.widgetWithText(FilledButton, 'بررسی و تأیید انتقال');
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'ثبت درخواست بازیابی');
      await tester.pump();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      await _capture(tester, 'confirm', width);
      await tester.tap(find.text('تأیید انتقال').last);
      await tester.pumpAndSettle();
      expect(find.text('کارتابل من'), findsOneWidget);
      expect(find.text('وظیفه‌ای برای تعیین تکلیف وجود ندارد.'), findsOneWidget);
      await _capture(tester, 'transferred', width);
      canView = false;
      await tester.tap(find.byTooltip('تازه‌سازی'));
      await tester.pumpAndSettle();
      expect(find.text('تعیین تکلیف'), findsNothing);
      await _capture(tester, 'unavailable', width);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('a late response does not replace the new active office',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final oldOffice = Completer<List<WorkflowTask>>();
    final repository = _SwitchingTasks(oldOffice.future);
    final api = _Api();
    when(() => api.isAuthenticated).thenReturn(true);
    when(() => api.getCurrentUser()).thenAnswer((_) async =>
        const FrappeUserContext(userId: 'test', fullName: 'کارمند', roles: []));
    when(() => api.callAsoudMethod(any(), data: any(named: 'data')))
        .thenThrow(StateError('directives are not part of this test'));
    final office = ValueNotifier('A');
    addTearDown(office.dispose);
    await tester.pumpWidget(MultiRepositoryProvider(
      providers: [
        RepositoryProvider<FrappeApiClient>.value(value: api),
        RepositoryProvider<WorkflowTaskRepository>.value(value: repository),
      ],
      child: MaterialApp(
        theme: AsoudTheme.light,
        home: ValueListenableBuilder<String>(
          valueListenable: office,
          builder: (_, company, __) => CartablePage(company: company),
        ),
      ),
    ));
    await tester.pump();
    expect(repository.requested, ['A']);
    office.value = 'B';
    await tester.pumpAndSettle();
    expect(repository.requested, ['A', 'B']);
    expect(find.text('وظیفهٔ دفتر جدید'), findsOneWidget);
    oldOffice.complete([_SwitchingTasks.task('وظیفهٔ دفتر قبلی')]);
    await tester.pumpAndSettle();
    expect(find.text('وظیفهٔ دفتر قبلی'), findsNothing);
    expect(find.text('وظیفهٔ دفتر جدید'), findsOneWidget);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('the cartable renders batch summaries without overflow at $width',
        (tester) async {
      final repository = await _pump(tester, width);
      // Both incoming instances were resolved through the batch method.
      expect(repository.batchRequests, ['WFI-1', 'WFI-2']);
      // The batch summaries drive the card titles and statuses.
      expect(find.text('درخواست خرید لپ‌تاپ'), findsOneWidget);
      expect(find.text('درخواست مرخصی'), findsOneWidget);
      expect(find.text('وضعیت: در حال گردش'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an inaccessible batch summary removes only its protected card',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _Api();
    when(() => api.isAuthenticated).thenReturn(true);
    when(() => api.getCurrentUser()).thenAnswer((_) async =>
        const FrappeUserContext(
            userId: 'employee@example.com', fullName: 'کارمند', roles: []));
    when(() => api.callAsoudMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => throw StateError('directives are not part of this test'));
    // The server omits WFI-2 (inaccessible); the page must still render.
    final repository = _OmittingBatchTasks();
    await tester.pumpWidget(MultiRepositoryProvider(
      providers: [
        RepositoryProvider<FrappeApiClient>.value(value: api),
        RepositoryProvider<WorkflowTaskRepository>.value(value: repository),
      ],
      child: MaterialApp(
        theme: AsoudTheme.light,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const CartablePage(company: 'شرکت'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('درخواست خرید لپ‌تاپ'), findsOneWidget);
    expect(find.text('تأیید'), findsNothing);
    // Healthy records remain; the unavailable section is reported.
    expect(find.textContaining('وضعیت گردش برخی دریافتی‌ها قابل دریافت نیست'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _SwitchingTasks extends _BatchTasks {
  _SwitchingTasks(this.oldOffice) : super(const []);
  final Future<List<WorkflowTask>> oldOffice;
  final requested = <String?>[];

  static WorkflowTask task(String title) => WorkflowTask(
      id: title, instance: '', stage: 'S', title: title, status: 'Open');

  @override
  Future<List<WorkflowTask>> getMyTasks(
      {String status = 'Open', String? company, bool allOffices = false}) async {
    if (status != 'Open') return const [];
    requested.add(company);
    if (company == 'A') return oldOffice;
    return [task('وظیفهٔ دفتر جدید')];
  }
}

class _OmittingBatchTasks implements WorkflowTaskRepository, WorkflowInstanceSummariesRepository {
  @override
  bool get isOfflinePreview => false;
  @override
  Future<List<WorkflowTask>> getMyTasks({String status = 'Open', String? company, bool allOffices = false}) async =>
      status == 'Open'
          ? const [
              WorkflowTask(
                  id: 'WFT-1',
                  instance: 'WFI-1',
                  stage: 'S-1',
                  title: 'بررسی',
                  status: 'Open'),
              WorkflowTask(
                  id: 'WFT-2',
                  instance: 'WFI-2',
                  stage: 'S-1',
                  title: 'تأیید',
                  status: 'Open'),
            ]
          : const [];
  @override
  Future<List<WorkflowInstanceSummary>> getMyInstances({String? status}) async =>
      const [];
  @override
  Future<WorkflowInstanceDetail> getInstance(String instance) async =>
      throw UnimplementedError();
  @override
  Future<List<WorkflowInstanceSummary>> getInstanceSummaries(
      List<String> names) async {
    // WFI-2 is inaccessible, so the server omits it.
    return names
        .where((n) => n != 'WFI-2')
        .map((n) => WorkflowInstanceSummary(
            id: n,
            subject: n == 'WFI-1' ? 'درخواست خرید لپ‌تاپ' : '',
            status: 'Running'))
        .toList();
  }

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
