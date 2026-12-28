import '../../helpers/authorized_test_client.dart';
import 'dart:io';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/hr/domain/hr_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_models.dart';
import 'package:asoud_erp/features/hr/presentation/pages/hr_home_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client extends Mock implements FrappeClient {}

class _Files extends Fake implements PersonnelFileRepository {
  @override
  Future<PersonnelFile> file(String id) async => PersonnelFile.fromJson({
        'profile_id': id,
        'detail': await _People().detail(id),
      });
}

class _Hr extends Fake implements HrRepository {
  @override
  Future<HrDashboard> dashboard(String company) async => const HrDashboard(
      employee: HrEmployee(
          id: 'EMP-42',
          name: 'سارا کریمی',
          company: 'office',
          partyProfile: 'PARTY-1'));
}

class _People extends Fake implements PersonnelRepository {
  @override
  void dispose() {}
  bool failed = true;
  bool offline = true;
  int retries = 0;
  String? imported;
  final profile = <String, dynamic>{
    'id': 'PARTY-1',
    'display_name': 'سارا کریمی',
    'job_title': 'کارشناس فروش',
    'department': 'فروش',
    'employment_type': 'تمام وقت',
    'employee_code': 'EMP-42',
    'shared_person_code': '86000042',
    'date_of_joining': '1403/01/01',
  };
  @override
  Future<Map<String, dynamic>> list(String company) async => {
        'rows': [profile],
        'can_edit': true,
      };
  @override
  Future<Map<String, dynamic>> detail(String id) async => {
        'profile': profile,
        'records': <Map<String, dynamic>>[],
        'revision': 'revision-7',
        'can_edit': true,
        'offline': offline,
        'pending_sync': true,
        'sync_failed': failed,
      };
  @override
  Future<void> retryFailed(String id) async {
    expect(id, 'PARTY-1');
    retries++;
    failed = false;
  }

  @override
  Future<List<Map<String, dynamic>>> localImportCandidates() async => [
        {
          'id': 'LOCAL-source',
          'display_name': 'پرونده محلی',
          'national_id': '123'
        }
      ];
  @override
  Future<Map<String, int>> previewLocalImport(String localId) async {
    expect(localId, 'LOCAL-source');
    return {'history': 2};
  }
  @override
  Future<void> importLocalRecords(String source, String target) async {
    imported = '$source->$target';
  }
}

class _Pushes extends NavigatorObserver {
  final routes = <Route<dynamic>>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.add(route);
}

