import 'package:asoud_erp/features/hr/data/personnel_introduction_letter_repository.dart';
import 'package:asoud_erp/core/widgets/template_text.dart';
import 'package:asoud_erp/features/form_builder/form_editor/design/designer_shell.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_introduction_letter_form_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_introduction_letter_preview_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_introduction_letter_template_builder_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_introduction_letters_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/form_builder/forms_page.dart';

class _DesignClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
    userId: 'hr@example.test', fullName: 'HR', roles: ['HR Manager'], company: 'دفتر آزمایشی');

  @override
  Future<Map<String, dynamic>> callMethod(String method, {Map<String, dynamic>? data}) async {
    if (method.endsWith('list_forms')) {
      return {'message': {'ok': true, 'data': <Map<String, dynamic>>[], 'meta': {'api_version': 'v1'}}};
    }
    throw StateError('Unexpected method: $method');
  }
}

Widget _wrapWithRtl(Widget child, {PersonnelIntroductionLetterRepository? repo, double width = 390}) {
  return MaterialApp(
    builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: MediaQuery(
        data: MediaQueryData(size: Size(width, 844)),
        child: RepositoryProvider<PersonnelIntroductionLetterRepository>(
          create: (_) => repo ?? FakePersonnelIntroductionLetterRepository(),
          child: child,
        ),
      ),
    ),
  );
}

class _RetryFinalizationRepository extends FakePersonnelIntroductionLetterRepository {
  final keys = <String>[];

  @override
  Future<PersonnelIntroductionLetterDetail> finalizeLetter({
    required String name,
    required int revision,
    required String requestKey,
  }) async {
    keys.add(requestKey);
    throw Exception('connection lost');
  }
}

class _OperationalRepository extends FakePersonnelIntroductionLetterRepository {
  @override
  Future<PersonnelIntroductionTemplate> getTemplate({required String company}) async =>
      PersonnelIntroductionTemplate.fromMap({
        'name': 'template', 'revision': 1, 'status': 'Published',
        'clauses': <Map<String, dynamic>>[],
      });
}

class _PendingWorkflowRepository extends FakePersonnelIntroductionLetterRepository {
  PersonnelIntroductionLetterDetail _detail(String status) => PersonnelIntroductionLetterDetail.fromMap({
    'name': 'INTRO-DRAFT-1', 'id': 'INTRO-DRAFT-1', 'company': 'شرکت نمونه',
    'employee': 'HR-EMP-1', 'employee_name': 'نام پرسنل', 'employee_number': '125',
    'recipient_type': 'bank', 'recipient_name': '', 'bank_name': 'بانک ملت', 'branch_name': '',
    'recipient_text': 'بانک ملت', 'purpose': 'افتتاح حساب', 'validity_date': '', 'notes': '',
    'number': '—', 'issue_date': '—', 'revision': status == 'Draft' ? 1 : 2, 'template_version': 1,
    'status': status, 'rendered_html': '<article>متن معرفی‌نامه</article>',
    'print_html': '<article>پیش‌نویس ـ فاقد اعتبار نهایی</article>',
    'values_snapshot': <String, dynamic>{}, 'template_snapshot': <String, dynamic>{},
    if (status == 'Pending') 'workflow_request': 'REQ-1',
    if (status == 'Pending') 'workflow_instance': 'INSTANCE-1',
  });

  @override
  Future<PersonnelIntroductionLetterDetail> getLetter({required String name}) async => _detail('Draft');

  @override
  Future<PersonnelIntroductionLetterDetail> finalizeLetter({
    required String name, required int revision, required String requestKey,
  }) async => _detail('Pending');
}

class _PersonnelCodeRepository extends FakePersonnelIntroductionLetterRepository {
  _PersonnelCodeRepository(this.code);
  final String code;

  @override
  Future<List<Map<String, dynamic>>> getEmployeeOptions({required String company}) async => [
    {'employee': 'INTERNAL-EMPLOYEE-1', 'employee_name': 'پرسنل منتخب', 'employee_number': code,
     'national_id': '', 'designation': null, 'department': null, 'work_location': '', 'date_of_joining': ''},
    {'employee': 'INTERNAL-EMPLOYEE-2', 'employee_name': 'پرسنل دیگر', 'employee_number': '246',
     'national_id': '', 'designation': null, 'department': null, 'work_location': '', 'date_of_joining': ''},
  ];
}

class _RetryDraftRepository extends FakePersonnelIntroductionLetterRepository {
  final keys = <String>[];

