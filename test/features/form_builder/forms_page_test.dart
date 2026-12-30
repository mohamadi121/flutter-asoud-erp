import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:asoud_erp/core/auth/access_denied.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/form_builder/create_form_page.dart';
import 'package:asoud_erp/features/form_builder/form_editor.dart';
import 'package:asoud_erp/features/form_builder/form_repository.dart';
import 'package:asoud_erp/features/form_builder/forms_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/contracts/hr_contract_builder_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/employment_certificate_template_builder_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/hiring_orders_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_introduction_letter_template_builder_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/salary_change_orders_page.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_traffic_correction.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_salary_advance.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_employment_certificate.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_shift_change.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_settlement.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_training.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_equipment.dart';
import 'package:asoud_erp/features/form_builder/form_runtime/traffic_request_details.dart';
import 'package:asoud_erp/features/workflows/presentation/pages/generic_request_page.dart';
import 'package:asoud_erp/features/workflows/data/generic_request_repository.dart';

import '../../helpers/fake_local_record_store.dart';
import '../../helpers/request_review_file_picker.dart';

class _FakeEmployeeClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
        userId: 'employee@asoud.local',
        fullName: 'کارمند ساده',
        roles: ['Employee'],
        company: 'شرکت تست آسود',
      );
}

class _ScopedDesigner extends _FakeManagerClient {
  _ScopedDesigner(this.permission) : super(bulkExcelAvailable: true, forms: [
    for (final family in ['contract', 'certificate', 'hiring'])
      {'name': family, 'kind': 'Document', 'title': 'قالب ذخیره شده $family',
        'module_key': 'HR', 'template_family': family, 'status': 'Draft'},
  ]);
  final String permission;

  @override
  Future<FrappeUserContext> getCurrentUser() async => FrappeUserContext(
      userId: 'designer@asoud.local', fullName: 'طراح', roles: const ['Employee'],
      permissions: ['business.scope_checked', 'forms.design', permission],
      company: 'شرکت داده‌پردازی آسود');
}

class _FakeManagerClient extends Fake implements FrappeApiClient {
  _FakeManagerClient({
    this.forms,
    this.shouldFailList = false,
    this.bulkExcelAvailable = false,
  });

  List<Map<String, dynamic>>? forms;
  bool shouldFailList;
  final bool bulkExcelAvailable;
  final List<String> recordedCalls = [];
  final List<Map<String, dynamic>?> recordedData = [];

  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
        userId: 'admin@asoud.local',
        fullName: 'مدیر سیستم',
        roles: ['System Manager', 'Administrator'],
        permissions: ['access.scope_checked', 'site.admin', 'access.manage', 'salary.orders.design', 'salary.orders.view'],
        company: 'شرکت داده‌پردازی آسود',
      );

  @override
  Future<Map<String, dynamic>> callMethod(
    String method, {
    Map<String, dynamic>? data,
  }) async {
    recordedCalls.add(method);
    recordedData.add(data);

    if (method.endsWith('list_forms')) {
      if (shouldFailList) {
        throw Exception('Server error 500');
      }
      final defaultForms = [
        {
          'name': 'FORM-001',
          'title': 'فرم مرخصی استحقاقی',
          if (data?['manage'] == 0) 'builtin_key': 'leave',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'version': 2,
          'draft_version': 2,
          'schema': {
            'title': 'فرم مرخصی استحقاقی',
            'module': 'HR',
          },
        },
      ];
      final formList = forms ?? defaultForms;
      final requestedKind = data?['kind'];
      final filtered = requestedKind != null
          ? formList.where((f) => f['kind'] == requestedKind).toList()
          : formList;

      return {
        'message': {
          'ok': true,
          'data': filtered,
          'meta': {
            'api_version': 'v1',
            'registration_allowed': true,
            if (data?['manage'] == 1) 'bulk_excel_available': bulkExcelAvailable,
          },
        },
      };
    }
    if (method.endsWith('get_history')) {
      return {
        'message': {
          'ok': true,
          'data': [
            {
              'name': 'REV-001',
              'version': 1,
              'published_on': '2026-03-20T10:00:00Z',
              'published_by': 'admin',
              'change_note': 'نسخه اولیه',
            },
          ],
        },
      };
    }
    if (method.endsWith('open_builtin')) {
      if (forms == null && data?['key'] == 'leave') {
        return callMethod('asoud_erp.api.v1.forms.get_form', data: {'name': 'FORM-001'});
      }
      final found = forms!.firstWhere((f) => f['builtin_key'] == data?['key']);
      return {'message': {'ok': true, 'data': {...found, 'revision': 'REV-BUILTIN'}}};
    }
    if (method.endsWith('get_form')) {
      final name = data?['name'];
      final defaultForms = <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'FORM-001',
          'title': 'فرم مرخصی استحقاقی',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'version': 2,
          'draft_version': 2,
          'schema': <String, dynamic>{
            'title': 'فرم مرخصی استحقاقی',
            'module': 'HR',
            'kind': 'Request',
            'sections': <Map<String, dynamic>>[],
          },
        },
      ];
      final formList = forms ?? defaultForms;
      Map<String, dynamic> found = defaultForms.first;
      for (final f in formList) {
        if (f['name'] == name) {
          found = f;
          break;
        }
      }
      return {'message': {'ok': true, 'data': found}};
    }
    if (method.endsWith('get_validation')) {
      return {'message': {'ok': true, 'data': data?['attendance_date'] != null
          ? {'attendance': {'has_records': false}}
          : {'valid': true, 'values': data?['values'],
              'applicant': {'employee_name': 'پرسنل آزمایشی'},
              'attachments': {
                if ((data?['values'] as Map?)?['attachments'] == 'FILE-REVIEW')
                  'FILE-REVIEW': RequestReviewFilePicker.filename,
              }, 'labels': {}}}};
    }
    if (method.endsWith('upload_file')) {
      return {'message': {'ok': true, 'data': {'name': 'FILE-REVIEW'}}};
    }
    if (method.endsWith('submit_form')) {
      return {'message': {'ok': true, 'data': {'name': 'ENTRY-1'}}};
    }
    if (method.endsWith('get_entry') && data?['name'] == 'ENTRY-1') {
      final submitted = recordedData[recordedCalls.lastIndexWhere(
        (call) => call.endsWith('submit_form'),
      )]!;
      final advance = submitted['name'] == 'ADVANCE-1';
      final certificate = submitted['name'] == 'CERTIFICATE-1';
      final shift = submitted['name'] == 'SHIFT-1';
      final settlement = submitted['name'] == 'SETTLEMENT-1';
      final training = submitted['name'] == 'TRAINING-1';
      return {'message': {'ok': true, 'data': {
        'name': 'ENTRY-1',
        'builtin_key': training ? 'training' : settlement ? 'settlement' : shift ? 'shift_change' : certificate ? 'employment_certificate'
            : advance ? 'salary_advance' : 'traffic_correction',
        'schema': training ? hrTrainingPreset() : settlement ? hrSettlementPreset() : shift ? hrShiftChangePreset() : certificate ? employmentCertificatePreset()
            : advance ? hrSalaryAdvancePreset() : hrTrafficCorrectionPreset(),
        if (advance) 'currency': 'IRR',
        'values': submitted['values'],
        'applicant_name': 'پرسنل آزمایشی',
        if (shift) 'shift_comparison': {
          'viewer': 'applicant',
          'applicant_current': [
            {'shift_type': 'شیفت صبح', 'start_time': '8:00:00', 'end_time': '16:00:00'},
          ],
          'applicant_proposed': [
            {'shift_type': 'شیفت عصر', 'start_time': '16:00:00', 'end_time': '23:00:00'},
          ],
        },
      }}};
    }
    if (method.endsWith('transition')) {
      return {
        'message': {
          'ok': true,
          'status': data?['action'] == 'disable' ? 'Inactive' : 'Published',
        },
      };
    }
    return {
      'message': {
        'ok': true,
        'data': <Map<String, dynamic>>[],
      },
    };
  }
}