Future<void> _tap(WidgetTester tester, String label,
    {bool settle = true}) async {
  final target = find.text(label);
  await tester.scrollUntilVisible(target, 200,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  testWidgets('HR home my profile pushes the historical detail directly',
      (tester) async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    when(() => client.serverIdentity).thenReturn('https://erp.example');
    when(() => client.authenticationChanges)
        .thenAnswer((_) => const Stream<bool>.empty());
    when(() => client.getCurrentUser()).thenAnswer((_) async =>
        const FrappeUserContext(
            userId: 'hr', fullName: 'سارا کریمی', roles: ['HR Manager']));
    when(() => client.callMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {
              'message': {'data': await _People().detail('PARTY-1')}
            });
    final observer = _Pushes();
    await tester.pumpWidget(MultiRepositoryProvider(
        providers: [
          RepositoryProvider<HrRepository>.value(value: _Hr()),
          RepositoryProvider<FrappeApiClient>.value(value: client),
          RepositoryProvider<PersonnelFileRepository>.value(value: _Files()),
        ],
        child: MaterialApp(
            navigatorObservers: [observer],
            home: const HrHomePage(company: 'office'))));
    await tester.pumpAndSettle();
    observer.routes.clear();
    await _tap(tester, 'پرونده من');
    expect(observer.routes, hasLength(1));
    expect(find.byType(PersonnelDetailPage), findsOneWidget);
    expect(
        tester.widget<PersonnelDetailPage>(find.byType(PersonnelDetailPage)).id,
        'PARTY-1');
    expect(find.byType(HrProfilePage), findsNothing);
  });

  testWidgets(
      'personnel list does not offer legacy account and access actions',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: PersonnelPage(company: 'office', repository: _People())));
    await tester.pumpAndSettle();
    expect(find.byTooltip('مدیریت دسترسی'), findsNothing);
    for (final label in [
      'مدیریت دسترسی',
      'ایجاد/تغییر حساب کاربری',
      'ارسال مجدد دعوت',
      'مشاهده سوابق ورود'
    ]) {
      expect(find.text(label), findsNothing);
    }
    expect(find.text('حذف حساب کاربری'), findsNothing);
  });

  test('only the historical personnel detail page exists', () {
    final directory = Directory('lib/features/hr/presentation/pages');
    expect(File('${directory.path}/personnel_file_page.dart').existsSync(),
        isFalse);
    expect(File('${directory.path}/personnel_file_sections.dart').existsSync(),
        isFalse);
    final source = directory
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .map((file) => file.readAsStringSync())
        .join('\n');
    expect(RegExp(r'class PersonnelDetailPage\b').allMatches(source),
        hasLength(1));
    expect(source.contains('PersonnelFilePage'), isFalse);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('real list row pushes exactly one detail route at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final people = _People()..failed = false;
      final observer = _Pushes();
      await tester.pumpWidget(MaterialApp(
          theme: AsoudTheme.light,
          navigatorObservers: [observer],
          home: PersonnelPage(company: 'office', repository: people)));
      await tester.pumpAndSettle();
      observer.routes.clear();
      await _tap(tester, 'سارا کریمی');
      expect(observer.routes, hasLength(1));
      expect(find.byType(PersonnelDetailPage), findsOneWidget);
      expect(
          tester
              .widget<PersonnelDetailPage>(find.byType(PersonnelDetailPage))
              .id,
          'PARTY-1');
      expect(find.text('پرونده پرسنلی'), findsOneWidget);
      expect(find.textContaining('86000042'), findsOneWidget);
      expect(find.textContaining('EMP-42'), findsNothing);
      expect(tester.takeException(), isNull);
      for (final label in ['سوابق', 'مدارک', 'نمای کلی']) {
        await _tap(tester, label);
        expect(observer.routes, hasLength(1));
        final portrait = find.byKey(const ValueKey('personnel-file-portrait'));
        expect(tester.getSize(portrait), const Size.square(62));
        expect(tester.takeException(), isNull);
      }
      await _tap(tester, 'اطلاعات پرسنلی');
      expect(find.text('اطلاعات استخدامی'), findsOneWidget);
      expect(observer.routes, hasLength(1));
      expect(find.byKey(const ValueKey('personnel-file-portrait')), findsOneWidget);
      expect(tester.takeException(), isNull);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(PersonnelDetailPage), findsNothing);
      expect(find.byType(PersonnelPage), findsOneWidget);
    });
  }

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('dossier keeps the company and workplace separate from the position at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final people = _People()
        ..offline = false
        ..failed = false;
      people.profile.addAll({
        'company': 'TEAM-B',
        'office_label': 'شرکت سپهر',
        'organization_label': 'هلدینگ آسمان',
        'branch': 'BR-7',
        'branch_label': 'شعبه غرب',
        'position_label': 'سرپرست گروه',
        'job_label': 'سرپرست گروه',
      });
      await tester.pumpWidget(MaterialApp(
        theme: AsoudTheme.light,
        home: PersonnelDetailPage(id: 'PARTY-1', repository: people),
      ));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const ValueKey('personnel-file-portrait'))), const Size.square(62));
      expect(find.text('عنوان شغلی: کارشناس فروش'), findsOneWidget);
      expect(find.text('جایگاه: سرپرست گروه'), findsOneWidget);
      expect(find.textContaining('شرکت سپهر'), findsOneWidget);
      expect(find.textContaining('هلدینگ آسمان'), findsOneWidget);
      expect(find.textContaining('شعبه غرب'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a historical English title flags review without repeating the independent office',
      (tester) async {
    final people = _People()..failed = false;
    people.profile.addAll({
      'office_label': 'دفتر مهر',
      'organization_label': 'دفتر مهر',
      'job_title': 'Associate',
      'position_label': 'نماینده فروش',
    });
    await tester.pumpWidget(MaterialApp(
      theme: AsoudTheme.light,
      home: PersonnelDetailPage(id: 'PARTY-1', repository: people),
    ));
    await tester.pumpAndSettle();
    expect(find.text('عنوان شغلی: نیازمند تعیین عنوان فارسی'), findsOneWidget);
    expect(find.text('جایگاه: نماینده فروش'), findsOneWidget);
    expect(find.text('شرکت و محل خدمت: دفتر مهر'), findsOneWidget);
    expect(find.textContaining('عنوان شغلی قدیمی'), findsNothing);
  });

  testWidgets('sync notice retries failed sends and refreshes state',
      (tester) async {
    final people = _People();
    await tester.pumpWidget(withAuthorizedTestUser(MaterialApp(
        home: PersonnelDetailPage(id: 'PARTY-1', repository: people))));
    await tester.pumpAndSettle();
    expect(find.text('همگام‌سازی نیازمند بررسی است'), findsOneWidget);
    await _tap(tester, 'تلاش مجدد برای همگام‌سازی');
    expect(people.retries, 1);
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    list.position.jumpTo(list.position.minScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('ذخیره روی گوشی؛ در انتظار همگام‌سازی'), findsOneWidget);
    expect(find.text('تلاش مجدد برای همگام‌سازی'), findsNothing);
  });

  testWidgets('local records import requires source and confirmation',
      (tester) async {
    final people = _People()..offline = false;
    await tester.pumpWidget(withAuthorizedTestUser(MaterialApp(
        home: PersonnelDetailPage(id: 'PARTY-1', repository: people))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('عملیات مدیریتی پرونده'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('انتقال سوابق پرسنل محلی'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(people.imported, isNull);
    await tester.tap(find.text('پرونده محلی'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('تأیید اتصال پرونده‌ها'), findsOneWidget);
    expect(people.imported, isNull);
    await tester.tap(find.text('تأیید انتقال'));
    await tester.pumpAndSettle();
    expect(people.imported, 'LOCAL-source->PARTY-1');
    expect(find.text('انتقال ثبت شد؛ وضعیت ارسال در پرونده نمایش داده می‌شود.'),
        findsOneWidget);
  });
}
