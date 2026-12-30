import '../../helpers/authorized_test_client.dart';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_colors.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:asoud_erp/core/widgets/asoud_form.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

const _portraitPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class _PortraitClient extends Fake implements FrappeApiClient {
  _PortraitClient(this.roles);
  final List<String> roles;

  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async =>
      FrappeUserContext(userId: 'account', fullName: 'پرسنل', roles: roles,
        permissions: ['business.scope_checked',
          if (roles.contains('HR Manager') || roles.contains('System Manager')) 'hr.personnel.edit']);
}

class _PortraitPicker extends ImagePicker {
  ImageSource? selectedSource;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    selectedSource = source;
    return XFile.fromData(base64Decode(_portraitPng), mimeType: 'image/png');
  }
}

class _GeoClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => false;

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

class _FakeFileRepo extends Fake implements PersonnelFileRepository {
  @override
  ({int office, int session})? get sessionScope => null;

  PersonnelFile? fileResult;
  Object? fileError;
  bool savedContractCalled = false;
  Map<String, dynamic>? lastSavedContract;
  bool addedPromotionCalled = false;
  Map<String, dynamic>? lastAddedPromotion;
  bool contractFileCalled = false;

  @override
  Future<PersonnelFile> file(String profileId) async {
    if (fileError != null) throw fileError!;
    return fileResult ?? PersonnelFile.fromJson(fullFileJson);
  }

  @override
  Future<({String contentBase64, String filename})> contractFile(
      String contract) async {
    contractFileCalled = true;
    return (filename: 'test_contract.pdf', contentBase64: 'dGVzdA==');
  }

  @override
  Future<List<ContractSummary>> saveContract({
    required String profileId,
    required String startDate,
    required String terms,
    String? endDate,
    String? contract,
    bool isSigned = false,
    String? fileBase64,
    String? filename,
    String? externalNumber,
    String? signedOn,
    String? signatureMethod,
    String? externalRevision,
    String? overlapConfirmation,
    bool submit = false,
  }) async {
    savedContractCalled = true;
    lastSavedContract = {
      'profileId': profileId,
      'startDate': startDate,
      'endDate': endDate,
      'terms': terms,
      'isSigned': isSigned,
      'signatureMethod': signatureMethod,
      'signedOn': signedOn,
      'submit': submit,
      'filename': filename,
      'fileBase64': fileBase64,
    };
    return [];
  }

  @override
  Future<void> addPromotion({
    required String profileId,
    required String promotionDate,
    String? designation,
    String? department,
    String? branch,
    String? remarks,
    String? positionCode,
    String? managerMode,
    String? manager,
    String? employmentType,
  }) async {
    addedPromotionCalled = true;
    lastAddedPromotion = {
      'profileId': profileId,
      'promotionDate': promotionDate,
      'designation': designation,
      'department': department,
      'branch': branch,
      'remarks': remarks,
      'employmentType': employmentType,
    };
  }
}

class _FakePeopleRepo extends Fake implements PersonnelRepository {
  @override
  final FrappeApiClient client = _GeoClient();

  @override
  void dispose() {}

  Map<String, dynamic>? customDetail;
  bool canEdit = true;
  bool isLocalDemo = false;
  String? recordFetched;
  String? portraitRecord;
  String? uploadedPortrait;
  int portraitWrites = 0;
  int portraitRemovals = 0;
  int detailReads = 0;
  bool failUpload = false;

  @override
  bool get localDemo => isLocalDemo;

  @override
  Future<List<Map<String, dynamic>>> localImportCandidates() async => [];

  @override
  Future<Map<String, dynamic>> detail(String id) async {
    detailReads++;
    if (customDetail != null) return customDetail!;
    return {
      'profile': {
        'id': id,
        'display_name': 'امیر موفق',
        'job_title': 'کارشناس فروش',
        'department': 'فروش',
        'employee_code': 'HR-EMP-0042',
        'date_of_joining': '2024-01-01',
        'photo_record': portraitRecord,
      },
      'records': <Map<String, dynamic>>[],
      'revision': 'rev-1',
      'can_edit': canEdit,
      'can_add_portrait': canEdit,
      'can_remove_portrait': canEdit,
    };
  }

  @override
  Future<Map<String, dynamic>> profileOptions(String id) async => {
        'job_title': ['سرپرست فروش', 'مدیر فروش'],
        'department': ['فروش', 'بازاریابی'],
        'branch': ['مرکزی', 'غرب'],
        'employment_type': [{'name': 'TEMP', 'label': 'همکاری موقت'}],
      };

  @override
  Future<Map<String, dynamic>> record(String id) async {
    recordFetched = id;
    if (id.startsWith('portrait-')) {
      return {'file': _portraitPng};
    }
    return {
      'filename': 'doc_file.pdf',
      'file': 'dGVzdA==',
    };
  }

  @override
  Future<void> savePortrait(String id, String file, String requestId) async {
    portraitWrites++;
    if (failUpload) throw StateError('upload failed');
    uploadedPortrait = file;
    portraitRecord = 'portrait-new';
  }

  @override
  Future<void> removePortrait(String id, String expectedPhoto) async {
    expect(expectedPhoto, portraitRecord);
    portraitRemovals++;
    portraitRecord = null;
  }
}

class _Observer extends NavigatorObserver {
  final routes = <Route<dynamic>>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.add(route);
}

