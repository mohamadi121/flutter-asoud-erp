import 'dart:convert';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/asoud_form.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aV2kAAAAASUVORK5CYII=';
const _kinds = {
  'attendance': 'کارکرد و سوابق حضور',
  'evaluation': 'ارزیابی عملکرد',
  'document': 'مدارک و مستندات',
  'photo': 'تصویر پرسنل',
  'history': 'تاریخچه'
};

class _Repository extends Mock implements PersonnelRepository {
  @override
  final FrappeApiClient client = _GeoClient();

  @override
  bool get localDemo => false;
  @override
  Future<Map<String, dynamic>> recordOptions(String id) async => {
        'appraisal_cycles': [
          {'name': 'دوره سالانه'}
        ]
      };
  @override
  Future<Map<String, dynamic>> profileOptions(String id) async => {
        'department': ['منابع انسانی'],
        'job_title': ['کارشناس منابع انسانی'],
        'employment_type': ['تمام وقت']
      };
  final values = <String, Map<String, dynamic>>{};
  final profile = <String, dynamic>{
    'id': 'LOCAL-person',
    'display_name': 'علی رضایی',
    'job_title': 'کارشناس منابع انسانی',
    'department': 'منابع انسانی',
    'mobile': '09121234567',
    'employee_gender': 'Male',
    'birth_date': '1992-05-11',
    'date_of_joining': '2024-04-21',
    'employment_type': 'تمام وقت',
    'city': 'تهران'
  };
  int creates = 0, edits = 0;
  String? profileRevision, recordRevision;
  bool failSave = false;
  @override
  Future<Map<String, dynamic>> detail(String id) async => {
        'profile': profile,
        'revision': 'profile-1',
        'can_edit': true,
        'records': [
          for (final e in values.entries)
            {
              'name': e.key,
              'title': e.value['title'],
              'kind': e.value['kind'],
              'record_date': e.value['date']
            }
        ]
      };
  @override
  Future<Map<String, dynamic>> record(String id) async => Map.from(values[id]!);
  @override
  Future<void> add(
      String id, Map<String, dynamic> payload, String requestId) async {
    creates++;
    values['new'] = {...payload, '_revision': '1', '_can_edit': true};
  }

  @override
  Future<void> updateRecord(String personId, String recordId,
      Map<String, dynamic> payload, String revision, String requestId) async {
    if (failSave) throw StateError('ذخیره ناموفق');
    recordRevision = revision;
    edits++;
    values[recordId] = {...payload, '_revision': '2', '_can_edit': true};
  }

  @override
  Future<Map<String, dynamic>> update(
      String id, Map<String, dynamic> values, String revision) async {
    profileRevision = revision;
    edits++;
    profile.addAll(values);
    return detail(id);
  }
}

class _GeoClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
        userId: 'Administrator',
        fullName: 'Administrator',
        roles: ['Administrator'],
      );

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    expect(method, 'asoud_erp.api.v1.party.get_geo_options');
    return {
      'provinces': [
        {'name': 'تهران', 'cities': ['تهران']},
      ],
    };
  }
}

class _Files extends FilePicker {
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
      bool readSequential = false}) async {
    final bytes = base64Decode(_png);
    return FilePickerResult(
        [PlatformFile(name: 'document.png', size: bytes.length, bytes: bytes)]);
  }
}

class _PersonnelFileRepository extends Fake implements PersonnelFileRepository {
  _PersonnelFileRepository({this.futureAssignment = false});

  final bool futureAssignment;

  @override
  Future<PersonnelFile> file(String id) async => PersonnelFile.fromJson(futureAssignment ? const {
        'salary': {'visible': true, 'history': [
          {'name': 'future-assignment', 'from_date': '2040-01-01', 'base': 12345, 'currency': 'IRR'},
        ]},
      } : const {
        'salary': {'visible': true, 'current': {
          'from_date': '2026-10-05', 'base': 12345, 'variable': 678, 'currency': 'IRR',
        }},
      });
}

