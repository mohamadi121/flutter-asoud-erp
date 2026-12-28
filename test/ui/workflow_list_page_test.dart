import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_definition.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_form_cubit.dart';
import 'package:asoud_erp/features/workflows/presentation/pages/workflow_list_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _WorkflowRepository implements WorkflowRepository {
  final workflows = <WorkflowDefinition>[
    const WorkflowDefinition(
      id: 'WF-1404-001',
      code: 'WF-1404-001',
      title: 'فرایند خرید کالا',
      targetDoctype: 'Material Request',
      status: WorkflowDefinitionStatus.active,
      isLocked: false,
      version: 1,
      stepsCount: 4,
      modified: null,
      company: 'شرکت دوم',
      iconKey: 'purchase',
    ),
    const WorkflowDefinition(
      id: 'WF-1404-002',
      code: 'WF-1404-002',
      title: 'درخواست مرخصی',
      targetDoctype: 'Leave Application',
      status: WorkflowDefinitionStatus.inactive,
      isLocked: true,
      version: 1,
      stepsCount: 0,
      modified: null,
      company: 'شرکت دوم',
      pendingReason: 'برای اجرا به HRMS نیاز دارد',
      missingRequirements: ['HRMS'],
      iconKey: 'leave',
    ),
  ];
  final openedDefinitions = <String>[];
  int listCalls = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<List<WorkflowFieldOption>> getConditionFields(
    String definition, {
    String? beforeStage,
  }) =>
      throw UnimplementedError();

  @override
  Future<WorkflowDesign> addConditionBranch({
    required String definition,
    required String conditionStage,
    required WorkflowStageType type,
    required bool result,
  }) =>
      throw UnimplementedError();

  @override
  Future<WorkflowDesign> saveStageSettings({
    required String definition,
    required String stage,
    required Map<String, dynamic> config,
  }) =>
      throw UnimplementedError();

  @override
  Future<WorkflowDesign> addStage({
    required String definition,
    required String afterStage,
    required WorkflowStageType type,
  }) =>
      throw UnimplementedError();

  @override
  Future<WorkflowDesign> getDesign(String definition) async {
    openedDefinitions.add(definition);
    final workflow = workflows.singleWhere((item) => item.id == definition);
    return WorkflowDesign(workflow: workflow, stages: [
      WorkflowStage(id: 'start', key: 'start', type: WorkflowStageType.start, title: 'شروع',
          sequence: 0, configurationComplete: !workflow.isLocked,
          config: const {'trigger_type': 'Manual', 'initiator_roles': ['Employee']}),
      const WorkflowStage(id: 'end', key: 'end', type: WorkflowStageType.end, title: 'پایان',
          sequence: 1, configurationComplete: true, config: {'outcome': 'Completed'}),
    ], transitions: [if (!workflow.isLocked)
      const WorkflowTransition(id: 'route', fromStage: 'start', toStage: 'end')],
      detailsSummary: WorkflowDetailsSummary(stepsCount: 1, stagesComplete: !workflow.isLocked,
          routesComplete: !workflow.isLocked, requirements: workflow.isLocked
              ? ['تنظیمات یا مسیر خروج یکی از مراحل کامل و معتبر نیست.'] : []));
  }

  @override
  Future<WorkflowStage> saveStartSettings({
    required String definition,
    required String triggerType,
    required List<String> initiatorRoles,
    required String subjectSource,
    required String passMode,
  }) =>
      throw UnimplementedError();

  @override
  Future<WorkflowDefinition> createDraft({
    required String title,
    required String moduleKey,
    required String targetDoctype,
    required String creationMode,
    String? description,
    String? company,
    String? iconKey,
    String? colorHex,
  }) async {
    final draft = WorkflowDefinition(
      id: 'WF-1405-039',
      code: 'WF-1405-039',
      title: title,
      targetDoctype: targetDoctype,
      status: WorkflowDefinitionStatus.inactive,
      isLocked: true,
      version: 1,
      stepsCount: 0,
      modified: null,
      company: company,
    );
    workflows.add(draft);
    return draft;
  }

  @override
  Future<WorkflowFormOptions> getFormOptions() async =>
      const WorkflowFormOptions(
        companies: ['شرکت نمونه', 'شرکت دوم'],
        modules: [
          WorkflowModuleOption(
            key: 'Purchase',
            doctypes: [
              WorkflowDoctypeOption(name: 'Material Request', available: true),
            ],
          ),
        ],
      );
  @override
  Future<List<WorkflowDefinition>> getWorkflows({
    String? search,
    WorkflowDefinitionStatus? status,
    String? company,
    String orderBy = 'modified desc',
  }) async {
    listCalls++;
    return workflows
        .where((item) => company == null || item.company == company)
        .where((item) => status == null || item.status == status)
        .where((item) =>
            search == null ||
            item.title.toLowerCase().contains(search.toLowerCase()) ||
            item.code.toLowerCase().contains(search.toLowerCase()))
        .toList(growable: false);
  }
}

