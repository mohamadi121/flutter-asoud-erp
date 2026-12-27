import 'package:asoud_erp/features/employee/presentation/pages/my_info_page.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class Files extends Fake implements PersonnelFileRepository {
  Files({this.sparse = false, this.withRecords = false, this.emptyMobile = false});
  final bool sparse;
  final bool withRecords;
  final bool emptyMobile;

  /// The full self payload the server sends; [withRecords] adds the detail
  /// record list the own view renders on the سوابق tab; [emptyMobile] drops
  /// the stored mobile to test the missing-value placeholder.
  static Map<String, dynamic> json(
          {bool withRecords = false, bool emptyMobile = false}) => {
        'header': {
          'name': 'امیر موفق',
          'employee_code': 'EMP-42',
          'shared_person_code': '86000042',
          'designation': 'کارشناس',
          'department_name': 'فروش',
          'employment_type': 'Full-time',
          'date_of_joining': '2025-03-21',
          'status': 'Active'
        },
        'personal': {
          'national_id': '0012345678',
          'birth_date': '1990-03-21',
          'marital_status': 'Married',
          'mobile': emptyMobile ? '' : '09123456789',
          'email': 'amir@example.com',
          'address_line': 'تهران، خیابان آزادی'
        },
        'organization': {
          'department_name': 'فروش',
          'designation': 'کارشناس',
          'reports_to': {'name': 'سارا احمدی'},
          'branch': 'تهران'
        },
        'employment': {
          'employment_type': 'Full-time',
          'date_of_joining': '2025-03-21',
          'service_length': {'years': 1, 'months': 6}
        },
        'contracts': [
          {
            'state': 'active',
            'start_date': '2026-03-21',
            'end_date': '2027-03-20',
            'days_remaining': 166
          }
        ],
        'salary': {
          'visible': true,
          'current': {'base': 765432109},
          'legacy': {
            'iban': 'IR123456',
            'bank_account': '998877',
            'bank_name': 'بانک خصوصی'
          }
        },
        'documents': [
          {
            'id': 'DOC-1',
            'title': 'کارت ملی',
            'category': 'Identity',
            'document_number': '12345'
          },
          {
            'id': 'BANK-1',
            'title': 'شماره حساب',
            'category': 'Financial',
            'document_number': '998877'
          }
        ],
        if (withRecords)
          'detail': {
            'profile': {
              'id': 'PARTY-42',
              'display_name': 'امیر موفق',
              'employee_code': 'EMP-42',
              'shared_person_code': '86000042',
              'date_of_joining': '2025-03-21',
              'employment_type': 'Full-time',
              'reports_to_label': 'سارا احمدی',
              'photo_record': null,
            },
            'records': [
              {
                'name': 'REC-HISTORY',
                'kind': 'history',
                'title': 'ثبت سابقه آزمایشی',
                'record_date': '2025-03-21',
              },
              {
                'name': 'DOC-1',
                'kind': 'document',
                'title': 'کارت ملی',
                'record_date': '2025-03-21',
                'document_category': 'Identity',
              },
              {
                'name': 'BANK-1',
                'kind': 'document',
                'title': 'شماره حساب',
                'record_date': '2025-03-22',
                'document_category': 'Financial',
              },
            ],
            'revision': 'rev-1',
            'can_edit': false,
          },
      };

  @override
  Future<PersonnelFile> myFile() async => PersonnelFile.fromJson(sparse
      ? {
          'header': {'name': 'امیر موفق', 'employee_code': 'LOCAL-42'},
        }
      : json(withRecords: withRecords, emptyMobile: emptyMobile));
}

/// The self dossier is rendered by PersonnelDetailPage, which reads its
/// repository from the context; the injected file fake has no client to build
/// one from, so the test provides it explicitly.
class People extends Fake implements PersonnelRepository {
  @override
  void dispose() {}
  @override
  bool get localDemo => false;
  @override
  Future<Map<String, dynamic>> detail(String id) async => {
        'profile': {
          'id': id,
          'display_name': 'امیر موفق',
          'job_title': 'کارشناس',
          'department': 'فروش',
          'employee_code': 'EMP-42',
          'shared_person_code': '86000042',
          'date_of_joining': '2025-03-21',
          'employment_type': 'Full-time',
          'reports_to_label': 'سارا احمدی',
          'photo_record': null,
        },
        'records': <Map<String, dynamic>>[],
        'revision': 'rev-1',
        'can_edit': false,
      };
}

