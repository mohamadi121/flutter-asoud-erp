import 'dart:convert';
import 'dart:typed_data';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/asoud_form.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:asoud_erp/features/hr/domain/personnel_record.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aV2kAAAAASUVORK5CYII=';
const _getRecord = 'asoud_erp.api.v1.personnel.get_record';

// Row shapes copied from docs/api/personnel_documents.md in the backend repo.
Map<String, dynamic> _row(String id, String title,
        {String category = 'Identity',
        String expiry = '2030-01-01',
        String status = 'valid',
        String state = 'valid',
        String source = 'personnel',
        String sourceLabel = 'مدرک پرسنلی',
        bool readOnly = false,
        Object? download = '',
        List<Map<String, dynamic>> versions = const []}) =>
    {
      'id': id,
      'title': title,
      'category': category,
      'document_type': 'کارت ملی',
      'document_number': '12',
      'issue_date': '2026-01-02',
      'expiry_date': expiry,
      'status': status,
      'expiry_state': state,
      'filename': 'card.png',
      'notes': 'یادداشت مدرک',
      'uploaded_by': 'مدیر منابع',
      'uploaded_on': '2026-12-23 10:47:02.501511',
      'created': '2026-12-23 10:47:02.487623',
      'access_level': category == 'Financial' ? 'financial' : 'normal',
      'versions': versions,
      'source': source,
      'source_label': sourceLabel,
      'read_only': readOnly,
      'download': download == ''
          ? {
              'method': _getRecord,
              'args': {'name': id}
            }
          : download,
    };

Map<String, dynamic> _ref(String source, String title, String? method,
        {Map<String, dynamic>? args}) =>
    _row('ref:$source:1', title,
        category: 'Employment',
        expiry: '',
        status: 'no_expiry',
        state: 'none',
        source: source,
        sourceLabel: 'منبع $title',
        readOnly: true,
        download: method == null
            ? null
            : {'method': method, 'args': args ?? {'name': 'SRC-1'}});

class _Client extends Fake implements FrappeApiClient, FrappeBinaryDownload {
  final calls = <(String, Map<String, dynamic>)>[];
  Object answer = const <String, dynamic>{};

  @override
  bool get isAuthenticated => true;
  @override
  Stream<bool> get authenticationChanges => const Stream.empty();
  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
      userId: 'hr', fullName: 'HR', roles: ['System Manager'], permissions: ['site.admin']);

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    calls.add((method, data ?? const {}));
    if (answer is ApiException) throw answer;
    return answer;
  }

  @override
  Future<Uint8List> downloadBytes(
      String method, Map<String, dynamic> query) async {
    calls.add((method, query));
    return Uint8List.fromList(utf8.encode('%PDF-1.4'));
  }
}

class _People extends Fake implements PersonnelRepository {
  @override
  final _Client client = _Client();
  bool canEdit = true;
  bool linked = true;
  Object? recordFailure;
  final read = <String>[];
  Map<String, dynamic>? added, updated;

  @override
  bool get localDemo => false;
  @override
  void dispose() {}

  @override
  Future<Map<String, dynamic>> detail(String id) async => {
        'profile': {
          'id': id,
          'display_name': 'امیر موفق',
          if (!linked) 'needs_employee_details': true,
        },
        'records': <Map<String, dynamic>>[],
        'revision': 'p1',
        'can_edit': canEdit,
        'can_add_portrait': canEdit,
        'can_remove_portrait': canEdit,
      };

  @override
  Future<Map<String, dynamic>> record(String id) async {
    read.add(id);
    if (recordFailure case final failure?) throw failure;
    return {
      'kind': 'document',
      'title': 'کارت ملی',
      'date': '2026-01-02',
      'issue_date': '2026-01-02',
      'document_type': 'کارت ملی',
      'document_category': 'Identity',
      'document_number': '12',
      'expiry_date': '2030-01-01',
      'notes': '',
      'filename': 'card.png',
      'file': _png,
      '_revision': 'rev-1',
      '_can_edit': true,
    };
  }

  @override
  Future<void> add(
      String id, Map<String, dynamic> payload, String requestId) async {
    validatePersonnelRecord(payload);
    added = payload;
  }

  @override
  Future<void> updateRecord(String personId, String recordId,
      Map<String, dynamic> payload, String revision, String requestId) async {
    validatePersonnelRecord(payload);
    updated = {...payload, 'revision': revision, 'record_name': recordId};
  }
}

class _Files extends FilePicker {
  Uint8List next = base64Decode(_png);
  final saved = <String>[];