class _HrClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
        userId: 'hr-manager@asoud-demo.local',
        fullName: 'مدیر منابع انسانی',
        roles: ['HR Manager', 'Employee'],
      );
}

class _EmployeeClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
        userId: 'employee@asoud-demo.local',
        fullName: 'کارمند',
        roles: ['Employee'],
      );
}

void main() {
  testWidgets('صفحه گردش‌کار در عرض‌های موبایل overflow ندارد', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      RepositoryProvider<WorkflowRepository>.value(
        value: _WorkflowRepository(),
        child: const MaterialApp(
          locale: Locale('fa'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkflowListPage(offlinePreview: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('گردش‌کارها'), findsOneWidget);
    expect(find.text('فرایند خرید کالا'), findsOneWidget);
    expect(find.text('پیش‌نویس'), findsOneWidget);
    expect(find.text('ایجاد گردش‌کار جدید'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('عملیات فرایند').first);
    await tester.pumpAndSettle();
    expect(find.text('طراحی مراحل و فرم درخواست'), findsOneWidget);
    await tester.tap(find.text('طراحی مراحل و فرم درخواست'));
    await tester.pumpAndSettle();
    expect(find.text('طراحی فرایند'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('دکمه ایجاد به صفحه فرم مرحله بعد می‌رود', (tester) async {
    await tester.pumpWidget(
      RepositoryProvider<WorkflowRepository>.value(
        value: _WorkflowRepository(),
        child: const MaterialApp(home: WorkflowListPage(offlinePreview: true)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ایجاد گردش‌کار جدید'));
    await tester.pumpAndSettle();

    expect(find.text('اطلاعات پایه فرایند را وارد کنید'), findsOneWidget);
  });

  testWidgets('ایجاد از فهرست شرکت‌محور همان شرکت را به پیش‌نویس می‌دهد',
      (tester) async {
    await tester.pumpWidget(
      RepositoryProvider<WorkflowRepository>.value(
        value: _WorkflowRepository(),
        child: const MaterialApp(
          home: WorkflowListPage(offlinePreview: true, company: 'شرکت دوم'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ایجاد گردش‌کار جدید'));
    await tester.pumpAndSettle();

    final title = find.byKey(const ValueKey('workflow-title'));
    expect(
      tester.element(title).read<WorkflowFormCubit>().state.company,
      'شرکت دوم',
    );
  });

  testWidgets('پیش‌نویس پس از طراحی تازه‌سازی، جست‌وجو و دوباره باز می‌شود',
      (tester) async {
    final repository = _WorkflowRepository();
    await tester.pumpWidget(
      RepositoryProvider<WorkflowRepository>.value(
        value: repository,
        child: const MaterialApp(
          home: WorkflowListPage(offlinePreview: true, company: 'شرکت دوم'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final initialListCalls = repository.listCalls;

    await tester.tap(find.text('ایجاد گردش‌کار جدید'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('workflow-title')), 'مرخصی تست');
    await tester.tap(find.text('ذخیره و طراحی مراحل'));
    await tester.pumpAndSettle();
    expect(find.text('طراحی فرایند'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(repository.listCalls, greaterThan(initialListCalls));
    expect(repository.workflows.last.company, 'شرکت دوم');
    expect(find.text('مرخصی تست'), findsOneWidget);
    expect(find.text('WF-1405-039'), findsOneWidget);
    expect(find.text('پیش‌نویس'), findsWidgets);

    final search = find.byType(TextField).first;
    await tester.enterText(search, 'مرخصی تست');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('مرخصی تست'), findsWidgets);
    expect(find.text('فرایند خرید کالا'), findsNothing);

    await tester.enterText(search, 'WF-1405-039');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('مرخصی تست'), findsOneWidget);
    expect(find.text('WF-1405-039'), findsWidgets);

    await tester.tap(find.byTooltip('عملیات فرایند'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('طراحی مراحل و فرم درخواست'));
    await tester.pumpAndSettle();
    expect(find.text('طراحی فرایند'), findsOneWidget);
    expect(find.text('مرخصی تست'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('مرخصی تست'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('بازگشت از طراح (از منوی طراحی) فهرست را تازه می‌کند',
      (tester) async {
    final repository = _WorkflowRepository();
    await tester.pumpWidget(
      RepositoryProvider<WorkflowRepository>.value(
        value: repository,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkflowListPage(offlinePreview: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = repository.listCalls;

    await tester.tap(find.byTooltip('عملیات فرایند').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('طراحی مراحل و فرم درخواست'));
    await tester.pumpAndSettle();
    expect(find.text('طراحی فرایند'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(repository.listCalls, greaterThan(before));
    expect(find.text('فرایند خرید کالا'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('مدیر منابع انسانی کنترل‌های نوشتن گردش‌کار را نمی‌بیند',
      (tester) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<WorkflowRepository>.value(
              value: _WorkflowRepository()),
          RepositoryProvider<FrappeApiClient>.value(value: _HrClient()),
        ],
        child: const MaterialApp(home: WorkflowListPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('فرایند خرید کالا'), findsOneWidget);
    expect(find.text('ایجاد گردش‌کار جدید'), findsNothing);
    expect(find.byTooltip('عملیات فرایند'), findsNothing);
  });

  testWidgets('bottom reports destination opens a page instead of a snackbar',
      (tester) async {
    await tester.pumpWidget(
      RepositoryProvider<WorkflowRepository>.value(
        value: _WorkflowRepository(),
        child: const MaterialApp(home: WorkflowListPage(offlinePreview: true)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('گزارش‌ها'));
    await tester.pumpAndSettle();

    expect(find.text('گزارش‌ها'), findsOneWidget);
    expect(find.text('به‌زودی'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('گردش‌کارها'), findsOneWidget);
  });

  testWidgets('جزئیات گردش‌کار فعال، همان مراحل را با دکمه مشاهده مراحل باز می‌کند', (tester) async {
    final repository = _WorkflowRepository();
    await tester.pumpWidget(
      RepositoryProvider<WorkflowRepository>.value(
        value: repository,
        child: MaterialApp(builder: (_, child) => Directionality(
            textDirection: TextDirection.rtl, child: child!), home: const WorkflowListPage(offlinePreview: true)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('فرایند خرید کالا'));
    await tester.pumpAndSettle();
    expect(find.text('مشاهده مراحل'), findsOneWidget);
    expect(find.text('طراحی مراحل'), findsNothing);
    await tester.tap(find.text('مشاهده مراحل'));
    await tester.pumpAndSettle();
    expect(find.text('طراحی فرایند'), findsOneWidget);
    expect(repository.openedDefinitions, ['WF-1404-001', 'WF-1404-001']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a plain employee reaching the workflows page sees a denial state',
      (tester) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<WorkflowRepository>.value(
              value: _WorkflowRepository()),
          RepositoryProvider<FrappeApiClient>.value(value: _EmployeeClient()),
        ],
        child: const MaterialApp(home: WorkflowListPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('دسترسی ندارید'), findsWidgets);
    expect(find.text('بازگشت'), findsOneWidget);
    expect(find.text('فرایند خرید کالا'), findsNothing);
    expect(find.text('ایجاد گردش‌کار جدید'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('HR Manager workflow list fits at $width without create controls',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<WorkflowRepository>.value(
                value: _WorkflowRepository()),
            RepositoryProvider<FrappeApiClient>.value(value: _HrClient()),
          ],
          child: MaterialApp(
            locale: Locale('fa'),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WorkflowListPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('فرایند خرید کالا'), findsOneWidget);
      expect(find.text('ایجاد گردش‌کار جدید'), findsNothing);
      expect(find.byTooltip('عملیات فرایند'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