  @override
  Future<PersonnelIntroductionLetterDetail> saveDraft({
    required String company, required String employee, String recipientType = 'bank',
    String recipientName = '', String bankName = '', String branchName = '', String purpose = '',
    String validityDate = '', String notes = '', required String requestKey, int revision = 0, String name = '',
  }) async {
    keys.add(requestKey);
    throw Exception('connection lost');
  }
}

void main() {
  testWidgets('draft retries reuse the key created for the form', (tester) async {
    final repo = _RetryDraftRepository();
    await tester.pumpWidget(_wrapWithRtl(
      const PersonnelIntroductionLetterFormPage(company: 'شرکت نمونه', initialLetterName: 'INTRO-DRAFT-1'),
      repo: repo,
    ));
    await tester.pumpAndSettle();
    final save = find.text('ذخیره پیش‌نویس');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.keys, hasLength(2));
    expect(repo.keys.last, repo.keys.first);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('missing personnel code has a Persian fallback at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrapWithRtl(
        const PersonnelIntroductionLetterFormPage(company: 'شرکت نمونه'),
        repo: _PersonnelCodeRepository(''), width: width,
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('انتخاب'));
      await tester.pumpAndSettle();
      expect(find.textContaining('INTERNAL-EMPLOYEE'), findsNothing);
      expect(find.textContaining('اطلاعات موجود نیست'), findsWidgets);
      await tester.tap(find.descendant(of: find.byType(BottomSheet),
          matching: find.widgetWithText(ListTile, 'پرسنل منتخب')));
      await tester.pumpAndSettle();
      expect(find.text('ثبت نشده'), findsWidgets);
      expect(find.textContaining('INTERNAL-EMPLOYEE'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('personnel picker accepts Persian personnel-code digits at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrapWithRtl(
        const PersonnelIntroductionLetterFormPage(company: 'شرکت نمونه'),
        repo: _PersonnelCodeRepository('975310'), width: width,
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('انتخاب'));
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)), '۹۷۵۳۱۰');
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('پرسنل منتخب')), findsOneWidget);
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('پرسنل دیگر')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('workflow submission remains pending without another issue action at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrapWithRtl(
        const PersonnelIntroductionLetterPreviewPage(letterName: 'INTRO-DRAFT-1', company: 'شرکت نمونه'),
        repo: _PendingWorkflowRepository(), width: width,
      ));
      await tester.pumpAndSettle();
      final issue = find.text('صدور نهایی معرفی‌نامه');
      await tester.ensureVisible(issue);
      await tester.tap(issue);
      await tester.pumpAndSettle();
      expect(find.text('معرفی‌نامه برای بررسی به گردش کار ارسال شد.'), findsOneWidget);
      expect(find.text('در جریان'), findsOneWidget);
      expect(find.text('صدور نهایی معرفی‌نامه'), findsNothing);
      expect(find.text('معرفی‌نامه با موفقیت صادر و نهایی گردید.'), findsNothing);
      expect(find.text('INTRO-DRAFT-1'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('template retains the chosen existing workflow at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = FakePersonnelIntroductionLetterRepository();
      repo.template = PersonnelIntroductionTemplate.fromMap({
        ...repo.template.toMap(), 'workflow': 'WF-INTRO',
        'workflow_options': [{'name': 'WF-INTRO', 'title': 'بررسی معرفی‌نامه'}],
      });
      await tester.pumpWidget(_wrapWithRtl(
        const PersonnelIntroductionLetterTemplateBuilderPage(company: 'شرکت نمونه'), repo: repo, width: width,
      ));
      await tester.pumpAndSettle();
      final selector = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(selector);
      expect(find.text('بررسی معرفی‌نامه'), findsOneWidget);
      expect(find.text('WF-INTRO'), findsNothing);
      expect(tester.widget<DropdownButtonFormField<String>>(selector).initialValue, 'WF-INTRO');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('printing sends the exact server print payload', (tester) async {
    const channel = MethodChannel('net.nfet.printing');
    String? receivedHtml;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'convertHtml') {
        receivedHtml = (call.arguments as Map)['html'] as String;
        throw PlatformException(code: 'unavailable');
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final repo = FakePersonnelIntroductionLetterRepository();
    final server = await repo.getLetter(name: 'INTRO-DRAFT-1');
    await tester.pumpWidget(_wrapWithRtl(
      const PersonnelIntroductionLetterPreviewPage(
        letterName: 'INTRO-DRAFT-1', company: 'شرکت نمونه',
      ), repo: repo,
    ));
    await tester.pumpAndSettle();
    final printButton = find.text('چاپ / ذخیره سند');
    await tester.ensureVisible(printButton);
    await tester.tap(printButton);
    await tester.pumpAndSettle();
    expect(receivedHtml, server.printHtml);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('operational user has no template entry points at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrapWithRtl(
        const PersonnelIntroductionLettersPage(company: 'شرکت نمونه'),
        repo: _OperationalRepository(), width: width,
      ));
      await tester.pumpAndSettle();
      expect(find.text('ویرایش قالب'), findsNothing);
      expect(find.byTooltip('ویرایش قالب'), findsNothing);
      expect(find.text('＋ معرفی‌نامه جدید'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('PersonnelIntroductionLetter models', () {
    test('Template and clauses serialization roundtrip', () {
      final jsonMap = {
        'name': 'tmpl-intro-1',
        'revision': 2,
        'status': 'Published',
        'required_recipient': true,
        'required_purpose': true,
        'has_expiry': false,
        'clauses': [
          {'id': 'c1', 'title': 'بند ۱', 'body': 'متن ۱', 'enabled': true},
        ],
      };
      final tmpl = PersonnelIntroductionTemplate.fromMap(jsonMap);
      expect(tmpl.name, 'tmpl-intro-1');
      expect(tmpl.revision, 2);
      expect(tmpl.status, 'Published');
      expect(tmpl.requiredRecipient, isTrue);
      expect(tmpl.requiredPurpose, isTrue);
      expect(tmpl.hasExpiry, isFalse);
      expect(tmpl.clauses.first.id, 'c1');
      expect(tmpl.clauses.first.title, 'بند ۱');

      final serialized = tmpl.toMap();
      expect(serialized['required_recipient'], true);
      expect((serialized['clauses'] as List).length, 1);
    });

    test('Detail serialization and status labels', () {
      final detail = PersonnelIntroductionLetterDetail.fromMap({
        'name': 'INTRO-1',
        'id': 'INTRO-1',
        'company': 'شرکت الف',
        'employee': 'EMP-1',
        'employee_name': 'رضا باقری',
        'employee_number': 'EMP-1',
        'number': '۱۴۰۵-۰۲',
        'recipient_type': 'bank',
        'recipient_name': '',
        'bank_name': 'بانک سپه',
        'branch_name': 'مرکزی',
        'recipient_text': 'بانک سپه ـ شعبه مرکزی',
        'purpose': 'افتتاح حساب',
        'validity_date': '',
        'notes': '',
        'status': 'Final',
        'revision': 1,
        'template_version': 1,
        'rendered_html': '<p>متن</p>',
        'print_html': '<p>چاپ</p>',
        'issue_date': '۱۴۰۵/۰۲/۰۱',
      });
      expect(detail.employeeName, 'رضا باقری');
      expect(detail.statusLabel, 'نهایی');
      expect(detail.isFinal, isTrue);
      expect(detail.recipientText, 'بانک سپه ـ شعبه مرکزی');
    });
  });

  group('PersonnelIntroductionLettersPage UI', () {
    for (final width in [320.0, 390.0, 430.0]) {
      testWidgets('renders list and filter at width $width without overflow', (tester) async {
        final repo = FakePersonnelIntroductionLetterRepository();
        await tester.pumpWidget(_wrapWithRtl(
          const PersonnelIntroductionLettersPage(company: 'شرکت نمونه', canManageTemplate: true),
          repo: repo,
          width: width,
        ));
        await tester.pumpAndSettle();

        expect(find.text('معرفی‌نامه‌های پرسنلی'), findsOneWidget);
        expect(find.text('＋ معرفی‌نامه جدید'), findsOneWidget);
        expect(find.text('ویرایش قالب'), findsWidgets);
        expect(find.text('معرفی‌نامه ـ علی محمدی'), findsOneWidget);
        expect(find.text('معرفی‌نامه ـ سارا احمدی'), findsOneWidget);
      });
    }

    testWidgets('filtering by search updates visible list', (tester) async {
      final repo = FakePersonnelIntroductionLetterRepository();
      await tester.pumpWidget(_wrapWithRtl(
        const PersonnelIntroductionLettersPage(company: 'شرکت نمونه'),
        repo: repo,
      ));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'سارا');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('معرفی‌نامه ـ سارا احمدی'), findsOneWidget);
      expect(find.text('معرفی‌نامه ـ علی محمدی'), findsNothing);
    });
  });

  group('PersonnelIntroductionLetterFormPage UI', () {
    for (final width in [320.0, 390.0, 430.0]) {
      testWidgets('renders form fields at width $width without overflow', (tester) async {
        final repo = FakePersonnelIntroductionLetterRepository();
        await tester.pumpWidget(_wrapWithRtl(
          const PersonnelIntroductionLetterFormPage(company: 'شرکت نمونه'),
          repo: repo,
          width: width,
        ));
        await tester.pumpAndSettle();

        expect(find.text('صدور معرفی‌نامه پرسنل'), findsOneWidget);
        expect(find.text('۱. مشخصات پرسنل'), findsOneWidget);
        expect(find.text('۲. مخاطب معرفی‌نامه'), findsOneWidget);
        expect(find.text('ذخیره پیش‌نویس'), findsOneWidget);
      });
    }

    testWidgets('toggling recipient type changes fields', (tester) async {
      final repo = FakePersonnelIntroductionLetterRepository();
      await tester.pumpWidget(_wrapWithRtl(
        const PersonnelIntroductionLetterFormPage(company: 'شرکت نمونه'),
        repo: repo,
      ));
      await tester.pumpAndSettle();

      expect(find.text('نام بانک *'), findsOneWidget);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();

      await tester.tap(find.text('سازمان / اداره').last);
      await tester.pumpAndSettle();

      expect(find.text('نام مرجع دریافت‌کننده *'), findsOneWidget);
    });
  });

  testWidgets('finalization retries reuse the form request key', (tester) async {
    final repo = _RetryFinalizationRepository();
    await tester.pumpWidget(_wrapWithRtl(
      const PersonnelIntroductionLetterPreviewPage(
        letterName: 'INTRO-DRAFT-1', company: 'شرکت نمونه',
      ),
      repo: repo,
    ));
    await tester.pumpAndSettle();
    final button = find.text('صدور نهایی معرفی‌نامه');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(repo.keys, hasLength(2));
    expect(repo.keys.last, repo.keys.first);
  });

  group('PersonnelIntroductionLetterPreviewPage UI', () {
    for (final width in [320.0, 390.0, 430.0]) {
      testWidgets('renders preview at width $width without overflow', (tester) async {
        final repo = FakePersonnelIntroductionLetterRepository();
        await tester.pumpWidget(_wrapWithRtl(
          const PersonnelIntroductionLetterPreviewPage(
            letterName: 'INTRO-DRAFT-1',
            company: 'شرکت نمونه',
          ),
          repo: repo,
          width: width,
        ));
        await tester.pumpAndSettle();

        expect(find.text('پیش‌نمایش معرفی‌نامه'), findsOneWidget);
        expect(find.text('معرفی‌نامه پرسنل'), findsOneWidget);
        expect(find.text('پیش‌نویس ـ فاقد اعتبار نهایی'), findsOneWidget);
        expect(find.text('صدور نهایی معرفی‌نامه'), findsOneWidget);
      });
    }
  });

  group('PersonnelIntroductionLetterTemplateBuilderPage UI', () {
    for (final width in [320.0, 390.0, 430.0]) {
      testWidgets('renders template builder at width $width without overflow', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final repo = FakePersonnelIntroductionLetterRepository();
        await tester.pumpWidget(_wrapWithRtl(
          const PersonnelIntroductionLetterTemplateBuilderPage(company: 'شرکت نمونه'),
          repo: repo,
          width: width,
        ));
        await tester.pumpAndSettle();

        expect(find.text('قالب معرفی‌نامه پرسنل'), findsOneWidget);
        expect(find.byType(DesignerShell), findsOneWidget);
        expect(find.text('پیش‌نمایش'), findsOneWidget);
        expect(find.text('تنظیمات قالب معرفی‌نامه'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('بندهای متن معرفی‌نامه'), 180);
        expect(find.text('بندهای متن معرفی‌نامه'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('switches to preview tab', (tester) async {
      final repo = FakePersonnelIntroductionLetterRepository();
      repo.template = PersonnelIntroductionTemplate.fromMap({
        ...repo.template.toMap(),
        'clauses': [{
          'id': 'sample_comparison',
          'title': 'مقایسه متن نمونه',
          'body': '{{letter.recipient}}؛ {{employee.employee_name}}؛ {{letter.purpose}}',
          'enabled': true,
        }],
      });
      await tester.pumpWidget(_wrapWithRtl(
        const PersonnelIntroductionLetterTemplateBuilderPage(company: 'شرکت نمونه'),
        repo: repo,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('پیش‌نمایش'));
      await tester.pumpAndSettle();

      expect(find.text('اطلاعات نمونه برای پیش‌نمایش سند'), findsOneWidget);
      expect(find.text('معرفی‌نامه پرسنل'), findsOneWidget);
      expect(find.text('پیش‌نمایش قالب ـ فاقد اعتبار نهایی'), findsOneWidget);
      expect(find.text('بانک ملت ـ شعبه مرکزی؛ علی محمدی؛ افتتاح حساب بانکی'), findsOneWidget);
      expect(find.text('چاپ / ذخیره PDF پیش‌نمایش'), findsNothing);
    });

    testWidgets('keeps raw text, order and disabled clauses through save, reopen and publish', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = FakePersonnelIntroductionLetterRepository();
      const page = PersonnelIntroductionLetterTemplateBuilderPage(company: 'دفتر آزمایشی');
      Future<void> open() async {
        await tester.pumpWidget(_wrapWithRtl(page, repo: repo));
        await tester.pumpAndSettle();
      }
      Future<void> tapVisible(Finder finder) async {
        await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }
      await open();
      final edit = find.text('ویرایش');
      if (edit.evaluate().isEmpty) await tester.scrollUntilVisible(edit, 180);
      await tapVisible(edit);
      final controller = tester.widget<TemplateTextInput>(find.byType(TemplateTextInput)).controller;
      controller.loadSource('قبل بعد');
      controller.selection = const TextSelection.collapsed(offset: 4);
      await tapVisible(find.text('درج فیلد در متن بند'));
      expect(find.text('شماره همراه'), findsNothing);
      await tapVisible(find.text('نام و نام خانوادگی پرسنل'));
      expect(controller.source, 'قبل {{employee.employee_name}}بعد');
      // Saving the document consumes the open editor without a second save.
      await tester.tap(find.text('ذخیره پیش‌نویس'));
      await tester.pumpAndSettle();
      expect(repo.template.clauses.first.body, 'قبل {{employee.employee_name}}بعد');

      await tapVisible(find.byTooltip('ترتیب بند'));
      await tapVisible(find.text('انتقال به پایین'));
      await tapVisible(find.text('بند فعال'));
      await tester.tap(find.text('ذخیره پیش‌نویس'));
      await tester.pumpAndSettle();
      expect(repo.template.clauses.take(2).map((clause) => clause.id),
        ['employee_intro', 'recipient_subject']);
      expect(repo.template.clauses[1].enabled, isFalse);
      expect(repo.template.clauses[1].body, 'قبل {{employee.employee_name}}بعد');

      await tester.pumpWidget(const SizedBox());
      await open();
      await tapVisible(find.text('انتشار نسخه رسمی قالب'));
      expect(repo.template.status, 'Published');
      await tapVisible(find.text('پیش‌نمایش'));
      expect(find.textContaining('قبل علی محمدیبعد'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('HR document list opens the shared designer', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
        value: _DesignClient(), child: _wrapWithRtl(
        const PersonnelIntroductionLettersPage(company: 'دفتر آزمایشی', canManageTemplate: true),
        repo: FakePersonnelIntroductionLetterRepository(),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('ویرایش قالب'));
      await tester.pumpAndSettle();
      expect(find.byType(VersionedFormsPage), findsOneWidget);
      await tester.scrollUntilVisible(find.text('قالب معرفی‌نامه پرسنل'), 250,
        scrollable: find.byType(Scrollable).first);
      expect(find.text('قالب معرفی‌نامه پرسنل'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preview page displays notice card and watermark at width 320.0 and 390.0', (tester) async {
      for (final width in [320.0, 390.0]) {
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final repo = FakePersonnelIntroductionLetterRepository();
        await tester.pumpWidget(_wrapWithRtl(
          const PersonnelIntroductionLetterPreviewPage(
            letterName: 'INTRO-DRAFT-1',
            company: 'شرکت نمونه',
          ),
          repo: repo,
          width: width,
        ));
        await tester.pumpAndSettle();

        expect(find.text('چاپ معرفی‌نامه غیرنهایی با عبارت «پیش‌نویس ـ فاقد اعتبار نهایی» انجام می‌شود.'), findsOneWidget);
        expect(find.text('پیش‌نویس ـ فاقد اعتبار نهایی'), findsOneWidget);
      }
    });
  });
}