const fullFileJson = <String, dynamic>{
  'profile_id': 'PARTY-42',
  'can_edit': true,
  'revision': '2026-10-01',
  'header': {
    'name': 'امیر موفق',
    'employee_code': 'HR-EMP-0042',
    'designation': 'کارشناس فروش',
    'department': 'فروش',
    'department_name': 'فروش',
    'company': 'شرکت نمونه',
    'status': 'Active',
    'employment_type': 'Full-time',
    'date_of_joining': '2024-01-01',
    'service_length': {'years': 2, 'months': 1, 'days': 15},
  },
  'personal': {
    'national_id': '0012345678',
    'mobile': '09121234567',
  },
  'organization': {
    'company': 'شرکت نمونه',
    'department': 'فروش',
    'department_name': 'فروش',
    'designation': 'کارشناس فروش',
    'branch': 'تهران',
    'reports_to': {
      'employee': 'HR-EMP-0007',
      'name': 'سهراب سپهری',
      'designation': 'مدیر فروش',
      'department_name': 'فروش',
    },
  },
  'employment': {
    'employment_type': 'Full-time',
    'date_of_joining': '2024-01-01',
    'status': 'Active',
    'service_length': {'years': 2, 'months': 1, 'days': 15},
  },
  'contracts': [
    {
      'name': 'CONT-ACTIVE',
      'start_date': '2026-01-01',
      'end_date': '2026-12-31',
      'status': 'Active',
      'state': 'active',
      'days_remaining': 80,
      'terms': 'شرایط قرارداد جاری',
      'file': {'id': 'F1', 'filename': 'contract.pdf'},
    },
    {
      'name': 'CONT-UPCOMING',
      'start_date': '2027-01-01',
      'end_date': '2027-12-31',
      'status': 'Draft',
      'state': 'upcoming',
      'days_remaining': 445,
      'terms': 'قرارداد دوره آتی',
    },
    {
      'name': 'CONT-EXPIRED',
      'start_date': '2025-01-01',
      'end_date': '2025-12-31',
      'status': 'Expired',
      'state': 'expired',
      'terms': 'قرارداد سال گذشته',
    },
    {
      'name': 'CONT-UNSIGNED',
      'start_date': '2028-01-01',
      'end_date': '2028-12-31',
      'status': 'Draft',
      'state': 'unsigned',
      'terms': 'پیش‌نویس بدون امضا',
    },
  ],
  'documents': [
    {
      'id': 'DOC-1',
      'title': 'کارت ملی هوشمند',
      'category': 'identity',
      'document_number': '0012345678',
      'issue_date': '2020-01-01',
      'expiry_date': '2030-01-01',
      'status': 'valid',
      'filename': 'meli.pdf',
    },
    {
      'id': 'DOC-2',
      'title': 'گواهی‌نامه رانندگی',
      'category': 'certificate',
      'document_number': 'CERT-99',
      'issue_date': '2021-01-01',
      'expiry_date': '2026-10-15',
      'status': 'expiring',
      'filename': 'cert.pdf',
    },
    {
      'id': 'DOC-3',
      'title': 'گذرنامه بین‌المللی',
      'category': 'identity',
      'document_number': 'PASS-77',
      'issue_date': '2019-01-01',
      'expiry_date': '2024-01-01',
      'status': 'expired',
      'filename': 'pass.pdf',
    },
    {
      'id': 'DOC-4',
      'title': 'دانشنامه کارشناسی',
      'category': 'education',
      'document_number': 'DEG-44',
      'issue_date': '2015-06-01',
      'expiry_date': '',
      'status': 'no_expiry',
      'filename': 'degree.pdf',
    },
  ],
  'activity': [
    {
      'kind': 'contract',
      'title': 'تمدید قرارداد سالانه',
      'date': '2026-09-20T10:30:00',
      'by': 'سارا حسینی',
      'details': 'قرارداد یکساله تمام‌وقت',
    },
    {
      'kind': 'promotion',
      'title': 'ارتقای سمت به کارشناس ارشد',
      'date': '2026-08-15T09:00:00',
      'by': 'مدیر منابع انسانی',
      'details': 'Designation: کارشناس ارشد فروش',
    },
    {
      'kind': 'document',
      'title': 'بارگذاری مدرک تحصیلی',
      'date': '2026-07-10T14:20:00',
      'by': 'کاربر',
      'details': '',
    },
    {
      'kind': 'transfer',
      'title': 'انتقال به شعبه مرکزی',
      'date': '2026-06-01T11:00:00',
      'by': 'امیر محمدی',
      'details': 'Branch: شعبه مرکزی',
    },
    {
      'kind': 'joining',
      'title': 'شروع همکاری در شرکت',
      'date': '2024-01-01T08:00:00',
      'by': 'سیستم',
      'details': '',
    },
    {
      'kind': 'attendance',
      'title': 'ثبت کارکرد ماهانه',
      'date': '2023-12-01T08:00:00',
      'by': 'سیستم',
      'details': '',
    },
  ],
};

const sparseFileJson = <String, dynamic>{
  'profile_id': 'PARTY-SPARSE',
  'can_edit': false,
  'revision': '2026-10-01',
  'header': {
    'name': 'کارمند ساده',
    'employee_code': 'HR-EMP-0099',
    'designation': 'کارمند',
    'department': 'فروش',
    'department_name': 'فروش',
    'company': 'شرکت نمونه',
    'status': 'Active',
    'employment_type': 'Full-time',
    'date_of_joining': '2024-01-01',
    'service_length': null,
  },
  'personal': {},
  'organization': {
    'company': 'شرکت نمونه',
    'department': 'فروش',
    'department_name': 'فروش',
    'designation': 'کارمند',
    'branch': 'تهران',
    'reports_to': null,
  },
  'employment': {
    'employment_type': 'Full-time',
    'date_of_joining': '2024-01-01',
    'status': 'Active',
    'service_length': null,
  },
  'contracts': <Map<String, dynamic>>[],
  'documents': <Map<String, dynamic>>[],
  'activity': <Map<String, dynamic>>[],
};