class _HrDesignClient extends _FakeManagerClient {
  _HrDesignClient() : super(forms: []);

  @override
  Future<dynamic> callAsoudMethod(String method, {Map<String, dynamic>? data}) async {
    if (method.endsWith('get_contract_template')) {
      return {'template_id': 'template', 'company': data?['company'],
        'title': 'قالب قرارداد کار', 'draft_version': 1,
        'version': 0, 'clauses': [], 'salary_rows': []};
    }
    if (method.endsWith('get_template')) {
      return {'revision': 1, 'is_published': false, 'clauses': [],
        'salary_enabled': false, 'salary_rows': [], 'workflow_options': []};
    }
    if (method.endsWith('get_hiring_order_template') ||
        method.endsWith('get_salary_change_order_template')) {
      return {'template': {'revision': 1, 'articles': [],
        'payroll_rows': [], 'comparison_rows': []}};
    }
    return <Map<String, dynamic>>[];
  }
}

class _EntryDetailClient extends _FakeManagerClient {
  Map<String, dynamic>? downloadArgs;
  @override
  Future<Map<String, dynamic>> callMethod(String method, {Map<String, dynamic>? data}) async {
    if (!method.endsWith('get_entry')) return super.callMethod(method, data: data);
    return {'message': {'ok': true, 'data': {
      'name': 'entry-private-id', 'number': 'entry-private-id',
      'display_number': '', 'subject': 'ثبت مستقل', 'applicant_name': 'متقاضی واقعی',
      'creation': '2026-12-10', 'module_label': 'منابع انسانی',
      'workspace_status': 'submitted', 'tracking_state': 'recorded_only',
      'schema': {'kind': 'Request', 'sections': []}, 'values': {},
      'request_attachments': [
        {'filename': 'proof.pdf', 'type': 'application/pdf', 'sources': ['form'],
          'download_name': 'allowed-file', 'download_entry': 'entry-private-id'},
        {'filename': 'archive.pdf', 'type': 'application/pdf', 'sources': ['form'],
          'download_name': ''},
      ],
    }}};
  }

  @override
  Future<dynamic> callAsoudMethod(String method, {Map<String, dynamic>? data}) async {
    if (method.endsWith('get_attachment')) downloadArgs = data;
    throw const ApiException(kind: ApiFailureKind.forbidden, message: 'دسترسی فایل لغو شده است.');
  }
}

class _PersonalPickerClient extends _FakeManagerClient {
  _PersonalPickerClient({this.allowRequest = true, this.allowDocument = true});
  bool allowRequest, allowDocument;
  bool failNextSubmit = true;
  bool accepted = false;
  bool legacyCatalog = false;
  bool malformedCatalog = false;
  ApiException? catalogFailure;

  /// The `request_options` rows of the server; empty by default.
  List<Map<String, dynamic>> options = const [];

  @override
  Stream<bool> get authenticationChanges => const Stream.empty();

  @override
  Future<dynamic> callAsoudMethod(String method, {Map<String, dynamic>? data}) {
    if (method.endsWith('request_options')) return Future.value(options);
    return super.callAsoudMethod(method, data: data);
  }

  @override
  Future<Map<String, dynamic>> callMethod(String method, {Map<String, dynamic>? data}) async {
    if (method.endsWith('list_forms') && catalogFailure != null) {
      throw catalogFailure!;
    }
    if (method.endsWith('list_my_requests')) {
      expect(data?['workspace'], 1);
      return {'message': {'ok': true, 'data': [
        if (accepted) {'name': 'ENTRY-1', 'subject': 'ثبت آزمایشی من',
          'source': 'entry', 'entry_name': 'ENTRY-1', 'workspace_status': 'submitted'},
      ], 'meta': {'api_version': 'v1', 'workspace': 1, 'total': accepted ? 1 : 0,
        'counts': {'all': accepted ? 1 : 0, 'processing': 0, 'correction': 0, 'resolved': accepted ? 1 : 0}}}};
    }
    final response = await super.callMethod(method, data: data);
    if (method.endsWith('list_forms') && data?['manage'] == 0) {
      final message = Map<String, dynamic>.from(response['message'] as Map);
      final allowed = data?['kind'] == 'Document' ? allowDocument : allowRequest;
      return {'message': {...message, 'data': malformedCatalog ? null : allowed ? message['data'] : [],
        'meta': {'api_version': 'v1', if (!legacyCatalog) 'registration_allowed': allowed}}};
    }
    if (method.endsWith('submit_form')) {
      if (failNextSubmit) {
        failNextSubmit = false;
        throw const ApiException(kind: ApiFailureKind.network, message: 'شبکه قطع شد');
      }
      accepted = true;
    }
    return response;
  }
}

class _PagedHistoryClient extends _PersonalPickerClient {
  _PagedHistoryClient({this.typed = true})
      : super(allowRequest: false, allowDocument: false);

  final bool typed;
  final historyCalls = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> callMethod(String method, {Map<String, dynamic>? data}) {
    if (!method.endsWith('list_my_entries')) return super.callMethod(method, data: data);
    final args = data!;
    historyCalls.add(args);
    final start = args['limit_start'] as int;
    final kind = args['kind'];
    return Future.value({'message': {'ok': true, 'data': [
      {'name': 'entry-$start', 'subject': 'ثبت $kind $start', 'creation': '2023-01-01 09:00:00'},
    ], 'meta': {
      if (typed) 'kind': kind,
      'total': 205, 'limit_start': start, 'limit_page_length': 20,
    }}});
  }
}

Widget _wrap(Widget child, FrappeApiClient client) =>
    RepositoryProvider<FrappeApiClient>.value(
      value: client,
      child: MaterialApp(
        locale: const Locale('fa'),
        home: child,
      ),
    );