Future<void> _start(WidgetTester tester, _Repository repo,
    {double width = 390, PersonnelFileRepository? fileRepository,
    String id = 'LOCAL-person'}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
    value: repo.client,
    child: MaterialApp(
      theme: AsoudTheme.light,
      home: PersonnelDetailPage(id: id, repository: repo,
          fileRepository: fileRepository),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> _section(WidgetTester tester, String title) async {
  final header = find.text(title).last;
  await tester.scrollUntilVisible(header, 150,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(header);
  await tester.pumpAndSettle();
  expect(header, findsOneWidget);
  final accordion = find.ancestor(of: header, matching: find.byType(ExpansionTile));
  if (accordion.evaluate().isNotEmpty) {
    await tester.tap(header);
    await tester.pumpAndSettle();
  }
}

Finder _field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
    matching: find.byType(TextFormField));

void main() {
  testWidgets('a future salary assignment is not reported as missing or effective',
      (tester) async {
    final repo = _Repository();
    repo.profile['id'] = 'PARTY-42';
    await _start(tester, repo, id: 'PARTY-42',
        fileRepository: _PersonnelFileRepository(futureAssignment: true));
    await _tap(tester, 'اطلاعات پرسنلی');
    await _tap(tester, 'حقوق و مزایا');
    expect(find.text('تخصیص ثبت شده؛ هنوز مؤثر نیست'), findsOneWidget);
    expect(find.text('تخصیص حقوق ثبت نشده'), findsNothing);
    await _tap(tester, 'سوابق تغییر حقوق و مزایا');
    expect(find.text('سوابق تخصیص حقوق'), findsOneWidget);
  });

  testWidgets('personnel file shows effective payroll amounts without an inline write',
      (tester) async {
    final repo = _Repository();
    repo.profile['id'] = 'PARTY-42';
    repo.profile['base_salary'] = '99999';
    await _start(tester, repo, id: 'PARTY-42',
        fileRepository: _PersonnelFileRepository());
    await _tap(tester, 'اطلاعات پرسنلی');
    await _tap(tester, 'حقوق و مزایا');
    expect(find.text('حقوق و مزایای فعلی'), findsOneWidget);
    expect(find.text('۱۲٬۳۴۵'), findsOneWidget);
    expect(find.text('۶۷۸'), findsOneWidget);
    expect(find.text('۹۹٬۹۹۹'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('ذخیره'), findsNothing);
    expect(repo.edits, 0);
  });

  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  for (final golden in [false, true]) {
    for (final e in _kinds.entries) {
      testWidgets(
          '${e.key} golden=$golden: list, accordion create, detail and edit persist',
          (tester) async {
        FilePicker.platform = _Files();
        final repo = _Repository();
        await _start(tester, repo, width: e.key == 'attendance' ? 320 : 390);
        await _tap(
            tester, ['document', 'photo'].contains(e.key) ? 'مدارک' : 'سوابق');
        await _tap(tester, e.value);
        expect(
            find.text(e.key == 'attendance'
                ? 'هنوز سابقه‌ای ثبت نشده است'
                : 'هنوز موردی ثبت نشده است.'),
            findsOneWidget);
        await _tap(tester, 'ثبت مورد جدید');
        expect(find.byType(AsoudFormPage), findsOneWidget);
        expect(find.byType(TextFormField), findsNothing);
        if (golden && e.key == 'evaluation') {
          await expectLater(find.byType(Scaffold).last,
              matchesGoldenFile('goldens/personnel_form_closed_390.png'));
        }
        await _section(tester, 'اطلاعات اصلی');
        await tester.enterText(
            _field('عنوان'), 'سابقه نمونه');
        tester
            .widget<AsoudFormDateField>(find.byType(AsoudFormDateField).first)
            .controller
            .text = '2026-10-05';
        await tester.pumpAndSettle();
        if (e.key == 'attendance') {
          await _section(tester, 'ساعات حضور');
          await tester.enterText(
              find.widgetWithText(TextFormField, 'ساعت ورود'), '08:00');
          await tester.enterText(
              find.widgetWithText(TextFormField, 'ساعت خروج'), '16:00');
        }
        if (e.key == 'evaluation') {
          await _section(tester, 'نتیجه ارزیابی');
          final cycle = find.descendant(
              of: find.byWidgetPredicate(
                  (widget) => widget is AppSelectField && widget.label == 'دوره ارزیابی'),
              matching: find.byType(InkWell));
          await tester.ensureVisible(cycle);
          await tester.tap(cycle);
          await tester.pumpAndSettle();
          await _tap(tester, 'دوره سالانه');
          await tester.enterText(
              _field('امتیاز هدف از ۱۰۰'), '85');
          await tester.pumpAndSettle();
          if (golden) {
            await expectLater(find.byType(Scaffold).last,
                matchesGoldenFile('goldens/personnel_form_open_390.png'));
          }
        }
        if (['document', 'photo'].contains(e.key)) {
          await _section(tester, 'فایل پیوست');
          await _tap(tester, 'انتخاب فایل');
        }
        await _tap(tester, 'ذخیره');
        expect(repo.creates, 1);
        if (e.key == 'evaluation') {
          expect(repo.values['new']!['appraisal_cycle'], 'دوره سالانه');
        }
        expect(find.text('سابقه نمونه'), findsOneWidget);
        if (golden && e.key == 'evaluation') {
          await expectLater(find.byType(Scaffold).last,
              matchesGoldenFile('goldens/personnel_records_390.png'));
        }
        await _tap(tester, 'سابقه نمونه');
        expect(find.text('جزئیات سابقه'), findsOneWidget);
        if (golden && e.key == 'evaluation') {
          await expectLater(find.byType(Scaffold).last,
              matchesGoldenFile('goldens/personnel_record_detail_390.png'));
        }
        await tester.tap(find.byTooltip('ویرایش سابقه'));
        await tester.pumpAndSettle();
        await _section(tester, 'اطلاعات اصلی');
        expect(
            find.widgetWithText(TextFormField, 'سابقه نمونه'), findsOneWidget);
        await tester.enterText(
            _field('عنوان'), 'سابقه ویرایش‌شده');
        if (e.key == 'evaluation') {
          repo.failSave = true;
          await _tap(tester, 'ذخیره');
          expect(repo.edits, 0);
          expect(find.widgetWithText(TextFormField, 'سابقه ویرایش‌شده'),
              findsOneWidget);
          repo.failSave = false;
        }
        await _tap(tester, 'ذخیره');
        expect(repo.edits, 1);
        expect(repo.recordRevision, '1');
        expect(find.text('سابقه ویرایش‌شده'), findsOneWidget);
        if (['document', 'photo'].contains(e.key)) {
          // A document keeps its file on the server unless it is replaced.
          expect(repo.values['new']!['file'],
              e.key == 'document' ? null : _png);
        }
        await tester.tap(find.byTooltip('بازگشت').last);
        await tester.pumpAndSettle();
        expect(find.text('سابقه ویرایش‌شده'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, tags: golden ? ['golden'] : null);
    }

    testWidgets(
        'golden=$golden profile details open a separate locked-style editor and refresh after save',
        (tester) async {
      final repo = _Repository();
      await _start(tester, repo);
      await _tap(tester, 'اطلاعات پرسنلی');
      await _tap(tester, 'اطلاعات فردی');
      expect(find.byType(TextFormField), findsNothing);
      if (golden) {
        await expectLater(find.byType(Scaffold).last,
            matchesGoldenFile('goldens/personnel_personal_390.png'));
      }
      await tester.tap(find.byTooltip('ویرایش اطلاعات فردی'));
      await tester.pumpAndSettle();
      await _section(tester, 'اطلاعات اصلی');
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'علی');
      await tester.enterText(fields.at(1), 'جدید');
      expect(find.widgetWithText(TextFormField, 'جدید'), findsOneWidget);
      await _tap(tester, 'ذخیره');
      expect(repo.profile['display_name'], 'علی جدید');
      expect(repo.profileRevision, 'profile-1');
      expect(find.byType(TextFormField), findsNothing);
      expect(tester.takeException(), isNull);
    }, tags: golden ? ['golden'] : null);
  }

  testWidgets(
      'recent activity opens its own record and system audit has no edit action',
      (tester) async {
    final repo = _Repository();
    repo.values['audit'] = {
      'title': 'تغییر اطلاعات',
      'kind': 'history',
      'date': '2026-09-12',
      '_can_edit': false
    };
    await _start(tester, repo);
    await _tap(tester, 'تغییر اطلاعات');
    expect(find.text('جزئیات سابقه'), findsOneWidget);
    expect(find.byTooltip('ویرایش سابقه'), findsNothing);
    await tester.tap(find.byTooltip('بازگشت').last);
    await tester.pumpAndSettle();
    await _tap(tester, 'سوابق');
    await _tap(tester, 'تاریخچه');
    await _tap(tester, 'تغییر اطلاعات');
    expect(find.text('جزئیات سابقه'), findsOneWidget);
    expect(find.byTooltip('ویرایش سابقه'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