  @override
  Future<FilePickerResult?> pickFiles(
          {String? dialogTitle,
          String? initialDirectory,
          FileType type = FileType.any,
          List<String>? allowedExtensions,
          Function(FilePickerStatus)? onFileLoading,
          bool allowCompression = false,
          int compressionQuality = 0,
          bool allowMultiple = false,
          bool withData = false,
          bool withReadStream = false,
          bool lockParentWindow = false,
          bool readSequential = false}) async =>
      FilePickerResult(
          [PlatformFile(name: 'scan.png', size: next.length, bytes: next)]);

  @override
  Future<String?> saveFile(
      {String? dialogTitle,
      String? fileName,
      String? initialDirectory,
      FileType type = FileType.any,
      List<String>? allowedExtensions,
      Uint8List? bytes,
      bool lockParentWindow = false}) async {
    saved.add(fileName!);
    return fileName;
  }
}

class _FileRepository extends Fake implements PersonnelFileRepository {
  _FileRepository(this.documents);
  final List<Map<String, dynamic>> documents;
  int reads = 0;

  @override
  Future<PersonnelFile> file(String id) async {
    reads++;
    return PersonnelFile.fromJson({'profile_id': id, 'documents': documents});
  }
}

late _Files _files;

Future<_FileRepository> _open(
    WidgetTester tester, _People people, List<Map<String, dynamic>> documents,
    {double width = 390, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final files = _FileRepository(documents);
  await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
      value: people.client,
      child: MaterialApp(
      theme: AsoudTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: PersonnelDetailPage(
          id: 'PARTY-42',
          repository: people,
          fileRepository: files,
          showDocuments: true))));
  await tester.pumpAndSettle();
  return files;
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
    matching: find.byType(TextFormField));

void _date(WidgetTester tester, String label, String value) => tester
    .widget<AsoudFormDateField>(find.byWidgetPredicate(
        (w) => w is AsoudFormDateField && w.label == label))
    .controller
    .text = value;