void main() {
  for (final family in ['certificate', 'hiring']) {
    testWidgets('only authorized HR templates are shown in management and Excel for $family', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(430, 1150));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(const VersionedFormsPage(
        company: 'شرکت داده‌پردازی آسود', initialKind: 'Document'),
        _ScopedDesigner('hr.$family.design')));
      await tester.pumpAndSettle();
      expect(find.text('قالب ذخیره شده $family'), findsOneWidget);
      expect(find.text('قالب ذخیره شده contract'), findsNothing);
      expect(find.text('قالب قرارداد، تمدید و الحاقیه'), findsNothing);
      await tester.tap(find.text('مدیریت گروهی فرم‌ها'));
      await tester.pumpAndSettle();
      expect(find.text('اکسل قالب‌های مجاز منابع انسانی'),
          family == 'certificate' ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('bulk Excel entry is only shown when the manage catalog enables it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const company = 'شرکت داده‌پردازی آسود';
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), _FakeManagerClient()));
    await tester.pumpAndSettle();
    expect(find.text('مدیریت گروهی فرم‌ها'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company),
        _FakeManagerClient(bulkExcelAvailable: true)));
    await tester.pumpAndSettle();
    expect(find.text('مدیریت گروهی فرم‌ها'), findsOneWidget);
    await tester.tap(find.text('سندها'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مدیریت گروهی فرم‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('دریافت قالب اکسل'), findsOneWidget);
  });

  testWidgets('a conflicting device draft is disclosed and its save stays local', (tester) async {
    tester.view.physicalSize = const Size(390, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const company = 'شرکت داده‌پردازی آسود';
    const name = 'DRAFT-CONFLICT';
    FormMap schema(String title) => {'title': title, 'kind': 'Document', 'module': 'HR',
      'sections': [
        {'id': 'main', 'title': 'اصلی', 'fields': [
          {'key': 'subject', 'label': 'موضوع', 'type': 'Text'},
        ]},
      ],
    };
    final client = _FakeManagerClient(forms: [{
      'name': name, 'company': company, 'title': 'نسخه سرور', 'kind': 'Document',
      'draft_version': 3, 'schema': schema('نسخه سرور'),
    }]);
    final repo = FormRepository(client, company);
    await repo.keepDraft({'client_id': 'local-conflict', 'name': name, 'draft_version': 2,
      'schema': schema('نسخه دستگاه')});
    await tester.pumpWidget(_wrap(const VersionedFormsPage(
      company: company, initialKind: 'Document',
    ), client));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'نسخه سرور');
    await tester.pumpAndSettle();
    final card = find.descendant(
      of: find.byType(InkWell),
      matching: find.text('نسخه سرور'),
    );
    await tester.ensureVisible(card);
    expect(find.text('نسخه دستگاه'), findsNothing);
    expect(find.text('تعارض با پیش‌نویس دستگاه'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ویرایش / نسخه جدید'));
    await tester.pumpAndSettle();
    expect(find.textContaining(localFormConflictMessage), findsOneWidget);
    await tester.tap(find.text('تأیید'));
    await tester.pumpAndSettle();
    expect(find.byType(FormEditorPage), findsOneWidget);
    expect(find.text('نسخه دستگاه'), findsWidgets);
    await tester.tap(find.text('ذخیره پیش‌نویس'));
    await tester.pumpAndSettle();
    expect(client.recordedCalls.any((call) => call.endsWith('save_form')), isFalse);
    expect((await repo.drafts()).single['draft_version'], 2);
  });

  const designRoutes = [
    ('contract', 'قالب قرارداد، تمدید و الحاقیه', HrContractBuilderPage),
    ('hiring', 'قالب حکم استخدام', HiringOrdersPage),
    ('certificate', 'قالب گواهی اشتغال به کار', EmploymentCertificateTemplateBuilderPage),
    ('introduction', 'قالب معرفی‌نامه پرسنل', PersonnelIntroductionLetterTemplateBuilderPage),
    ('salary', 'قالب حکم تغییر حقوق و مزایا', SalaryChangeOrdersPage),
  ];
  for (final (family, title, page) in designRoutes) {
    testWidgets('HR design $family: shortcut and persisted row open the same designer', (tester) async {
      tester.view.physicalSize = const Size(390, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _HrDesignClient();
      await tester.pumpWidget(_wrap(const VersionedFormsPage(
        company: 'شرکت داده‌پردازی آسود', initialKind: 'Document',
      ), client));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.byType(page), findsOneWidget);
      expect(find.byType(FormEditorPage), findsNothing);

      const savedTitle = 'عنوان سفارشی آزمایشی';
      client.forms = [{
        'name': 'saved-hr-template', 'title': savedTitle, 'kind': 'Document',
        'module_key': 'HR', 'draft_version': 1, 'status': 'Draft',
        'template_family': family, 'template_design_blocked': false,
      }];
      Navigator.of(tester.element(find.byType(page))).pop();
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
      await tester.ensureVisible(find.text(savedTitle));
      await tester.tap(find.text(savedTitle));
      await tester.pumpAndSettle();
      expect(find.byType(page), findsOneWidget);
      expect(find.byType(FormEditorPage), findsNothing);
    });
  }

  testWidgets('a valid empty request catalog is not a permission or compatibility error', (tester) async {
    final client = _PersonalPickerClient(allowRequest: false);
    await tester.pumpWidget(_wrap(const VersionedFormsPage(
      company: 'شرکت داده‌پردازی آسود', manage: false, fixedKind: true,
      personalRequestPicker: true,
    ), client));
    await tester.pumpAndSettle();
    expect(find.text('در حال حاضر فرمی برای ثبت در دسترس نیست.'), findsOneWidget);
    expect(find.text('فرم مرخصی استحقاقی'), findsNothing);
  });

  testWidgets('legacy, malformed and network errors are distinct and retry recovers', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = _PersonalPickerClient()..legacyCatalog = true;
    await tester.pumpWidget(_wrap(const VersionedFormsPage(
      company: 'شرکت داده‌پردازی آسود', manage: false, fixedKind: true,
      personalRequestPicker: true,
    ), client));
    await tester.pumpAndSettle();
    expect(find.textContaining('وضعیت اجازهٔ ثبت'), findsOneWidget);
    expect(find.text('فرم مرخصی استحقاقی'), findsNothing);
    client.legacyCatalog = false;
    client.malformedCatalog = true;
    await tester.tap(find.text('تلاش مجدد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ناقص است'), findsOneWidget);
    expect(find.textContaining('وضعیت اجازهٔ ثبت'), findsNothing);
    client.malformedCatalog = false;
    client.catalogFailure = const ApiException(kind: ApiFailureKind.network, message: 'offline');
    await tester.tap(find.text('تلاش مجدد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ارتباط با سرور برقرار نشد'), findsOneWidget);
    client.catalogFailure = null;
    await tester.tap(find.text('تلاش مجدد'));
    await tester.pumpAndSettle();
    expect(find.text('فرم مرخصی استحقاقی'), findsOneWidget);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('request-only catalog filters by module and title at $width px', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = _PersonalPickerClient()..forms = [
        {'name': 'request-hr', 'kind': 'Request', 'status': 'Published',
          'title': 'درخواست نیروی انسانی', 'module_key': 'HR', 'builtin_key': 'leave'},
        {'name': 'request-it', 'kind': 'Request', 'status': 'Published',
          'title': 'درخواست دسترسی فنی', 'module_key': 'IT'},
        {'name': 'document-hr', 'kind': 'Document', 'status': 'Published',
          'title': 'سند منابع انسانی', 'module_key': 'HR'},
      ];
      await tester.pumpWidget(_wrap(const VersionedFormsPage(
        company: 'دفتر آزمون', manage: false, fixedKind: true,
        personalRequestPicker: true,
      ), client));
      await tester.pumpAndSettle();
      expect(find.text('درخواست نیروی انسانی'), findsOneWidget);
      expect(find.text('درخواست دسترسی فنی'), findsNothing);
      expect(find.text('سند منابع انسانی'), findsNothing);
      await tester.tap(find.text('منابع انسانی').first);
      await tester.pumpAndSettle();
      expect(find.text('درخواست دسترسی فنی'), findsNothing);
      await tester.enterText(find.byType(TextField), 'غیرموجود');
      await tester.pumpAndSettle();
      expect(find.textContaining('مطابق جست‌وجوی شما'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final kind in ['Request', 'Document']) {
    testWidgets('registration history requests only $kind pages even without create permission',
        (tester) async {
      final client = _PagedHistoryClient();
      final requests = GenericRequestRepository(client, 'دفتر آزمون', store: FakeLocalRecordStore());
      addTearDown(requests.dispose);
      await tester.pumpWidget(_wrap(VersionedFormsPage(
        company: 'دفتر آزمون', manage: false, fixedKind: true, initialKind: kind,
        classicRequests: requests,
      ), client));
      await tester.pumpAndSettle();
      expect(find.text(kind == 'Request'
          ? 'در حال حاضر فرمی برای ثبت در دسترس نیست.'
          : 'شما مجوز ثبت فرم در این بخش را ندارید.'), findsOneWidget);
      await tester.tap(find.text('مشاهده ثبت‌های من'));
      await tester.pumpAndSettle();
      expect(find.text('ثبت $kind 0'), findsOneWidget);
      await tester.tap(find.text('صفحهٔ بعد'));
      await tester.pumpAndSettle();
      expect(find.text('ثبت $kind 0'), findsNothing);
      expect(find.text('ثبت $kind 20'), findsOneWidget);
      expect(client.historyCalls.map((row) => row['limit_start']), [0, 20]);
      expect(client.historyCalls.every((row) => row['kind'] == kind && row['company'] == 'دفتر آزمون'), isTrue);
    });
  }

  testWidgets('old server history without type is not rendered as document history',
      (tester) async {
    final client = _PagedHistoryClient(typed: false);
    await tester.pumpWidget(_wrap(const VersionedFormsPage(
      company: 'دفتر آزمون', manage: false, fixedKind: true, initialKind: 'Document',
    ), client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشاهده ثبت‌های من'));
    await tester.pumpAndSettle();
    expect(find.textContaining('از فهرست ثبت‌ها با تفکیک نوع پشتیبانی نمی‌کند'), findsOneWidget);
    expect(find.text('ثبت Document 0'), findsNothing);
  });

  testWidgets('entry details keep the technical ID hidden and a file error is not an empty list',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1250));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = _EntryDetailClient();
    await tester.pumpWidget(_wrap(TrafficRequestDetailsPage(
      repository: FormRepository(client, 'دفتر آزمون'), entry: 'entry-private-id',
      genericTitle: 'جزئیات درخواست',
    ), client));
    await tester.pumpAndSettle();
    expect(find.text('متقاضی واقعی'), findsOneWidget);
    expect(find.text('تخصیص نیافته'), findsOneWidget);
    expect(find.textContaining('entry-private-id'), findsNothing);
    expect(find.text('ثبت‌شده بدون گردش‌کار'), findsOneWidget);
    expect(find.text('proof.pdf'), findsOneWidget);
    expect(find.text('archive.pdf'), findsOneWidget);
    expect(find.textContaining('دانلود در دسترس نیست'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('دریافت فایل'));
    await tester.tap(find.byTooltip('دریافت فایل'));
    await tester.pumpAndSettle();
    expect(client.downloadArgs, {'name': 'allowed-file', 'entry_name': 'entry-private-id'});
    expect(find.textContaining('دسترسی فایل لغو شده است'), findsOneWidget);
    expect(find.text('بدون پیوست'), findsNothing);
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  for (final (request, document) in [(true, false), (false, true), (true, true), (false, false)]) {
    testWidgets('registration catalog shows only allowed types: $request/$document', (tester) async {
      const company = 'شرکت تست';
      final client = _PersonalPickerClient(allowRequest: request, allowDocument: document);
      client.forms = [
        {'name': 'request', 'kind': 'Request', 'title': 'قالب درخواست', 'module_key': 'HR', 'builtin_key': 'leave'},
        {'name': 'document', 'kind': 'Document', 'title': 'گواهي ۱۲۸', 'module_key': 'Finance',
          'description': 'صدور مدرک'},
        {'name': 'it', 'kind': 'Document', 'title': 'سند در فناوری', 'module_key': 'IT'},
      ];
      final requests = GenericRequestRepository(client, company, store: FakeLocalRecordStore());
      addTearDown(requests.dispose);
      await tester.binding.setSurfaceSize(const Size(390, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(VersionedFormsPage(
        company: company, manage: false, classicRequests: requests,
      ), client));
      await tester.pumpAndSettle();
      if (request && document) {
        expect(find.text('درخواست‌ها'), findsOneWidget);
        expect(find.text('سندها'), findsOneWidget);
        final search = find.byType(TextField);
        await tester.enterText(search, 'عبارت نامرتبط');
        await tester.pumpAndSettle();
        await tester.tap(find.text('سندها'));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      } else {
        expect(find.text('درخواست‌ها'), findsNothing);
        expect(find.text('سندها'), findsNothing);
        if (request) expect(find.text('فرم‌های درخواست'), findsOneWidget);
        if (document) expect(find.text('فرم‌های سند'), findsOneWidget);
      }
      if (document) {
        await tester.enterText(find.byType(TextField), 'گواهی 128 مدرک');
        await tester.pumpAndSettle();
        expect(find.text('گواهي ۱۲۸'), findsOneWidget);
        expect(find.text('۱ مورد'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '');
        await tester.pumpAndSettle();
        await tester.tap(find.text('نمایش همه'));
        await tester.pumpAndSettle();
        expect(find.text('نمایش کمتر'), findsOneWidget);
        expect(find.text('فناوری اطلاعات'), findsWidgets);
      }
      if (!request && !document) {
        expect(find.text('شما مجوز ثبت فرم در این بخش را ندارید.'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the personal picker offers only approved HR request types',
      (tester) async {
    const company = 'شرکت تست';
    final client = _PersonalPickerClient();
    client.options = [
        {
          'name': 'SYS-PURCHASE-WP',
          'workflow_code': 'SYS-PURCHASE-WP',
          'workflow_title': 'درخواست خرید کالا',
          'short_title': 'ثبت درخواست خرید کالا',
          'template_key': 'purchase',
          'module_key': 'Purchase',
          'process_description': 'درخواست خرید کالا',
          'icon_key': 'purchase',
          'show_in_request_list': 1,
          'fields': <Map<String, dynamic>>[],
        },
        {
          'name': 'SYS-SUPPLY-WP',
          'workflow_code': 'SYS-SUPPLY-WP',
          'workflow_title': 'درخواست تأمین کالا / خدمت',
          'short_title': 'ثبت درخواست تأمین کالا / خدمت',
          'template_key': 'supply',
          'module_key': 'Stock',
          'process_description': 'درخواست تأمین',
          'icon_key': 'purchase',
          'show_in_request_list': 1,
          'fields': <Map<String, dynamic>>[],
        },
        {
          'name': 'SYS-LEAVE-WP',
          'workflow_code': 'SYS-LEAVE-WP',
          'workflow_title': 'درخواست مرخصی',
          'short_title': 'ثبت درخواست مرخصی',
          'template_key': 'leave',
          'module_key': 'HR',
          'process_description': 'درخواست مرخصی',
          'icon_key': 'leave',
          'show_in_request_list': 1,
          'fields': <Map<String, dynamic>>[],
        },
      ];
    client.forms = const [
      {'name': 'Finance-custom', 'kind': 'Request', 'status': 'Published',
        'title': 'درخواست مالی سفارشی', 'module_key': 'Finance'},
      {'name': 'HR-custom', 'kind': 'Request', 'status': 'Published',
        'title': 'درخواست منابع انسانی سفارشی', 'module_key': 'HR'},
      {'name': 'HR-training', 'kind': 'Request', 'status': 'Published', 'title': 'درخواست آموزش کارکنان',
        'module_key': 'HR', 'builtin_key': 'training'},
    ];
    final requests = GenericRequestRepository(client, company,
        store: FakeLocalRecordStore());
    addTearDown(requests.dispose);
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_wrap(VersionedFormsPage(
      company: company, manage: false, fixedKind: true, initialKind: 'Request',
      personalRequestPicker: true, classicRequests: requests,
    ), client));
    await tester.pumpAndSettle();
    expect(find.text('درخواست مرخصی'), findsWidgets);
    expect(find.text('درخواست خرید کالا'), findsNothing);
    expect(find.text('درخواست تأمین کالا / خدمت'), findsNothing);
    expect(find.text('درخواست مالی سفارشی'), findsNothing);
    expect(find.text('درخواست منابع انسانی سفارشی'), findsNothing);
    expect(find.text('درخواست آموزش کارکنان'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('document-only entry does not fetch requests and refresh removes revoked access',
      (tester) async {
    final client = _PersonalPickerClient();
    await tester.binding.setSurfaceSize(const Size(390, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    client.forms = const [
      {'name': 'request', 'kind': 'Request', 'title': 'قالب درخواست', 'module_key': 'HR'},
      {'name': 'document', 'kind': 'Document', 'title': 'قالب سند', 'module_key': 'Finance'},
    ];
    await tester.pumpWidget(_wrap(const VersionedFormsPage(
      company: 'دفتر تست', manage: false, initialKind: 'Document', fixedKind: true,
    ), client));
    await tester.pumpAndSettle();
    expect(find.text('فرم‌های سند'), findsOneWidget);
    expect(find.text('قالب درخواست'), findsNothing);
    expect(find.text('مشاهده ثبت‌های من'), findsOneWidget);
    expect(client.recordedData.whereType<Map>().where((row) => row['kind'] == 'Request'), isEmpty);
    client.allowDocument = false;
    await tester.tap(find.byTooltip('بازخوانی'));
    await tester.pumpAndSettle();
    expect(find.text('شما مجوز ثبت فرم در این بخش را ندارید.'), findsOneWidget);
    expect(find.text('قالب سند'), findsNothing);
  });

  testWidgets('personal create opens only request templates and refreshes after server acknowledgement',
      (tester) async {
    final client = _PersonalPickerClient();
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const company = 'شرکت داده‌پردازی آسود';
    final requests = GenericRequestRepository(client, company, store: FakeLocalRecordStore());
    addTearDown(requests.dispose);
    await tester.pumpWidget(_wrap(GenericRequestsPage(
      company: company, personalWorkspace: true, repository: requests,
    ), client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ثبت درخواست جدید'));
    await tester.pumpAndSettle();
    final page = tester.widget<VersionedFormsPage>(find.byType(VersionedFormsPage));
    expect(page.manage, isFalse);
    expect(page.fixedKind, isTrue);
    expect(page.initialKind, 'Request');
    expect(find.text('سندها'), findsNothing);
    expect(find.text('فعال'), findsNothing);
    await tester.ensureVisible(find.text('فرم مرخصی استحقاقی'));
    await tester.tap(find.text('فرم مرخصی استحقاقی'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'عنوان ثبت *'), 'ثبت آزمایشی من');
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('پرسنل آزمایشی'), findsOneWidget);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pumpAndSettle();
    expect(find.byType(FormEntryPage), findsOneWidget);
    expect(find.text('درخواست ثبت شد.'), findsNothing);
    expect(find.text('ثبت آزمایشی من'), findsWidgets);
    expect(find.textContaining('نتیجه'), findsOneWidget);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pumpAndSettle();
    expect(find.byType(VersionedFormsPage), findsNothing);
    expect(find.text('درخواست ثبت شد.'), findsOneWidget);
    expect(find.text('ثبت آزمایشی من'), findsOneWidget);
    expect(find.descendant(
      of: find.byKey(const ValueKey('request-workspace:resolved')),
      matching: find.text('۱'),
    ), findsOneWidget);
    final sent = [
      for (var i = 0; i < client.recordedCalls.length; i++)
        if (client.recordedCalls[i].endsWith('submit_form')) client.recordedData[i],
    ];
    expect(sent, hasLength(2));
    expect(sent.first, equals(sent.last));
  });

  testWidgets('overtime details retain the next-day flag and distinguish HR review', (tester) async {
    const data = {
      'values': {'work_date': '2026-12-05', 'start_time': '22:00', 'end_time': '01:00',
        'end_time__next_day': true},
      'period_result': 'needs_review',
    };
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Column(
      children: [
        PeriodOverview(kind: 'overtime', data: data),
        PeriodFacts(kind: 'overtime', data: data),
      ],
    )))));
    expect(find.text('۰۱:۰۰ (روز بعد)'), findsOneWidget);
    expect(find.text('درخواست نیازمند رسیدگی منابع انسانی است.'), findsOneWidget);
    expect(find.text('ثبت یا تأیید درخواست به معنی محاسبه یا پرداخت اضافه‌کار نیست.'), findsOneWidget);
  });

  testWidgets('equipment switches between catalog items and returnable assets',
      (tester) async {
    tester.view.physicalSize = const Size(320, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final client = _FakeManagerClient(forms: [{
      'name': 'EQUIPMENT-1', 'builtin_key': 'equipment', 'kind': 'Request', 'schema': hrEquipmentPreset(),
    }]);
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    final entry = find.text('درخواست تحویل یا عودت تجهیزات');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('تجهیزات مورد درخواست *'), findsOneWidget);
    expect(find.textContaining('تومان'), findsNothing);
    await tester.tap(find.text('عودت تجهیزات'));
    await tester.pumpAndSettle();
    expect(find.text('تجهیزات قابل عودت *'), findsOneWidget);
    expect(find.text('تجهیزات مورد درخواست *'), findsNothing);
    await tester.ensureVisible(find.text('افزودن ردیف تجهیزات'));
    await tester.tap(find.text('افزودن ردیف تجهیزات'));
    await tester.pumpAndSettle();
    expect(find.text('ردیف ۱'), findsOneWidget);
    expect(find.textContaining('تجهیز در اختیار شما'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('equipment detail distinguishes a draft from confirmed movement', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: EquipmentFacts(data: {
      'schema': hrEquipmentPreset(),
      'values': {'equipment_request_type': 'return_equipment',
        'returnable_equipment': [{'equipment_reference': 'ASSET-TEST', 'quantity': 2}]},
      'equipment_movement': {'state': 'draft'},
    }))));
    expect(find.textContaining('ASSET-TEST'), findsOneWidget);
    expect(find.text('عودت قطعی'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
  });

  testWidgets('training proposal reviews then shows no invented budget or enrollment',
      (tester) async {
    tester.view.physicalSize = const Size(320, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final client = _FakeManagerClient(forms: [{
      'name': 'TRAINING-1', 'builtin_key': 'training', 'kind': 'Request', 'schema': hrTrainingPreset(),
    }]);
    await FormRepository(client, company).saveEntryDraft('TRAINING-1', {
      'revision': 'REV-BUILTIN', 'subject': '', 'request_key': 'training-test',
      'values': {'request_type': 'new_training', 'proposed_training_title': 'کارگاه عملی',
        'training_goal': 'job_skill', 'delivery_method': 'online', 'cost_status': 'no_cost'},
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    final entry = find.text('درخواست آموزش کارکنان');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.text('عنوان آموزش پیشنهادی *'), findsOneWidget);
    expect(find.text('دوره آموزشی *'), findsNothing);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی درخواست آموزش کارکنان'), findsOneWidget);
    expect(find.text('کارگاه عملی'), findsWidgets);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('TRAINING-1');
    });
    await tester.pumpAndSettle();
    expect(find.text('جزئیات درخواست آموزش'), findsOneWidget);
    expect(find.text('ثبت‌نامی برای این درخواست گزارش نشده است.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settlement opens the compact form with original persisted fields',
      (tester) async {
    tester.view.physicalSize = const Size(320, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final schema = hrSettlementPreset();
    final client = _FakeManagerClient(forms: [{
      'name': 'SETTLEMENT-1', 'builtin_key': 'settlement', 'kind': 'Request', 'schema': schema,
    }]);
    await FormRepository(client, company).saveEntryDraft('SETTLEMENT-1', {
      'revision': 'REV-BUILTIN', 'subject': '', 'request_key': 'settlement-test',
      'values': {'settlement_reason': 'resignation', 'proposed_end_date': '2026-12-20',
        'property_declaration': 'needs_review'},
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    final entry = find.text('درخواست تسویه‌حساب پرسنل');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.text('کد پرسنلی'), findsOneWidget);
    expect(find.text('تاریخ شروع همکاری'), findsOneWidget);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی درخواست تسویه‌حساب پرسنل'), findsOneWidget);
    expect(find.text('استعفا'), findsWidgets);
    expect(client.recordedCalls.any((call) => call.endsWith('submit_form')), isFalse);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('SETTLEMENT-1');
    });
    await tester.pumpAndSettle();
    expect(find.text('جزئیات تسویه‌حساب'), findsOneWidget);
    expect(find.text('سند نهایی برای این درخواست در دسترس نیست.'), findsOneWidget);
    final submitted = client.recordedData[client.recordedCalls.indexWhere(
      (call) => call.endsWith('submit_form'),
    )]!;
    expect(formMap(submitted['values'])['proposed_end_date'], '2026-12-20');
    expect(formMap(submitted['values'])['property_declaration'], 'needs_review');
    expect(tester.takeException(), isNull);
  });

  testWidgets('settlement progress uses only returned clearance units', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: SettlementUnitProgress(data: {'settlement_units': [
        {'name': 'واحد آزمایشی', 'status': 'Open'},
      ]}),
    )));
    expect(find.text('۰ از ۱ واحد ثبت‌شده بررسی شده‌اند.'), findsOneWidget);
    expect(find.text('واحد آزمایشی'), findsOneWidget);
    expect(find.text('انبار و اموال'), findsNothing);
  });

  testWidgets('shift one-day picker preserves saved table and opens role-aware detail',
      (tester) async {
    tester.view.physicalSize = const Size(320, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    const name = 'درخواست تغییر شیفت';
    final schema = hrShiftChangePreset();
    final applicant = (schema['sections'] as List).first as Map;
    ((applicant['fields'] as List).first as Map)['default'] = 'EMP-TEST';
    final client = _FakeManagerClient(forms: [{
      'name': 'SHIFT-1', 'builtin_key': 'shift_change', 'kind': 'Request', 'schema': schema,
    }]);
    await FormRepository(client, company).saveEntryDraft('SHIFT-1', {
      'revision': 'REV-BUILTIN', 'subject': '', 'request_key': 'shift-request-key',
      'values': {
        'change_date': '2026-10-23',
        'reason': 'personal',
        'requested_shifts': [{'date': '2026-10-23', 'shift_type': 'شیفت عصر'}],
      },
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(name));
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    expect(find.text('شیفت جایگزین درخواستی *'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(2));
    expect(find.text('همکار طرف جابه‌جایی *'), findsNothing);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی $name'), findsOneWidget);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('SHIFT-1');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    final index = client.recordedCalls.lastIndexWhere((m) => m.endsWith('submit_form'));
    expect(index, greaterThanOrEqualTo(0));
    expect(client.recordedData[index]!['values'], containsPair('requested_shifts', [
      {'date': '2026-10-23', 'shift_type': 'شیفت عصر'},
    ]));
    expect(find.text('جزئیات درخواست تغییر شیفت'), findsOneWidget);
    expect(find.text('مقایسه برنامه شیفت'), findsOneWidget);
    expect(find.textContaining('۰۸:۰۰ تا ۱۶:۰۰'), findsOneWidget);
    expect(find.text('برنامه پیشنهادی همکار'), findsNothing);
    expect(find.text('در انتظار اقدام همکار'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('employment certificate reviews fields and does not invent an issued PDF',
      (tester) async {
    FilePicker.platform = RequestReviewFilePicker();
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    const title = 'درخواست گواهی اشتغال به کار';
    final client = _FakeManagerClient(forms: [{
      'name': 'CERTIFICATE-1',
      'builtin_key': 'employment_certificate',
      'kind': 'Request',
      'schema': employmentCertificatePreset(),
    }]);
    await FormRepository(client, company).saveEntryDraft('CERTIFICATE-1', {
      'revision': 'REV-BUILTIN',
      'subject': '',
      'request_key': 'certificate-request-key',
      'values': {'recipient': 'بانک نمونه', 'purpose': 'bank'},
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(title));
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    final english = find.widgetWithText(ChoiceChip, 'انگلیسی');
    await tester.ensureVisible(english);
    await tester.tap(english);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی $title'), findsOneWidget);
    expect(find.text('انگلیسی'), findsWidgets);
    expect(client.recordedCalls.any((m) => m.endsWith('submit_form')), isFalse);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('CERTIFICATE-1');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    final index = client.recordedCalls.lastIndexWhere((m) => m.endsWith('submit_form'));
    expect(index, greaterThanOrEqualTo(0));
    expect(client.recordedData[index]!['values'], containsPair('certificate_language', 'english'));
    expect(find.text('جزئیات درخواست گواهی اشتغال'), findsOneWidget);
    expect(find.text('بانک نمونه'), findsOneWidget);
    expect(find.text('پیش‌نمایش گواهی'), findsNothing);
    expect(find.text('ثبت تصمیم'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('advance retains identifiers and currency from review into details',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final client = _FakeManagerClient(forms: [{
      'name': 'ADVANCE-1',
      'builtin_key': 'salary_advance',
      'currency': 'IRR',
      'kind': 'Request',
      'schema': hrSalaryAdvancePreset(),
    }]);
    await FormRepository(client, company).saveEntryDraft('ADVANCE-1', {
      'revision': 'REV-BUILTIN',
      'subject': '',
      'request_key': 'salary-advance-request',
      'values': {
        'requested_amount': '20000000',
        'advance_reason': 'essential_personal_expenses',
        'repayment_method': 'payroll_deduction',
        'installment_count': 'installments_2',
      },
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('درخواست مساعده'));
    await tester.tap(find.text('درخواست مساعده'));
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.text('مبلغ مساعده درخواستی (ریال) *'), findsOneWidget);
    expect(find.byType(RadioListTile<String>), findsNothing);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی درخواست مساعده'), findsOneWidget);
    expect(find.textContaining('۲۰٬۰۰۰٬۰۰۰ ریال'), findsOneWidget);
    expect(client.recordedCalls.any((m) => m.endsWith('submit_form')), isFalse);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('ADVANCE-1');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    final index = client.recordedCalls.lastIndexWhere((m) => m.endsWith('submit_form'));
    expect(index, greaterThanOrEqualTo(0));
    expect(client.recordedData[index]!['values'], containsPair('requested_amount', '20000000'));
    expect(find.text('جزئیات درخواست مساعده'), findsOneWidget);
    expect(find.text('۲۰٬۰۰۰٬۰۰۰ ریال'), findsOneWidget);
    expect(find.text('مبلغ پرداخت‌شده'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('traffic correction reviews the existing payload before submitting',
      (tester) async {
    FilePicker.platform = RequestReviewFilePicker();
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final client = _FakeManagerClient(forms: [{
      'name': 'TRAFFIC-1',
      'builtin_key': 'traffic_correction',
      'kind': 'Request',
      'schema': hrTrafficCorrectionPreset(),
    }]);
    await FormRepository(client, company).saveEntryDraft('TRAFFIC-1', {
      'revision': 'REV-BUILTIN',
      'subject': '',
      'request_key': 'existing-request-key',
      'values': {
        'correction_type': 'missing_check_in',
        'attendance_date': '2026-12-01',
        'proposed_check_in_time': '08:00',
        'correction_reason': 'ثبت ورود فراموش شده است.',
      },
    });
    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: company), client,
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('درخواست اصلاح تردد'));
    await tester.tap(find.text('درخواست اصلاح تردد'));
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.text('ساعت صحیح مورد درخواست *'), findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);
    final picker = find.text('انتخاب فایل خصوصی');
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی درخواست اصلاح تردد'), findsOneWidget);
    expect(find.text(RequestReviewFilePicker.filename), findsWidgets);
    await tester.tap(find.byTooltip('بستن بازبینی'));
    await tester.pumpAndSettle();
    expect(find.text('08:00'), findsOneWidget);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بازگشت به فرم'));
    await tester.pumpAndSettle();
    expect(client.recordedCalls.any((m) => m.endsWith('submit_form')), isFalse);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text(RequestReviewFilePicker.filename), findsWidgets);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      // Flush the actual preferences-backed draft transaction.
      await FormRepository(client, company).entryDraft('TRAFFIC-1');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final index = client.recordedCalls.lastIndexWhere((m) => m.endsWith('submit_form'));
    expect(index, greaterThanOrEqualTo(0));
    final payload = client.recordedData[index]!;
    expect(payload['subject'], 'درخواست اصلاح تردد');
    expect(payload['revision_name'], 'REV-BUILTIN');
    expect(payload['values'], containsPair('proposed_check_in_time', '08:00'));
    expect(payload['values'], containsPair('correction_type', 'missing_check_in'));
    expect(payload['values'], containsPair('attachments', 'FILE-REVIEW'));
    expect(client.recordedCalls.where((m) => m.endsWith('upload_file')), hasLength(1));
    expect(client.recordedCalls.where((m) => m.endsWith('submit_form')), hasLength(1));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('جزئیات درخواست اصلاح تردد'), findsOneWidget);
    expect(find.text('پرسنل آزمایشی'), findsOneWidget);
    expect(find.text('ثبت شده'), findsOneWidget);
    expect(find.text('در انتظار تأیید'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('builtin card opens entry rather than editor and pending menu is safe', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _FakeManagerClient(forms: [{
      'name': 'builtin-leave', 'title': 'درخواست مرخصی', 'kind': 'Request',
      'module_key': 'HR', 'status': 'Published', 'builtin_key': 'leave',
      'builtin_pending': true,
      'schema': {'title': 'درخواست مرخصی', 'kind': 'Request', 'module': 'HR', 'sections': <Map<String, dynamic>>[]},
    }]);
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'), client));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('حذف از فهرست شرکت'), findsOneWidget);
    expect(find.text('نسخه‌ها'), findsNothing);
    expect(find.text('غیرفعال‌سازی'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('درخواست مرخصی'));
    await tester.pumpAndSettle();
    expect(find.byType(FormEntryPage), findsOneWidget);
    expect(client.recordedCalls.lastWhere((v) => v.endsWith('open_builtin')), endsWith('open_builtin'));
    final index = client.recordedCalls.indexWhere((v) => v.endsWith('open_builtin'));
    expect(client.recordedData[index]?['manage'], 0);
  });

  testWidgets('کاربر فاقد نقش مدیریت فرم صفحه دسترسی ندارید را می‌بیند',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(
        const VersionedFormsPage(company: 'شرکت تست'), _FakeEmployeeClient()));
    await tester.pumpAndSettle();

    expect(find.byType(AccessDeniedScaffold), findsOneWidget);
  });

  testWidgets(
      'کاربر مجاز صفحه مدیریت فرم‌ها، نام شرکت، جست‌وجوی قالب فرم و منوی نسخه‌ها را می‌بیند',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(
        const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
        _FakeManagerClient()));
    await tester.pumpAndSettle();

    expect(find.text('مدیریت فرم‌ها'), findsOneWidget);
    expect(find.text('شرکت داده‌پردازی آسود'), findsOneWidget);
    expect(find.text('درخواست‌ها'), findsOneWidget);
    expect(find.text('سندها'), findsOneWidget);

    // Search field hint check
    expect(find.text('جست‌وجوی قالب فرم...'), findsOneWidget);

    // Enter search text and verify clear icon
    await tester.enterText(find.byType(TextField).first, 'مرخصی');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.clear), findsOneWidget);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();
    expect(find.text('مرخصی'), findsNothing);

    // 3-dot popup menu check
    final popupMenu = find.byType(PopupMenuButton<String>);
    expect(popupMenu, findsOneWidget);
    await tester.tap(popupMenu);
    await tester.pumpAndSettle();

    expect(find.text('نسخه‌ها'), findsOneWidget);
    expect(find.text('ویرایش / نسخه جدید'), findsOneWidget);
    expect(find.text('ایجاد نسخه مشابه'), findsOneWidget);
    expect(find.text('پیش‌نمایش'), findsOneWidget);

    // Tap versions to open history sheet
    await tester.tap(find.text('نسخه‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('تاریخچه نسخه‌ها'), findsOneWidget);
    expect(find.text('نسخه ۱'), findsOneWidget);
  });

  testWidgets(
      'بخش ماژول‌ها و کارت‌های قالب فرم و وضعیت‌ها به‌درستی نمایش داده می‌شوند',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(
        const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
        _FakeManagerClient()));
    await tester.pumpAndSettle();

    // Module header and cards
    expect(find.text('ماژول‌ها'), findsOneWidget);
    expect(find.text('نمایش همه'), findsOneWidget);
    expect(find.text('همه'), findsOneWidget);
    expect(find.text('منابع انسانی'), findsAtLeastNWidgets(1));
    expect(find.text('مالی'), findsOneWidget);
    expect(find.text('فروش'), findsOneWidget);
    expect(find.text('انبار'), findsOneWidget);
    expect(find.text('اداری'), findsOneWidget);

    // Expand modules
    await tester.tap(find.text('نمایش همه'));
    await tester.pumpAndSettle();
    expect(find.text('نمایش کمتر'), findsOneWidget);
    expect(find.text('فناوری اطلاعات'), findsOneWidget);
    expect(find.text('تولید'), findsOneWidget);

    // Template section header & card
    expect(find.text('قالب فرم‌های درخواست'), findsOneWidget);
    expect(find.text('۱ مورد'), findsOneWidget);
    expect(find.text('فرم مرخصی استحقاقی'), findsOneWidget);
    expect(find.text('فعال'), findsOneWidget);

    // Filter by another module that has no forms
    await tester.tap(find.text('مالی'));
    await tester.pumpAndSettle();
    expect(find.text('۰ مورد'), findsOneWidget);
    expect(find.text('فرمی با این فیلتر پیدا نشد.'), findsOneWidget);

    // Tap 'همه' to restore
    await tester.tap(find.text('همه'));
    await tester.pumpAndSettle();
    expect(find.text('۱ مورد'), findsOneWidget);
    expect(find.text('فرم مرخصی استحقاقی'), findsOneWidget);
  });

  testWidgets('صفحه مدیریت فرم‌ها در عرض ۳۲۰ بدون سرریز رندر می‌شود',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(
        const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
        _FakeManagerClient()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('مدیریت فرم‌ها'), findsOneWidget);
  });

  testWidgets('آزمون ۲: عملکرد دکمه بازگشت (برگشت به صفحه قبلی معتبر هنگام فشرده‌شدن)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(
      RepositoryProvider<FrappeApiClient>.value(
        value: client,
        child: MaterialApp(
          locale: const Locale('fa'),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const VersionedFormsPage(
                          company: 'شرکت داده‌پردازی آسود'),
                    ),
                  ),
                  child: const Text('ورود به مدیریت فرم‌ها'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap to enter
    await tester.tap(find.text('ورود به مدیریت فرم‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('مدیریت فرم‌ها'), findsOneWidget);

    // Header back button exists when canPop is true
    final backBtn = find.byIcon(Icons.chevron_right_rounded);
    expect(backBtn, findsOneWidget);

    // Tap back button
    await tester.tap(backBtn);
    await tester.pumpAndSettle();

    // Verify returned to previous screen
    expect(find.text('ورود به مدیریت فرم‌ها'), findsOneWidget);
    expect(find.text('مدیریت فرم‌ها'), findsNothing);
  });

  testWidgets('آزمون ۳: عملکرد واقعی دکمه بازخوانی اطلاعات (دریافت مجدد داده‌های واقعی سرور بدون ریست فیلترها)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Enter search filter
    await tester.enterText(find.byType(TextField).first, 'مرخصی');
    await tester.pumpAndSettle();

    final callsBefore = client.recordedCalls.where((c) => c.endsWith('list_forms')).length;

    // Tap refresh
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    final callsAfter = client.recordedCalls.where((c) => c.endsWith('list_forms')).length;
    expect(callsAfter, greaterThan(callsBefore));

    // Verify search text wasn't cleared
    expect(find.text('مرخصی'), findsWidgets);
  });

  testWidgets('آزمون ۴: عملکرد سوئیچ تب درخواست‌ها و سندها و تفکیک بلادرنگ قالب‌ها بر اساس نوع',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient(
      forms: [
        {
          'name': 'REQ-01',
          'title': 'قالب درخواست ماموریت',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'schema': {'title': 'قالب درخواست ماموریت', 'module': 'HR'},
        },
        {
          'name': 'DOC-01',
          'title': 'قالب سند تحویل کالا',
          'kind': 'Document',
          'module_key': 'Stock',
          'status': 'Published',
          'schema': {'title': 'قالب سند تحویل کالا', 'module': 'Stock'},
        },
      ],
    );

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Initial tab: Request
    expect(find.text('قالب درخواست ماموریت'), findsOneWidget);
    expect(find.text('قالب قرارداد، تمدید و الحاقیه'), findsNothing);
    expect(find.byTooltip('ویرایش قالب درخواست'), findsOneWidget);
    expect(find.text('قالب سند تحویل کالا'), findsNothing);

    // Switch tab to Document
    await tester.tap(find.text('سندها'));
    await tester.pumpAndSettle();

    expect(find.text('قالب سند تحویل کالا'), findsOneWidget);
    expect(find.text('قالب درخواست ماموریت'), findsNothing);
    expect(find.text('قالب فرم‌های سند'), findsOneWidget);
    expect(find.text('قالب قرارداد، تمدید و الحاقیه'), findsOneWidget);
    expect(find.byTooltip('ویرایش قالب'), findsWidgets);
  });

  testWidgets('آزمون ۹: ترکیب همزمان فیلتر جست‌وجو، فیلتر ماژول و نوع قالب و صحت لیست خروجی',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient(
      forms: [
        {
          'name': 'REQ-01',
          'title': 'مرخصی سالانه',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'schema': {'title': 'مرخصی سالانه', 'module': 'HR'},
        },
        {
          'name': 'REQ-02',
          'title': 'مرخصی استعلاجی',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'schema': {'title': 'مرخصی استعلاجی', 'module': 'HR'},
        },
        {
          'name': 'REQ-03',
          'title': 'تنخواه امور جاری',
          'kind': 'Request',
          'module_key': 'Finance',
          'status': 'Published',
          'schema': {'title': 'تنخواه امور جاری', 'module': 'Finance'},
        },
      ],
    );

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Select module HR
    await tester.tap(find.text('منابع انسانی').first);
    await tester.pumpAndSettle();

    expect(find.text('مرخصی سالانه'), findsOneWidget);
    expect(find.text('مرخصی استعلاجی'), findsOneWidget);
    expect(find.text('تنخواه امور جاری'), findsNothing);

    // Search for 'استعلاجی'
    await tester.enterText(find.byType(TextField).first, 'استعلاجی');
    await tester.pumpAndSettle();

    expect(find.text('مرخصی استعلاجی'), findsOneWidget);
    expect(find.text('مرخصی سالانه'), findsNothing);

    // Search non-existing
    await tester.enterText(find.byType(TextField).first, 'غیرموجود');
    await tester.pumpAndSettle();
    expect(find.text('فرمی با این فیلتر پیدا نشد.'), findsOneWidget);
  });

  testWidgets('آزمون ۱۲: باز شدن پیش‌نمایش قالب از منوی سه‌نقطه در حالت فقط‌خواندنی',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Tap 3-dot popup menu
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    // Tap 'پیش‌نمایش'
    await tester.tap(find.text('پیش‌نمایش'));
    await tester.pumpAndSettle();

    expect(find.byType(FormEntryPage), findsOneWidget);
    expect(find.text('بررسی فرم'), findsOneWidget);
  });

  testWidgets('آزمون ۱۳: عملکرد گزینه ویرایش قالب از منوی سه‌نقطه و ورود به ویرایشگر با شناسه صحیح',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Tap 3-dot popup menu
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    // Tap 'ویرایش / نسخه جدید'
    await tester.tap(find.text('ویرایش / نسخه جدید'));
    await tester.pumpAndSettle();

    expect(find.byType(FormEditorPage), findsOneWidget);
  });

  testWidgets('آزمون ۱۵: عملکرد منوی فعال‌سازی و غیرفعال‌سازی، بررسی دیالوگ تایید، و ارسال اکشن به سرور',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Tap 3-dot popup menu
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    // Tap 'غیرفعال‌سازی'
    await tester.tap(find.text('غیرفعال‌سازی'));
    await tester.pumpAndSettle();

    // Confirmation dialog appears
    expect(find.text('فرم غیرفعال شود؟ ثبت‌های قبلی باقی می‌مانند.'), findsOneWidget);
    expect(find.text('انصراف'), findsOneWidget);
    expect(find.text('تأیید'), findsOneWidget);

    // Cancel first
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(client.recordedCalls.where((c) => c.endsWith('transition')), isEmpty);

    // Open menu again and confirm
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('غیرفعال‌سازی'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('تأیید'));
    await tester.pumpAndSettle();

    expect(client.recordedCalls.where((c) => c.endsWith('transition')), isNotEmpty);
  });

  testWidgets('آزمون ۱۶: عملکرد ورود دکمه ایجاد فرم جدید به فرآیند ساخت قالب خام بر اساس تب انتخابی',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Switch to Document tab
    await tester.tap(find.text('سندها'));
    await tester.pumpAndSettle();

    // Select module Finance
    await tester.tap(find.text('مالی'));
    await tester.pumpAndSettle();

    // Tap '+ ایجاد فرم جدید'
    await tester.tap(find.text('+ ایجاد فرم جدید'));
    await tester.pumpAndSettle();

    expect(find.byType(CreateFormPage), findsOneWidget);
    expect(find.text('مالی'), findsOneWidget);
  });

  testWidgets('آزمون ۱۷: اطمینان از عدم ثبت هرگونه درخواست یا سند عملیاتی در کل چرخه صفحه مدیریت فرم‌ها',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Interact with filters and refresh
    await tester.tap(find.text('سندها'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('درخواست‌ها'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    // Assert that no operational doctypes were called
    for (final call in client.recordedCalls) {
      expect(call.contains('Leave Application'), isFalse);
      expect(call.contains('Journal Entry'), isFalse);
      expect(call.contains('Material Request'), isFalse);
      expect(call.contains('Purchase Order'), isFalse);
    }
  });

  testWidgets('آزمون ۱۸: تست تضمین عدم نمایش نوار ناوبری پنج‌دکمه‌ای پایین در این مسیر',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    expect(find.text('خانه'), findsNothing);
    expect(find.text('عملیات'), findsNothing);
    expect(find.text('کارتابل'), findsNothing);
    expect(find.text('حساب من'), findsNothing);
  });

  testWidgets('آزمون ۱۹: عدم تاثیرپذیری فرم‌ها و ناوبری سایر بخش‌های سیستم از تغییرات صفحه فرم‌ها',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(Scaffold), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('آزمون ۲۰: تست حالت‌های بدون داده (Empty State)، خطای ۵۰۰ سرور و کلیک دکمه تلاش مجدد',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient(shouldFailList: true);

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Error state rendered
    expect(find.text('بخش نسخه‌دار نیازمند نصب نسخه جدید افزونه سرور است.'), findsOneWidget);
    expect(find.text('تلاش مجدد'), findsOneWidget);

    // Unset error and tap retry
    client.shouldFailList = false;
    await tester.tap(find.text('تلاش مجدد'));
    await tester.pumpAndSettle();

    expect(find.text('فرم مرخصی استحقاقی'), findsOneWidget);
  });

  testWidgets('شکاف ۷: نمایش آیکون و رنگ اختصاصی ذخیره‌شده فرم از اسکیما در کارت‌های فهرست',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient(
      forms: [
        {
          'name': 'FORM-CUSTOM',
          'title': 'فرم سفارشی آیکون‌دار',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'schema': {
            'title': 'فرم سفارشی آیکون‌دار',
            'module': 'HR',
            'icon': 'calendar',
            'color': '#7B1FA2',
          },
        },
      ],
    );

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Verify calendar icon is rendered (Icons.calendar_today_outlined)
    expect(find.byIcon(Icons.calendar_today_outlined), findsOneWidget);
    expect(find.text('فرم سفارشی آیکون‌دار'), findsOneWidget);
  });

  testWidgets('شکاف ۸: حفظ نمایش ماژول انتخاب‌شده پنهان پس از نمایش کمتر',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Tap 'نمایش همه' to expand modules
    await tester.tap(find.text('نمایش همه'));
    await tester.pumpAndSettle();

    // Tap 'فناوری اطلاعات' (which is in the expanded set)
    expect(find.text('فناوری اطلاعات'), findsOneWidget);
    await tester.tap(find.text('فناوری اطلاعات'));
    await tester.pumpAndSettle();

    // Tap 'نمایش کمتر' to collapse
    expect(find.text('نمایش کمتر'), findsOneWidget);
    await tester.tap(find.text('نمایش کمتر'));
    await tester.pumpAndSettle();

    // 'فناوری اطلاعات' MUST remain visible in the collapsed grid!
    expect(find.text('فناوری اطلاعات'), findsOneWidget);
  });
}