Widget app(Widget page) => RepositoryProvider<PersonnelRepository>.value(
      value: People(),
      child: MaterialApp(
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: page),
    );

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byTooltip('بازگشت').last);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 160,
        scrollable: find.byType(Scrollable).last);
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('MyInfo full fixture tabs and privacy at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(app(MyInfoPage(repository: Files())));
      await tester.pumpAndSettle();
      // The shared dossier shows the personnel code, never the local one.
      expect(find.textContaining('86000042'), findsOneWidget);
      expect(find.textContaining('EMP-42'), findsNothing);
      // Privacy: salary, bank and IBAN values never reach the self view.
      for (final forbidden in [
        'حقوق',
        'حقوق پایه',
        'حقوق و مزایا',
        'شماره شبا',
        'شماره حساب',
        'بانک',
        '765432109',
        'IR123456',
        '998877'
      ]) {
        expect(find.textContaining(forbidden), findsNothing);
      }
      expect(tester.takeException(), isNull);

      await _tab(tester, 'اطلاعات پرسنلی');
      // Personal info with Jalali dates and Persian labels.
      await _tab(tester, 'اطلاعات فردی');
      for (final pair in {
        'نام و نام خانوادگی': 'امیر موفق',
        'کد ملی': '۰۰۱۲۳۴۵۶۷۸',
        'تاریخ تولد': '۱۳۶۹/۰۱/۰۱',
      }.entries) {
        final row =
            find.ancestor(of: find.text(pair.key), matching: find.byType(Row));
        expect(find.descendant(of: row, matching: find.text(pair.value)),
            findsOneWidget,
            reason: '${pair.key}: ${pair.value}');
      }
      for (final forbidden in [
        'حقوق',
        'حقوق پایه',
        'حقوق و مزایا',
        'شماره شبا',
        'شماره حساب',
        'بانک',
        '765432109',
        'IR123456',
        '998877'
      ]) {
        expect(find.textContaining(forbidden), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await _back(tester);

      await _tab(tester, 'اطلاعات خانوادگی');
      expect(find.text('وضعیت تأهل'), findsOneWidget);
      expect(find.text('متأهل'), findsOneWidget);
      await _back(tester);

      // Organisation info.
      await _tab(tester, 'اطلاعات سازمانی');
      for (final pair in {
        'واحد سازمانی': 'فروش',
        'سمت (عنوان شغلی)': 'کارشناس',
        'مدیر مستقیم': 'سارا احمدی',
      }.entries) {
        final row =
            find.ancestor(of: find.text(pair.key), matching: find.byType(Row));
        expect(find.descendant(of: row, matching: find.text(pair.value)),
            findsOneWidget,
            reason: '${pair.key}: ${pair.value}');
      }
      for (final forbidden in [
        'حقوق',
        'حقوق پایه',
        'حقوق و مزایا',
        'شماره شبا',
        'شماره حساب',
        'بانک',
        '765432109',
        'IR123456',
        '998877'
      ]) {
        expect(find.textContaining(forbidden), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await _back(tester);

      // Employment info and the active contract.
      await _tab(tester, 'اطلاعات استخدامی');
      for (final pair in {
        'نوع همکاری': 'تمام‌وقت',
        'تاریخ شروع همکاری': '۱۴۰۴/۰۱/۰۱',
        'سابقه همکاری': '۱ سال و ۶ ماه',
      }.entries) {
        final row =
            find.ancestor(of: find.text(pair.key), matching: find.byType(Row));
        expect(
            find.descendant(of: row, matching: find.text(pair.value)),
            findsOneWidget,
            reason: '${pair.key}: ${pair.value}');
      }
      for (final forbidden in [
        'حقوق',
        'حقوق پایه',
        'حقوق و مزایا',
        'شماره شبا',
        'شماره حساب',
        'بانک',
        '765432109',
        'IR123456',
        '998877'
      ]) {
        expect(find.textContaining(forbidden), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await _back(tester);

      await _tab(tester, 'قراردادها');
      for (final pair in {
        'تاریخ شروع': '۱۴۰۵/۰۱/۰۱',
        'تاریخ پایان': '۱۴۰۵/۱۲/۲۹',
        'زمان باقی‌مانده': '۱۶۶ روز مانده',
      }.entries) {
        final row =
            find.ancestor(of: find.text(pair.key), matching: find.byType(Row));
        expect(find.descendant(of: row, matching: find.text(pair.value)),
            findsOneWidget,
            reason: '${pair.key}: ${pair.value}');
      }
      for (final forbidden in [
        'حقوق',
        'حقوق پایه',
        'حقوق و مزایا',
        'شماره شبا',
        'شماره حساب',
        'بانک',
        '765432109',
        'IR123456',
        '998877'
      ]) {
        expect(find.textContaining(forbidden), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await _back(tester);

      // Contact info.
      await _tab(tester, 'ارتباطی و نشانی');
      // The contact card is below the fold at 320 px and is built on scroll.
      await tester.dragUntilVisible(find.text('ایمیل شخصی'),
          find.byType(ListView).last, const Offset(0, -200));
      await tester.pumpAndSettle();
      for (final pair in {
        'موبایل': '۰۹۱۲۳۴۵۶۷۸۹',
        'ایمیل شخصی': 'amir@example.com',
        'نشانی کامل': 'تهران، خیابان آزادی',
      }.entries) {
        final row =
            find.ancestor(of: find.text(pair.key), matching: find.byType(Row));
        expect(find.descendant(of: row, matching: find.text(pair.value)),
            findsOneWidget,
            reason: '${pair.key}: ${pair.value}');
      }
      for (final forbidden in [
        'حقوق',
        'حقوق پایه',
        'حقوق و مزایا',
        'شماره شبا',
        'شماره حساب',
        'بانک',
        '765432109',
        'IR123456',
        '998877'
      ]) {
        expect(find.textContaining(forbidden), findsNothing);
      }
      expect(tester.takeException(), isNull);
      // Latin values stay LTR inside the RTL page.
      expect(
          tester
              .widget<SelectableText>(
                  find.widgetWithText(SelectableText, 'amir@example.com'))
              .textDirection,
          TextDirection.ltr);
      await _back(tester);

      // The personal dossier is strictly read-only.
      await _tab(tester, 'اطلاعات فردی');
      expect(find.descendant(of: find.byType(AppBar),
          matching: find.text('اطلاعات فردی')), findsOneWidget);
      expect(find.byTooltip('ویرایش اطلاعات فردی'), findsNothing);
      expect(tester.takeException(), isNull);
    });
    testWidgets('MyInfo sparse fixture hides local code at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(app(MyInfoPage(repository: Files(sparse: true))));
      await tester.pumpAndSettle();
      // No shared person code: the placeholder shows, not the local code.
      expect(find.textContaining('کد پرسنلی: ثبت نشده'), findsOneWidget);
      expect(find.textContaining('LOCAL-'), findsNothing);
      await _tab(tester, 'اطلاعات پرسنلی');
      for (final tab in [
        'اطلاعات فردی',
        'اطلاعات سازمانی',
        'اطلاعات استخدامی'
      ]) {
        await _tab(tester, tab);
        expect(find.text('ثبت نشده'), findsWidgets);
        expect(find.textContaining('LOCAL-'), findsNothing);
        expect(tester.takeException(), isNull);
        await _back(tester);
      }
    });
    testWidgets('MyInfo empty mobile keeps the placeholder at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester
          .pumpWidget(app(MyInfoPage(repository: Files(emptyMobile: true))));
      await tester.pumpAndSettle();
      await _tab(tester, 'اطلاعات پرسنلی');
      await _tab(tester, 'ارتباطی و نشانی');
      // The contact card is below the fold and is built on scroll.
      await tester.dragUntilVisible(find.text('ایمیل شخصی'),
          find.byType(ListView).last, const Offset(0, -200));
      await tester.pumpAndSettle();
      final row =
          find.ancestor(of: find.text('موبایل'), matching: find.byType(Row));
      // A missing mobile keeps the current placeholder, never an empty cell.
      expect(find.descendant(of: row, matching: find.text('ثبت نشده')),
          findsOneWidget);
      expect(find.text('۰۹۱۲۳۴۵۶۷۸۹'), findsNothing);
      expect(find.text('09123456789'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  test('self-view financial filter leaves the HR source documents intact', () {
    final hr = PersonnelFile.fromJson(Files.json(withRecords: true));
    final self = hideFinancialDocuments(hr);
    expect(hr.documents.map((item) => item.category), contains('Financial'));
    expect(self.documents.map((item) => item.category), isNot(contains('Financial')));
    expect(self.documents.map((item) => item.id),
        hr.documents.where((item) => item.category != 'Financial').map((item) => item.id));
    expect(hr.financialHidden, isFalse);
    expect(self.financialHidden, isTrue);
  });

  testWidgets('documents entry opens MyInfo documents section', (tester) async {
    await tester
        .pumpWidget(app(MyInfoPage(repository: Files(), showDocuments: true)));
    await tester.pumpAndSettle();
    // showDocuments starts on the documents tab; financial documents stay out.
    expect(find.text('کارت ملی'), findsOneWidget);
    expect(find.text('12345'), findsOneWidget);
    expect(find.text('شماره حساب'), findsNothing);
    expect(find.text('998877'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'مالی'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'هویتی'), findsOneWidget);
    await tester.tap(find.text('کارت ملی'));
    await tester.pumpAndSettle();
    expect(find.text('مشاهده/دانلود فایل'), findsOneWidget);
  });

  testWidgets('own records list hides the financial document record',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // The self payload carries the detail records; the BANK-1 record points
    // at the financial document and must not be listed in the own view,
    // neither in the tile count nor after the list reloads itself.
    await tester.pumpWidget(
        app(MyInfoPage(repository: Files(withRecords: true))));
    await tester.pumpAndSettle();
    await _tab(tester, 'مدارک');
    // The documents tile counts only the visible document records: the
    // identity document stays, the financial record does not.
    await tester.scrollUntilVisible(find.text('مدارک و مستندات'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.widgetWithText(InkWell, 'مدارک و مستندات'),
            matching: find.text('۱ مورد ثبت‌شده')),
        findsOneWidget);
    await tester.tap(find.text('مدارک و مستندات'));
    await tester.pumpAndSettle();
    expect(find.text('کارت ملی'), findsOneWidget);
    expect(find.text('شماره حساب'), findsNothing);
    // The page reloads through readDetail (the self file again); the reload
    // must keep the financial record out as well.
    await tester.fling(find.byType(ListView).last, const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(find.text('کارت ملی'), findsOneWidget);
    expect(find.text('شماره حساب'), findsNothing);
  });
}