void main() {
  setUp(() => FilePicker.platform = _files = _Files());

  testWidgets('two clear actions, only for who may edit a linked file',
      (tester) async {
    await _open(tester, _People(), []);
    expect(find.text('افزودن مدرک'), findsOneWidget);
    expect(find.text('افزودن عکس پرسنلی'), findsOneWidget);
    expect(find.text('مدرکی ثبت نشده است.'), findsOneWidget);
  });

  testWidgets('a reader gets neither action', (tester) async {
    await _open(tester, _People()..canEdit = false, []);
    expect(find.text('افزودن مدرک'), findsNothing);
    expect(find.text('افزودن عکس پرسنلی'), findsNothing);
  });

  testWidgets('an unlinked person is told why no document can be added',
      (tester) async {
    await _open(tester, _People()..linked = false, []);
    expect(find.text('افزودن مدرک'), findsNothing);
    expect(find.textContaining('ابتدا پرونده پرسنلی'), findsOneWidget);
  });

  testWidgets('categories, and medical or financial only where used',
      (tester) async {
    await _open(tester, _People(), [_row('A', 'کارت ملی')]);
    for (final label in ['هویتی', 'تحصیلی', 'استخدامی', 'سایر']) {
      expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
    }
    expect(find.widgetWithText(ChoiceChip, 'آموزشی و گواهینامه‌ها'),
        findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'مالی'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'پزشکی'), findsNothing);
  });

  testWidgets('expired and near expiry can be followed up', (tester) async {
    await _open(tester, _People(), [
      _row('A', 'سالم'),
      _row('B', 'گذشته', status: 'expired', state: 'expired'),
      _row('C', 'نزدیک', status: 'expiring', state: 'near_expiry'),
    ]);
    await _tap(tester, 'پیگیری منقضی‌ها (۱)');
    expect(find.text('گذشته'), findsOneWidget);
    expect(find.text('سالم'), findsNothing);
    expect(find.text('نزدیک'), findsNothing);
    await _tap(tester, 'پیگیری منقضی‌ها (۱)');
    await _tap(tester, 'نزدیک انقضا (۱)');
    expect(find.text('نزدیک'), findsOneWidget);
    expect(find.text('گذشته'), findsNothing);
  });

  testWidgets('details show who and when, and versions are not extra documents',
      (tester) async {
    final people = _People();
    await _open(tester, people, [
      _row('A', 'کارت ملی', versions: [
        {
          'id': 'native:File:old',
          'filename': 'old.pdf',
          'uploaded_by': 'کاربر قبلی',
          'uploaded_on': '2026-12-01 10:00:00',
          'replaced_on': '2026-12-23 10:00:00',
          'replaced_by': 'مدیر منابع'
        }
      ])
    ]);
    expect(find.text('old.pdf'), findsNothing);
    await _tap(tester, 'کارت ملی');
    for (final text in [
      'ثبت‌کننده',
      'مدیر منابع',
      'تاریخ ثبت',
      'سطح دسترسی',
      'یادداشت مدرک',
      'نسخه‌های پیشین',
      'old.pdf',
    ]) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    await tester.ensureVisible(find.byTooltip('دریافت نسخهٔ پیشین'));
    await tester.tap(find.byTooltip('دریافت نسخهٔ پیشین'));
    await tester.pumpAndSettle();
    expect(people.read, ['native:File:old']);
  });

  testWidgets('a reference opens only through its own download', (tester) async {
    final people = _People()
      ..client.answer = {
        'filename': 'contract.pdf',
        'content_base64': base64Encode(utf8.encode('other'))
      };
    await _open(tester, people, [
      _ref('contract', 'قرارداد کار',
          'asoud_erp.api.v1.personnel_file.get_contract_file',
          args: {'contract': 'CON-1'})
    ]);
    expect(find.text('منبع: منبع قرارداد کار'), findsOneWidget);
    await _tap(tester, 'قرارداد کار');
    expect(find.text('ویرایش مشخصات'), findsNothing);
    expect(find.text('جایگزینی فایل (نسخهٔ تازه)'), findsNothing);
    await _tap(tester, 'مشاهده/دانلود فایل');
    expect(people.client.calls.single.$2, {'contract': 'CON-1'});
    expect(people.read, isEmpty);
    expect(_files.saved, ['contract.pdf']);
  });

  testWidgets('a reference without a file says so', (tester) async {
    await _open(tester, _People(), [_ref('promotion', 'حکم ارتقا', null)]);
    await _tap(tester, 'حکم ارتقا');
    expect(find.text('برای این سند فایلی در دسترس نیست.'), findsOneWidget);
    expect(find.text('مشاهده/دانلود فایل'), findsNothing);
  });

  testWidgets('a write method is never called as a download', (tester) async {
    final people = _People();
    await _open(tester, people, [
      _ref('letter', 'سند', 'asoud_erp.api.v1.personnel_file.save_contract')
    ]);
    await _tap(tester, 'سند');
    await _tap(tester, 'مشاهده/دانلود فایل');
    expect(people.client.calls, isEmpty);
    expect(find.text('برای این سند فایلی در دسترس نیست.'), findsOneWidget);
  });

  testWidgets('the payslip answers with figures, shown as figures',
      (tester) async {
    final people = _People()
      ..client.answer = {
        'name': 'SLIP-1',
        'start_date': '2026-11-22',
        'end_date': '2026-12-21',
        'currency': 'IRR',
        'gross_pay': 1000,
        'total_deduction': 100,
        'net_pay': 900,
        'earnings': [
          {'component': 'حقوق پایه', 'abbr': 'B', 'amount': 1000}
        ],
        'deductions': <Map>[],
      };
    await _open(tester, people, [
      _ref('salary_slip', 'فیش حقوقی',
          'asoud_erp.api.v1.hr_self_service.get_my_salary_slip')
    ]);
    await _tap(tester, 'فیش حقوقی');
    await _tap(tester, 'مشاهده/دانلود فایل');
    expect(find.text('خالص پرداختی'), findsOneWidget);
    expect(find.text('حقوق پایه'), findsOneWidget);
  });

  testWidgets('the printed payslip is a PDF read as bytes', (tester) async {
    final people = _People();
    await _open(tester, people, [
      _ref('salary_slip', 'فیش حقوقی',
          'frappe.utils.print_format.download_pdf',
          args: {'doctype': 'Salary Slip', 'name': 'SLIP-1'})
    ]);
    await _tap(tester, 'فیش حقوقی');
    await _tap(tester, 'مشاهده/دانلود فایل');
    await _tap(tester, 'ذخیره فایل');
    expect(people.client.calls.single.$2,
        {'doctype': 'Salary Slip', 'name': 'SLIP-1'});
    expect(_files.saved, ['SLIP-1.pdf']);
  });

  testWidgets('print answers are printed', (tester) async {
    for (final key in ['html', 'print_html']) {
      final people = _People()..client.answer = {key: '<p>حکم</p>'};
      final printed = <String>[];
      tester.view.physicalSize = const Size(390, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          home: PersonnelDocumentDetailsPage(
              key: ValueKey(key),
              document: PersonnelDocument.fromJson(_ref('hiring_order', 'حکم',
                  'asoud_erp.api.v1.hiring_orders.print_hiring_order')),
              personnel: people,
              printDocument: (html) async => printed.add(html))));
      await tester.pumpAndSettle();
      await _tap(tester, 'مشاهده/دانلود فایل');
      expect(printed, ['<p>حکم</p>'], reason: key);
    }
  });

  testWidgets('a refused financial file says why', (tester) async {
    final people = _People()
      ..recordFailure = const ApiException(
          kind: ApiFailureKind.forbidden, message: 'x', statusCode: 403);
    await _open(tester, people, [_row('A', 'سند مالی', category: 'Financial')]);
    await _tap(tester, 'سند مالی');
    await _tap(tester, 'مشاهده/دانلود فایل');
    expect(find.text('برای مشاهدهٔ مدارک مالی مجوز ندارید.'), findsOneWidget);
  });

  testWidgets('editing metadata sends no file and no untouched date',
      (tester) async {
    final people = _People();
    final files = await _open(tester, people, [_row('A', 'کارت ملی')]);
    await _tap(tester, 'کارت ملی');
    await _tap(tester, 'ویرایش مشخصات');
    await tester.enterText(_field('عنوان'), 'کارت ملی تازه');
    await _tap(tester, 'ذخیره');
    expect(people.updated, isNotNull);
    expect(people.updated, isNot(contains('file')));
    expect(people.updated, isNot(contains('issue_date')));
    expect(people.updated, isNot(contains('document_type')));
    expect(people.updated!['date'], '2026-01-02');
    expect(people.updated!['document_category'], 'Identity');
    expect(people.updated!['expiry_date'], '2030-01-01');
    expect(people.updated!['revision'], 'rev-1');
    expect(files.reads, 2, reason: 'the open file refreshes from the server');
  });

  testWidgets('replacing the file sends the new bytes', (tester) async {
    final people = _People();
    await _open(tester, people, [_row('A', 'کارت ملی')]);
    await _tap(tester, 'کارت ملی');
    await _tap(tester, 'جایگزینی فایل (نسخهٔ تازه)');
    await _tap(tester, 'ذخیره');
    expect(people.updated!['file'], _png);
    expect(people.updated!['filename'], 'scan.png');
  });

  testWidgets('a new document needs a file within the limits and an issue date',
      (tester) async {
    final people = _People();
    await _open(tester, people, []);
    await _tap(tester, 'افزودن مدرک');
    await _tap(tester, 'اطلاعات اصلی');
    await tester.enterText(_field('عنوان'), 'گواهی دوره');
    await tester.enterText(_field('نوع مدرک'), 'گواهینامه');
    await _tap(tester, 'ذخیره');
    expect(find.text('فایل مدرک را انتخاب کنید.'), findsOneWidget);

    await _tap(tester, 'فایل پیوست');
    _files.next = Uint8List(5 * 1024 * 1024 + 1)..setAll(0, [37, 80, 68, 70]);
    await _tap(tester, 'انتخاب فایل');
    expect(find.text('فایل تا ۵ مگابایت انتخاب کنید.'), findsOneWidget);
    _files.next = Uint8List.fromList(utf8.encode('not an image'));
    await _tap(tester, 'انتخاب فایل');
    expect(find.text('فقط فایل JPG، PNG یا PDF پذیرفته می‌شود.'), findsOneWidget);
    _files.next = base64Decode(_png);
    await _tap(tester, 'انتخاب فایل');
    await _tap(tester, 'ذخیره');
    expect(find.text('تاریخ صدور را وارد کنید.'), findsOneWidget);
    expect(people.added, isNull);

    _date(tester, 'تاریخ صدور *', '2026-03-01');
    await tester.pumpAndSettle();
    await _tap(tester, 'ذخیره');
    expect(people.added!['issue_date'], '2026-03-01');
    expect(people.added!['date'], '2026-03-01');
    expect(people.added!['document_type'], 'گواهینامه');
    expect(people.added!['file'], _png);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('list and details fit $width px with large text',
        (tester) async {
      await _open(tester, _People(), [
        _row('A', 'گواهی پایان دورهٔ آموزشی مدیریت منابع انسانی پیشرفته',
            category: 'Training', status: 'expired', state: 'expired'),
        _ref('contract', 'قرارداد کار', null),
      ], width: width, scale: 1.3);
      expect(tester.takeException(), isNull);
      await _tap(tester,
          'گواهی پایان دورهٔ آموزشی مدیریت منابع انسانی پیشرفته');
      expect(tester.takeException(), isNull);
    });
  }
}