Future<void> _pumpDetail(
  WidgetTester tester, {
  required _FakePeopleRepo people,
  required _FakeFileRepo fileRepo,
  _Observer? observer,
  double width = 390.0,
  double height = 1800.0,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(withAuthorizedTestUser(MaterialApp(
    theme: AsoudTheme.light,
    navigatorObservers: observer != null ? [observer] : [],
    home: PersonnelDetailPage(
      id: 'PARTY-42',
      repository: people,
      fileRepository: fileRepo,
    ),
  )));
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text,
    {bool settle = true}) async {
  final target = find.text(text);
  await tester.scrollUntilVisible(target.last, 200,
      scrollable: find.byType(Scrollable).last);
  await tester.ensureVisible(target.last);
  await tester.tap(target.last);
  await tester.pump();
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 20 && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(done(), isTrue);
    await tester.pumpAndSettle();
  }

  testWidgets('profile and its category use the canonical response without legacy reads',
      (tester) async {
    final people = _FakePeopleRepo()..portraitRecord = 'legacy-photo';
    final canonical = await people.detail('PARTY-42');
    (canonical['profile'] as Map)['department'] = 'واحد پرونده اصلی';
    people.detailReads = 0;
    final files = _FakeFileRepo()
      ..fileResult = PersonnelFile.fromJson({
        ...fullFileJson,
        'detail': canonical,
      });

    await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
      value: _PortraitClient(['HR Manager']),
      child: MaterialApp(home: PersonnelDetailPage(
        id: 'PARTY-42', repository: people, fileRepository: files,
      )),
    ));
    await tester.pumpAndSettle();
    expect(people.detailReads, 0);
    expect(find.byTooltip('افزودن عکس'), findsOneWidget);
    expect(find.text('تعویض عکس'), findsNothing);
    await _tapText(tester, 'اطلاعات پرسنلی');
    await _tapText(tester, 'اطلاعات استخدامی');
    expect(find.text('اطلاعات استخدامی'), findsWidgets);
    expect(people.detailReads, 0);
  });

  testWidgets('incomplete dossiers use the shared tabs and permit adding a portrait',
      (tester) async {
    final people = _FakePeopleRepo();
    final canonical = await people.detail('PARTY-42');
    canonical['profile'] = <String, dynamic>{
      ...(canonical['profile'] as Map).cast<String, dynamic>(),
      'needs_employee_details': true,
      'employee_status': '',
      'completion_missing': ['joining_date', 'employee_link'],
    };
    final files = _FakeFileRepo()
      ..fileResult = PersonnelFile.fromJson({
        ...fullFileJson,
        'detail': {...canonical, 'can_add_portrait': true, 'can_remove_portrait': false},
      });
    await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
      value: _PortraitClient(['System Manager']),
      child: MaterialApp(home: PersonnelDetailPage(
        id: 'PARTY-42', repository: people, fileRepository: files,
        allowProfileCompletion: true,
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('افزودن عکس'), findsOneWidget);
    expect(find.text('همکاری ثبت نشده'), findsOneWidget);
    expect(find.text('ویرایش اطلاعات'), findsNothing);
    await _tapText(tester, 'اطلاعات پرسنلی');
    await _tapText(tester, 'قراردادها');
    expect(find.text('تکمیل پرونده پرسنلی'), findsNothing);
    expect(find.textContaining('قراردادی ثبت نشده'), findsOneWidget);
  });

  testWidgets('employee can preview the portrait but cannot change it', (tester) async {
    final people = _FakePeopleRepo()..portraitRecord = 'portrait-original';
    await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
      value: _PortraitClient(['Employee']),
      child: MaterialApp(home: PersonnelDetailPage(
        id: 'PARTY-42', repository: people, fileRepository: _FakeFileRepo(),
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('تعویض عکس'), findsNothing);
    expect(find.byTooltip('برداشتن عکس فعلی'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('personnel-file-portrait')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(people.portraitWrites, 0);
  });

  testWidgets('HR can cancel or confirm square portrait; failed upload preserves old photo',
      (tester) async {
    final people = _FakePeopleRepo();
    final picker = _PortraitPicker();
    await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
      value: _PortraitClient(['HR Manager']),
      child: MaterialApp(home: PersonnelDetailPage(
        id: 'PARTY-42', repository: people, fileRepository: _FakeFileRepo(),
        imagePicker: picker,
      )),
    ));
    await tester.pumpAndSettle();
    final editor = find.text('ویرایش و برش عکس');
    Future<void> open(String action, String source) async {
      await tester.tap(find.byTooltip(action));
      await tester.pumpAndSettle();
      await tester.tap(find.text(source));
      await tester.pumpAndSettle();
      await waitFor(tester, () => editor.evaluate().isNotEmpty);
    }

    await open('افزودن عکس', 'انتخاب از گالری');
    expect(picker.selectedSource, ImageSource.gallery);
    await tester.tapAt(tester.getCenter(find.byType(Slider)) + const Offset(20, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, greaterThan(1));
    await tester.tap(find.byTooltip('چرخش ۹۰ درجه به راست'));
    await tester.tap(find.byTooltip('بازنشانی برش'));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
    await tester.tap(find.byTooltip('انصراف از ویرایش عکس'));
    await tester.pumpAndSettle();
    expect(people.portraitWrites, 0);
    expect(people.portraitRecord, isNull);

    await open('افزودن عکس', 'گرفتن عکس');
    expect(picker.selectedSource, ImageSource.camera);
    await tester.tap(find.text('تأیید و ذخیره عکس'));
    await waitFor(tester, () => people.portraitRecord == 'portrait-new');
    expect(people.portraitWrites, 1);
    expect(find.byTooltip('تعویض عکس'), findsOneWidget);
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(base64Decode(people.uploadedPortrait!));
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 512);
      expect(frame.image.height, 512);
      frame.image.dispose();
      codec.dispose();
    });

    people.failUpload = true;
    await open('تعویض عکس', 'انتخاب از گالری');
    await tester.tap(find.text('تأیید و ذخیره عکس'));
    await waitFor(tester, () => find.textContaining('ذخیره عکس تأیید نشد').evaluate().isNotEmpty);
    expect(people.portraitRecord, 'portrait-new');
    await tester.tap(find.byTooltip('انصراف از ویرایش عکس'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('تعویض عکس'), findsOneWidget);
  });

  testWidgets('HR must confirm before detaching the current portrait', (tester) async {
    final people = _FakePeopleRepo()..portraitRecord = 'portrait-original';
    await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
      value: _PortraitClient(['HR Manager']),
      child: MaterialApp(home: PersonnelDetailPage(
        id: 'PARTY-42', repository: people, fileRepository: _FakeFileRepo(),
      )),
    ));
    await tester.pumpAndSettle();
    final remove = find.byTooltip('برداشتن عکس فعلی');
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(people.portraitRemovals, 0);
    expect(people.portraitRecord, 'portrait-original');
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف عکس'));
    await tester.pumpAndSettle();
    expect(people.portraitRemovals, 1);
    expect(find.byTooltip('افزودن عکس'), findsOneWidget);
  });

  testWidgets('overview shows at most three real important events with detail links', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PersonnelActivityFeedSlot(
      records: const [
        {'name': 'old', 'kind': 'history', 'title': 'سابقه قدیمی', 'record_date': '2024-01-01'},
        {'name': 'doc', 'kind': 'document', 'title': 'مدرک جدید', 'record_date': '2025-01-04'},
        {'name': 'time', 'kind': 'attendance', 'title': 'تردد عادی', 'record_date': '2025-12-01'},
        {'name': 'eval', 'kind': 'evaluation', 'title': 'ارزیابی', 'record_date': '2025-01-02'},
        {'name': 'note', 'kind': 'history', 'title': 'رویداد پرونده', 'record_date': '2025-01-03'},
      ],
      onRecord: (row) => opened.add(row['name'] as String),
    ))));
    expect(find.text('سابقه قدیمی'), findsNothing);
    expect(find.text('تردد عادی'), findsNothing);
    expect(find.text('۳ مورد اخیر'), findsOneWidget);
    await tester.tap(find.text('مدرک جدید'));
    expect(opened, ['doc']);
  });

  testWidgets('local record transfer is only in the management menu', (tester) async {
    const action = 'انتقال سوابق پرسنل محلی';
    const empty = 'پرسنل محلی برای انتقال در این دفتر وجود ندارد.';
    final people = _FakePeopleRepo();
    await _pumpDetail(tester, people: people, fileRepo: _FakeFileRepo());
    expect(find.text(action), findsNothing);
    expect(find.text(empty), findsNothing);
    await tester.tap(find.byTooltip('عملیات مدیریتی پرونده'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action));
    await tester.pumpAndSettle();
    expect(find.text(empty), findsOneWidget);

    people.canEdit = false;
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpDetail(tester, people: people, fileRepo: _FakeFileRepo());
    expect(find.byTooltip('عملیات مدیریتی پرونده'), findsNothing);
  });

  group('Capability 4: Direct Manager & Service Length', () {
    testWidgets('tenure stays in overview and manager moves to organization',
        (tester) async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo();
      final observer = _Observer();

      await _pumpDetail(tester,
          people: people, fileRepo: fileRepo, observer: observer);

      expect(find.text('سابقه همکاری'), findsOneWidget);
      expect(find.text('مشاهده سوابق'), findsNothing);
      await _tapText(tester, 'اطلاعات پرسنلی');
      expect(find.text('مدیر مستقیم'), findsNothing);
      expect(find.text('سابقه خدمت'), findsNothing);
      expect(find.text('ویرایش اطلاعات'), findsNothing);
      await _tapText(tester, 'اطلاعات سازمانی');
      expect(find.text('مدیر مستقیم'), findsOneWidget);
      expect(find.text('سهراب سپهری'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.text('مدیر مستقیم'), findsNothing);
      expect(find.text('اطلاعات سازمانی'), findsOneWidget);
    });

    testWidgets(
        'sparse fixture shows ثبت نشده and manager tile is not tappable',
        (tester) async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo()
        ..fileResult = PersonnelFile.fromJson(sparseFileJson);
      final observer = _Observer();

      await _pumpDetail(tester,
          people: people, fileRepo: fileRepo, observer: observer);

      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'اطلاعات سازمانی');
      expect(find.text('مدیر مستقیم'), findsOneWidget);
      expect(find.text('سابقه خدمت'), findsNothing);
      expect(find.text('ثبت نشده'), findsWidgets);

      // Tapping manager tile when employee ID is empty does NOT push route
      observer.routes.clear();
      await tester.tap(find.text('مدیر مستقیم'));
      await tester.pumpAndSettle();
      expect(observer.routes, isEmpty);
    });

    testWidgets('LOCAL- manager name is masked to ثبت نشده', (tester) async {
      final people = _FakePeopleRepo();
      final maskedJson = Map<String, dynamic>.from(fullFileJson);
      maskedJson['organization'] = {
        'company': 'شرکت نمونه',
        'department': 'فروش',
        'department_name': 'فروش',
        'designation': 'کارشناس',
        'branch': 'تهران',
        'reports_to': {
          'employee': 'LOCAL-MGR',
          'name': 'LOCAL-مدیر موقت',
        },
      };
      final fileRepo = _FakeFileRepo()
        ..fileResult = PersonnelFile.fromJson(maskedJson);

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'اطلاعات سازمانی');
      expect(find.text('LOCAL-مدیر موقت'), findsNothing);
      expect(find.text('ثبت نشده'), findsAtLeast(1));
    });

    testWidgets(
        'local person never uses the technical id as a shared personnel code',
        (tester) async {
      final localProfile = <String, dynamic>{
        'id': 'LOCAL-person',
        'display_name': 'علی رضایی',
        'job_title': 'کارشناس منابع انسانی',
        'department': 'منابع انسانی',
        'employee_code': 'LOCAL-person',
        'mobile': '09121234567',
        'employee_gender': 'Male',
        'birth_date': '1992-05-11',
        'date_of_joining': '2024-04-21',
        'employment_type': 'تمام وقت',
        'city': 'تهران',
      };
      final people = _FakePeopleRepo()
        ..customDetail = {
          'profile': localProfile,
          'records': <Map<String, dynamic>>[],
          'revision': 'rev-local-1',
          'can_edit': true,
        };
      final fileRepo = _FakeFileRepo();

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      void assertNoLocalText(String screen) {
        final texts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
            .toList();
        expect(
            texts.where((t) =>
                t.startsWith('LOCAL-') ||
                t.startsWith('personnel-import-') ||
                t.contains('LOCAL-person')),
            isEmpty,
            reason: '$screen contains local ID leak: $texts');
      }

      // Overview page
      assertNoLocalText('overview');
      expect(find.text('کد پرسنلی: ثبت نشده'), findsOneWidget);

      // Personal info page
      await _tapText(tester, 'اطلاعات پرسنلی');
      assertNoLocalText('personal info page');
      expect(find.text('کد پرسنلی: ثبت نشده'), findsOneWidget);

      // Section: اطلاعات فردی
      await _tapText(tester, 'اطلاعات فردی');
      assertNoLocalText('personal details');
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      // Section: اطلاعات سازمانی
      await _tapText(tester, 'اطلاعات سازمانی');
      assertNoLocalText('organization details');
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      // Section: اطلاعات استخدامی
      await _tapText(tester, 'اطلاعات استخدامی');
      assertNoLocalText('employment category');
      expect(find.text('ثبت نشده'), findsWidgets);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      // Section: قراردادها
      await _tapText(tester, 'قراردادها');
      assertNoLocalText('contracts category');
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    });
  });

  group('Capability 5: Activity Feed', () {
    testWidgets('overview shows three important records and preserves full history',
        (tester) async {
      final people = _FakePeopleRepo();
      people.customDetail = {
        ...await people.detail('PARTY-42'),
        'records': [
          for (final (title, kind, day) in [
            ('تردد روزانه', 'attendance', '06'),
            ('بارگذاری مدرک', 'document', '05'),
            ('ارزیابی دوره', 'evaluation', '04'),
            ('تغییر سمت', 'history', '03'),
            ('مدرک قدیمی', 'document', '02'),
          ])
            {'name': 'REC-$day', 'title': title, 'kind': kind,
             'record_date': '2026-09-$day'},
        ],
      };
      final fileRepo = _FakeFileRepo();
      final observer = _Observer();
      await _pumpDetail(tester,
          people: people, fileRepo: fileRepo, observer: observer);
      expect(find.text('آخرین فعالیت‌های مهم'), findsOneWidget);
      expect(find.text('تردد روزانه'), findsNothing);
      expect(find.text('۳ مورد اخیر'), findsOneWidget);
      await _tapText(tester, 'سوابق');
      observer.routes.clear();
      await _tapText(tester, 'مشاهده همه فعالیت‌ها');

      expect(observer.routes, hasLength(1));
      expect(find.text('ثبت کارکرد ماهانه'), findsOneWidget);
    });

    testWidgets('sparse fixture shows empty activity message', (tester) async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo()
        ..fileResult = PersonnelFile.fromJson(sparseFileJson);

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      expect(find.text('فعالیتی ثبت نشده است'), findsOneWidget);
    });

    testWidgets('offline legacy fallback converts legacy records to activity',
        (tester) async {
      final people = _FakePeopleRepo()
        ..customDetail = {
          'profile': {
            'id': 'PARTY-42',
            'display_name': 'امیر موفق',
            'job_title': 'فروش',
            'department': 'فروش',
            'date_of_joining': '2024-01-01',
          },
          'records': [
            {
              'name': 'REC-1',
              'kind': 'history',
              'title': 'سابقه ارتقای دستی',
              'record_date': '2026-09-01',
            }
          ],
          'revision': 'r1',
          'offline': true,
        };
      final fileRepo = _FakeFileRepo()
        ..fileError = const ApiException(
          message: 'شبکه در دسترس نیست',
          kind: ApiFailureKind.network,
          statusCode: 404,
        );

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      expect(find.text('سابقه ارتقای دستی'), findsOneWidget);
    });
  });

  group('Capability 3: Documents', () {
    testWidgets(
        'full fixture renders document statuses, categories and details',
        (tester) async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo();
      final observer = _Observer();

      await _pumpDetail(tester,
          people: people, fileRepo: fileRepo, observer: observer);

      // Switch to tab 3 (مدارک)
      await _tapText(tester, 'مدارک');

      expect(find.text('مدارک پرونده'), findsOneWidget);

      // Check document titles
      expect(find.text('کارت ملی هوشمند'), findsOneWidget);
      expect(find.text('گواهی‌نامه رانندگی'), findsOneWidget);
      expect(find.text('گذرنامه بین‌المللی'), findsOneWidget);
      expect(find.text('دانشنامه کارشناسی'), findsOneWidget);

      // Check status chip labels
      expect(find.text('معتبر'), findsOneWidget);
      expect(find.text('رو به انقضا'), findsOneWidget);
      expect(find.text('منقضی'), findsOneWidget);
      expect(find.text('بدون تاریخ انقضا'), findsOneWidget);

      // Category choice chips
      expect(find.text('همه'), findsOneWidget);

      // Tap on document opens document details page
      observer.routes.clear();
      await tester.tap(find.text('کارت ملی هوشمند'));
      await tester.pumpAndSettle();

      expect(observer.routes, hasLength(1));
      expect(find.text('جزئیات مدرک'), findsOneWidget);
      expect(find.text('مشاهده/دانلود فایل'), findsOneWidget);

      // Tap download file
      await tester.tap(find.text('مشاهده/دانلود فایل'));
      await tester.pumpAndSettle();
      expect(people.recordFetched, 'DOC-1');
    });

    testWidgets('category choice chip filters documents', (tester) async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo();

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);
      await _tapText(tester, 'مدارک');

      expect(find.text('دانشنامه کارشناسی'), findsOneWidget);
      expect(find.text('تحصیلی'), findsOneWidget);

      // Filter by education
      await _tapText(tester, 'تحصیلی');
      await tester.pumpAndSettle();

      expect(find.text('دانشنامه کارشناسی'), findsOneWidget);
      expect(find.text('کارت ملی هوشمند'), findsNothing);
    });

    testWidgets('sparse documents show empty notice', (tester) async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo()
        ..fileResult = PersonnelFile.fromJson(sparseFileJson);

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);
      await _tapText(tester, 'مدارک');

      expect(find.text('مدرکی ثبت نشده است.'), findsOneWidget);
    });
  });

  group('Capability 1: Contracts', () {
    testWidgets('personnel overview renders a real open-request count and confirmed zero', (tester) async {
      final fileRepo = _FakeFileRepo()..fileResult = PersonnelFile.fromJson({
        ...fullFileJson, 'open_requests': {'state': 'ready', 'count': 7}, 'document_followup_count': 0,
      });
      await _pumpDetail(tester, people: _FakePeopleRepo(), fileRepo: fileRepo);
      expect(find.text('درخواست‌های باز'), findsOneWidget);
      expect(find.text('۷'), findsWidgets);
      expect(find.text('۰'), findsWidgets);
    });

    testWidgets('employment change uses the existing dated form and sends a native key', (tester) async {
      final people = _FakePeopleRepo()..canEdit = true;
      final fileRepo = _FakeFileRepo();
      await _pumpDetail(tester, people: people, fileRepo: fileRepo);
      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'اطلاعات استخدامی');
      await _tapText(tester, 'ثبت تغییر نوع همکاری');
      final selector = find.descendant(
          of: find.byWidgetPredicate((w) => w is AppSelectField && w.label == 'نوع همکاری جدید'),
          matching: find.byType(InkWell));
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await _tapText(tester, 'همکاری موقت');
      final reason = find.descendant(
          of: find.byWidgetPredicate((w) => w is AppTextField && w.label == 'دلیل تغییر'),
          matching: find.byType(TextFormField));
      await tester.ensureVisible(reason);
      await tester.enterText(reason, 'آزمون تغییر');
      await _tapText(tester, 'ذخیره');
      expect(fileRepo.lastAddedPromotion?['employmentType'], 'TEMP');
      expect(fileRepo.lastAddedPromotion?['remarks'], 'آزمون تغییر');
    });

    testWidgets('draft and future contracts do not replace the current contract',
        (tester) async {
      final fileRepo = _FakeFileRepo()
        ..fileResult = PersonnelFile.fromJson({
          ...fullFileJson,
          'contracts': [
            {'name': 'draft', 'docstatus': 0, 'state': 'draft'},
            {'name': 'upcoming', 'docstatus': 1, 'state': 'upcoming'},
          ],
        });
      expect(currentContract(fileRepo.fileResult!), isNull);
      await _pumpDetail(tester, people: _FakePeopleRepo(), fileRepo: fileRepo);
      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'قراردادها');
      expect(find.text('سوابق قراردادها'), findsOneWidget);
      expect(find.text('پیش‌نویس'), findsOneWidget);
      expect(find.text('آینده'), findsOneWidget);
    });

    testWidgets('benefits show the effective HRMS assignment instead of legacy amounts',
        (tester) async {
      final fileRepo = _FakeFileRepo()
        ..fileResult = PersonnelFile.fromJson({
          ...fullFileJson,
          'salary': {
            'visible': true,
            'current': {
              'from_date': '2026-01-01', 'base': 1234567,
              'variable': 22, 'currency': 'IRR', 'salary_structure': 'ساختار آزمایشی',
            },
          },
        });
      await _pumpDetail(tester, people: _FakePeopleRepo(), fileRepo: fileRepo);
      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'حقوق و مزایا');
      expect(find.text('حقوق و مزایای فعلی'), findsOneWidget);
      expect(find.text('ساختار آزمایشی'), findsOneWidget);
      expect(find.text('تاریخ اثر'), findsOneWidget);
      expect(find.text('جزئیات پرداخت'), findsNothing);
    });

    testWidgets(
        'full fixture renders contracts with chips, dates and remaining days',
        (tester) async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo();

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      // Navigate to 'اطلاعات پرسنلی' -> 'قراردادها'
      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'قراردادها');

      expect(find.text('قرارداد فعلی'), findsOneWidget);
      expect(find.text('سوابق قراردادها'), findsOneWidget);
      expect(find.text('تاریخ شروع'), findsNWidgets(4));
      expect(find.text('تاریخ پایان'), findsNWidgets(4));

      // State chips
      expect(find.text('در جریان'), findsOneWidget);
      expect(find.text('آینده'), findsOneWidget);
      expect(find.text('منقضی'), findsNWidgets(2));
      expect(find.text('امضا نشده'), findsOneWidget);

      // Remaining days in Persian digits
      expect(find.text('۸۰ روز مانده'), findsOneWidget);
      expect(find.text('۴۴۵ روز مانده'), findsOneWidget);

      // Download file button on active contract
      expect(find.text('مشاهده فایل'), findsOneWidget);
      await tester.tap(find.text('مشاهده فایل'));
      await tester.pumpAndSettle();
      expect(fileRepo.contractFileCalled, isTrue);
    });

    testWidgets('sparse contracts show ثبت نشده and never dashes',
        (tester) async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo()
        ..fileResult = PersonnelFile.fromJson(sparseFileJson);

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'قراردادها');

      expect(find.text('ثبت نشده'), findsAtLeast(2));
      expect(find.widgetWithText(PersonnelContractsSlot, '—'), findsNothing);
      expect(find.widgetWithText(PersonnelContractsSlot, '-'), findsNothing);
    });

    testWidgets('HR manager can register an existing external contract',
        (tester) async {
      final people = _FakePeopleRepo()..canEdit = true;
      final fileRepo = _FakeFileRepo();

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'قراردادها');

      await _tapText(tester, 'ثبت قرارداد خارجی موجود');
      expect(find.text('اطلاعات قرارداد'), findsOneWidget);

      expect(find.byType(ExpansionTile), findsNothing);

      // Fill form fields
      tester
          .widgetList<AsoudFormDateField>(find.byType(AsoudFormDateField))
          .first
          .controller
          .text = '2025-03-21';
      tester
          .widgetList<AsoudFormDateField>(find.byType(AsoudFormDateField))
          .last
          .controller
          .text = '2026-03-20';
      await tester.pumpAndSettle();

      await tester.enterText(
          find.descendant(
              of: find.byWidgetPredicate((w) => w is AppTextField && w.label == 'شرح قرارداد'),
              matching: find.byType(TextFormField)),
          'قرارداد آزمایشی جدید');

      // Toggle signed switch
      await _tapText(tester, 'امضا شده');
      tester
          .widgetList<AsoudFormDateField>(find.byType(AsoudFormDateField))
          .singleWhere((field) => field.label == 'تاریخ واقعی امضا')
          .controller
          .text = '2025-03-21';

      // Save contract
      await _tapText(tester, 'ذخیره');

      expect(fileRepo.savedContractCalled, isTrue);
      expect(fileRepo.lastSavedContract!['terms'], 'قرارداد آزمایشی جدید');
      expect(fileRepo.lastSavedContract!['isSigned'], isTrue);
      expect(fileRepo.lastSavedContract!['signatureMethod'], 'physical');
      expect(fileRepo.lastSavedContract!['signedOn'], '2025-03-21');
    });

    testWidgets('non-HR manager cannot register an external contract', (tester) async {
      final people = _FakePeopleRepo()..canEdit = false;
      final fileRepo = _FakeFileRepo();

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'قراردادها');

      expect(find.text('ثبت قرارداد خارجی موجود'), findsNothing);
    });
  });

  group('Capability 2: Promotion', () {
    testWidgets('organizational change opens from organization and saves via promotion',
        (tester) async {
      final people = _FakePeopleRepo()..canEdit = true;
      final fileRepo = _FakeFileRepo();

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'اطلاعات استخدامی');
      expect(find.text('ثبت تغییرات سازمانی'), findsNothing);
      expect(find.text('سابقه همکاری'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await _tapText(tester, 'اطلاعات سازمانی');

      await _tapText(tester, 'ثبت تغییرات سازمانی');
      expect(find.text('اطلاعات تغییر'), findsOneWidget);

      expect(find.byType(ExpansionTile), findsNothing);

      // Enter date
      tester
          .widget<AsoudFormDateField>(find.byType(AsoudFormDateField))
          .controller
          .text = '2026-01-01';
      await tester.pumpAndSettle();

      // Select job title dropdown
      final selector = find.descendant(
          of: find.byWidgetPredicate((w) => w is AppSelectField && w.label == 'عنوان شغلی جدید'),
          matching: find.byType(InkWell));
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await _tapText(tester, 'سرپرست فروش');

      // Enter remarks
      await tester.enterText(find.descendant(
          of: find.byWidgetPredicate((w) => w is AppTextField && w.label == 'دلیل تغییر'),
          matching: find.byType(TextFormField)),
          'ارتقا بر اساس ارزیابی عملکرد');

      // Save promotion
      await _tapText(tester, 'ذخیره');
      await tester.pumpAndSettle();

      expect(fileRepo.addedPromotionCalled, isTrue);
      expect(fileRepo.lastAddedPromotion!['designation'], 'سرپرست فروش');
      expect(fileRepo.lastAddedPromotion!['remarks'],
          'ارتقا بر اساس ارزیابی عملکرد');
    });

    testWidgets('read-only personnel cannot open organizational change',
        (tester) async {
      final people = _FakePeopleRepo()..canEdit = false;
      final fileRepo = _FakeFileRepo();

      await _pumpDetail(tester, people: people, fileRepo: fileRepo);

      await _tapText(tester, 'اطلاعات پرسنلی');
      await _tapText(tester, 'اطلاعات سازمانی');

      expect(find.text('ثبت تغییرات سازمانی'), findsNothing);
    });
  });

  testWidgets('personal view and edit share the dossier header and preserve RTL',
      (tester) async {
    final people = _FakePeopleRepo();
    final detail = await people.detail('PARTY-42');
    people.customDetail = {
      ...detail,
      'profile': {...detail['profile'] as Map, 'alias_name': 'نام فعلی'},
    };
    await _pumpDetail(tester, people: people, fileRepo: _FakeFileRepo(), width: 320);
    await _tapText(tester, 'اطلاعات پرسنلی');
    await _tapText(tester, 'اطلاعات فردی');
    expect(find.byTooltip('ویرایش اطلاعات فردی'), findsOneWidget);
    expect(find.text('ویرایش اطلاعات فردی'), findsNothing);
    final header = find.descendant(
        of: find.byType(AppBar), matching: find.text('امیر موفق'));
    expect(header, findsOneWidget);
    expect(Directionality.of(tester.element(header)), TextDirection.rtl);
    expect(tester.getCenter(find.text('نام مستعار')).dx,
        greaterThan(tester.getCenter(find.text('نام فعلی')).dx));
    expect(find.byType(VerticalDivider), findsWidgets);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byTooltip('ویرایش اطلاعات فردی'));
    await tester.pumpAndSettle();
    expect(header, findsOneWidget);
    expect(Directionality.of(tester.element(header)), TextDirection.rtl);
    final alias = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is AppTextField && widget.label == 'نام مستعار'),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(alias);
    await tester.enterText(alias, 'نام تازه');
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(find.text('خروج بدون ذخیره؟'), findsOneWidget);
    await tester.tap(find.text('ادامه ویرایش'));
    await tester.pumpAndSettle();
    expect(find.text('نام تازه'), findsOneWidget);
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خروج بدون ذخیره'));
    await tester.pumpAndSettle();
    expect(find.text('نام فعلی'), findsOneWidget);
    expect(find.text('نام تازه'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('organization shows only allocation fields and opens the existing editor',
      (tester) async {
    final people = _FakePeopleRepo();
    final detail = await people.detail('PARTY-42');
    people.customDetail = {
      ...detail,
      'profile': {
        ...detail['profile'] as Map,
        'company': 'OFFICE',
        'employee_id': 'HR-EMP-0042',
        'office_label': 'دفتر فروش',
        'organization_label': 'سازمان نمونه',
        'department_label': 'واحد نمونه',
        'job_title_label': 'متصدی چارت',
        'chart_managed': true,
        'assignment_date': '2025-03-24',
      },
    };
    await _pumpDetail(tester, people: people, fileRepo: _FakeFileRepo(), width: 320);
    await _tapText(tester, 'اطلاعات پرسنلی');
    await _tapText(tester, 'اطلاعات سازمانی');
    expect(find.text('دفتر فروش'), findsOneWidget);
    expect(find.text('متصدی چارت'), findsOneWidget);
    expect(find.text('تاریخ استخدام'), findsNothing);
    expect(find.text('پایان قرارداد'), findsNothing);
    await tester.tap(find.byTooltip('ویرایش اطلاعات سازمانی'));
    await tester.pumpAndSettle();
    expect(find.text('مدیریت انتساب در ساختار سازمانی'), findsOneWidget);
    expect(find.text('ذخیره'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('Responsive Layout', () {
    testWidgets('a file without salary access keeps navigation without salary data',
        (tester) async {
      await _pumpDetail(tester,
          people: _FakePeopleRepo(),
          fileRepo: _FakeFileRepo()
            ..fileResult = PersonnelFile.fromJson({
              ...fullFileJson,
              'salary': {'visible': false},
            }));
      await _tapText(tester, 'اطلاعات پرسنلی');
      expect(find.text('حضور و غیاب'), findsOneWidget);
      await _tapText(tester, 'حقوق و مزایا');
      expect(find.text('مجوز مشاهده اطلاعات حقوق را ندارید.'), findsOneWidget);
      expect(find.text('ساختار حقوق مؤثر'), findsNothing);
    });

    for (final width in [320.0, 390.0, 430.0]) {
      testWidgets('renders all overview and subpages cleanly at width $width',
          (tester) async {
        final people = _FakePeopleRepo();
        final fileRepo = _FakeFileRepo()
          ..fileResult = PersonnelFile.fromJson({
            ...fullFileJson,
            'salary': {'visible': true},
          });

        await _pumpDetail(tester,
            people: people, fileRepo: fileRepo, width: width);

        expect(tester.takeException(), isNull);
        for (final metric in [
          'سابقه همکاری', 'پایان قرارداد', 'مانده مرخصی', 'غیبت و تأخیر',
          'درخواست‌های باز', 'مدارک نیازمند پیگیری',
        ]) {
          expect(find.text(metric), findsOneWidget);
        }
        expect(find.text('آخرین فعالیت‌های مهم'), findsOneWidget);

        // Switch to documents tab
        await _tapText(tester, 'مدارک');
        expect(tester.takeException(), isNull);
        expect(find.text('مدارک پرونده'), findsOneWidget);

        // Switch to personal info page
        await _tapText(tester, 'اطلاعات پرسنلی');
        expect(tester.takeException(), isNull);
        const cards = [
          'اطلاعات فردی', 'اطلاعات سازمانی', 'اطلاعات استخدامی',
          'قراردادها', 'حقوق و مزایا', 'حضور و غیاب',
        ];
        var previousTop = 0.0;
        for (final title in cards) {
          final card = find.text(title);
          expect(card, findsOneWidget);
          expect(Directionality.of(tester.element(card)), TextDirection.rtl);
          expect(find.ancestor(
            of: card,
            matching: find.byWidgetPredicate(
              (widget) => widget is Material && widget.color == Colors.white,
            ),
          ), findsWidgets);
          final top = tester.getTopLeft(card).dy;
          expect(top, greaterThan(previousTop));
          previousTop = top;
        }

        // Open contracts
        await _tapText(tester, 'قراردادها');
        expect(tester.takeException(), isNull);
        expect(find.text('قرارداد فعلی'), findsOneWidget);
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();

        // Open employment
        await _tapText(tester, 'اطلاعات استخدامی');
        expect(tester.takeException(), isNull);
        expect(find.text('ثبت تغییرات سازمانی'), findsNothing);
        expect(find.text('آخرین تغییر وضعیت'), findsOneWidget);
      });
    }
  });

  group('Shared Helpers with Concrete Values', () {
    test('capText masks empty and LOCAL- IDs to ثبت نشده', () {
      expect(capText('علی رضایی'), 'علی رضایی');
      expect(capText(''), capEmpty);
      expect(capText(null), capEmpty);
      expect(capText('   '), capEmpty);
      expect(capText('LOCAL-EMP-001'), capEmpty);
      expect(capText('LOCAL-کارمند'), capEmpty);
    });

    test('capIsLtr detects Latin/ASCII and numbers vs Persian script', () {
      expect(capIsLtr('EMP-42'), isTrue);
      expect(capIsLtr('person@example.com'), isTrue);
      expect(capIsLtr('09121234567'), isTrue);
      expect(capIsLtr('علی رضایی'), isFalse);
      expect(capIsLtr('فروشگاه مرکزی'), isFalse);
    });

    test('capDate formats ISO dates to Jalali and empty to ثبت نشده', () {
      expect(capDate('2024-03-21'), '۱۴۰۳/۰۱/۰۲');
      expect(capDate(''), capEmpty);
      expect(capDate('  '), capEmpty);
    });

    test('contract status helpers return concrete labels and colors', () {
      final file = PersonnelFile.fromJson(fullFileJson);
      final active = file.contracts.firstWhere((c) => c.state == 'active');
      final upcoming = file.contracts.firstWhere((c) => c.state == 'upcoming');
      final expired = file.contracts.firstWhere((c) => c.state == 'expired');
      final unsigned = file.contracts.firstWhere((c) => c.state == 'unsigned');

      expect(contractStateLabel(active), 'در جریان');
      expect(contractStateColor(active), AsoudColors.success);
      expect(daysRemainingLabel(active), '۸۰ روز مانده');

      expect(contractStateLabel(upcoming), 'آینده');
      expect(contractStateColor(upcoming), AsoudColors.warning);
      expect(daysRemainingLabel(upcoming), '۴۴۵ روز مانده');

      expect(contractStateLabel(expired), 'منقضی');
      expect(contractStateColor(expired), AsoudColors.danger);
      expect(daysRemainingLabel(expired), 'منقضی');

      expect(contractStateLabel(unsigned), 'امضا نشده');
      expect(contractStateColor(unsigned), AsoudColors.warning);

      expect(currentContract(file)?.name, 'CONT-ACTIVE');
      expect(serviceLengthLabel(file), '۲ سال و ۱ ماه');
    });

    test('document status helpers return concrete colors', () {
      final file = PersonnelFile.fromJson(fullFileJson);
      final valid = file.documents.firstWhere((d) => d.status == 'valid');
      final expiring = file.documents.firstWhere((d) => d.status == 'expiring');
      final expired = file.documents.firstWhere((d) => d.status == 'expired');
      final noExpiry =
          file.documents.firstWhere((d) => d.status == 'no_expiry');

      expect(valid.statusLabel, 'معتبر');
      expect(documentStatusColor(valid), AsoudColors.success);

      expect(expiring.statusLabel, 'رو به انقضا');
      expect(documentStatusColor(expiring), AsoudColors.warning);

      expect(expired.statusLabel, 'منقضی');
      expect(documentStatusColor(expired), AsoudColors.danger);

      expect(noExpiry.statusLabel, 'بدون تاریخ انقضا');
      expect(documentStatusColor(noExpiry), AsoudColors.muted);
    });

    test('capDetails translates organizational field names to Persian', () {
      const input =
          'Designation: مدیر | Department: مالی | Branch: مرکز | Reports To: مدیرعامل | Salary Structure: قانون کار';
      final translated = capDetails(input);
      expect(translated.contains('سمت: مدیر'), isTrue);
      expect(translated.contains('واحد: مالی'), isTrue);
      expect(translated.contains('شعبه: مرکز'), isTrue);
      expect(translated.contains('مدیر مستقیم: مدیرعامل'), isTrue);
      expect(translated.contains('ساختار حقوقی: قانون کار'), isTrue);
    });

    test('capEventIcon and capEventColor resolve distinct events', () {
      expect(capEventIcon('joining', ''), Icons.person_add);
      expect(capEventColor('joining'), AsoudColors.success);

      expect(capEventIcon('promotion', ''), Icons.trending_up);
      expect(capEventColor('promotion'), AsoudColors.purple);

      expect(capEventIcon('salary', ''), Icons.payments);
      expect(capEventColor('salary'), AsoudColors.warning);

      expect(capEventIcon('transfer', ''), Icons.compare_arrows);
      expect(capEventColor('transfer'), AsoudColors.cyan);

      expect(capEventIcon('relieving', ''), Icons.logout);
      expect(capEventColor('relieving'), AsoudColors.danger);

      expect(capEventIcon('other', 'تمدید قرارداد'), Icons.description);
    });
  });

  group('Shared Data Loader (loadPersonnelFile)', () {
    test('loads PersonnelFile directly from repository when available',
        () async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo();

      final file = await loadPersonnelFile(
        id: 'PARTY-42',
        repository: people,
        fileRepository: fileRepo,
      );

      expect(file, isNotNull);
      expect(file!.profileId, 'PARTY-42');
      expect(file.header.name, 'امیر موفق');
    });

    test(
        'returns null when fileRepository is null (skipping file-only capabilities)',
        () async {
      final people = _FakePeopleRepo();

      final file = await loadPersonnelFile(
        id: 'PARTY-42',
        repository: people,
        fileRepository: null,
      );

      expect(file, isNull);
    });

    test(
        'falls back to personnelFileFromLegacy on offline failure or 404 ApiException',
        () async {
      final people = _FakePeopleRepo();
      final fileRepo = _FakeFileRepo()
        ..fileError = const ApiException(
          message: 'یافت نشد',
          kind: ApiFailureKind.server,
          statusCode: 404,
        );

      final file = await loadPersonnelFile(
        id: 'PARTY-42',
        repository: people,
        fileRepository: fileRepo,
      );

      expect(file, isNotNull);
      expect(file!.header.name, 'امیر موفق');
    });

    test('falls back to personnelFileFromLegacy for local IDs and local demo',
        () async {
      final people = _FakePeopleRepo()..isLocalDemo = true;
      final fileRepo = _FakeFileRepo()..fileError = Exception('هر خطایی');

      final file = await loadPersonnelFile(
        id: 'LOCAL-P1',
        repository: people,
        fileRepository: fileRepo,
      );

      expect(file, isNotNull);
      expect(file!.header.name, 'امیر موفق');
    });
  });
}
