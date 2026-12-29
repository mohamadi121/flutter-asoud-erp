import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/accounting/domain/entities/detail_group.dart';
import 'package:asoud_erp/features/accounting/domain/repositories/detail_group_repository.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_form_page.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_detail_page.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_management_page.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_links_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'automatic code uses the people group and stays fixed when roles change',
      (tester) async {
    await tester
        .pumpWidget(_app(const PartyFormPage(initialRole: PartyRole.customer)));
    await tester.pumpAndSettle();
    expect(find.text('people00001'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_off_rounded), findsNothing);
    await tester.tap(find.text('پرسنل'));
    await tester.pumpAndSettle();
    expect(find.text('people00001'), findsOneWidget);
  });

  for (final (sharedCode, expectedLabel) in const <(String?, String)>[
    ('01007', '۰۱۰۰۷'),
    (null, 'ثبت نشده'),
  ]) {
    testWidgets('editing an individual shows the server code or $expectedLabel',
        (tester) async {
      await tester.pumpWidget(_app(PartyFormPage(
          initialRole: PartyRole.customer,
          profile: PartyProfile(
              id: 'p',
              kind: PartyKind.individual,
              displayName: 'علی رضایی',
              roles: const {PartyRole.customer},
              detailGroups: const {'people'},
              sharedPersonCode: sharedCode,
              floatingDetails: const [
                FloatingDetail(
                    id: 'd',
                    code: '01007',
                    title: 'علی رضایی',
                    type: 'Customer',
                    groupId: 'people')
              ]))));
      await tester.pumpAndSettle();
      final codeCard = find.ancestor(
          of: find.text('کد تفصیلی'), matching: find.byType(Card));
      expect(find.descendant(of: codeCard, matching: find.text(expectedLabel)),
          findsOneWidget);
      expect(find.text('01007'), findsNothing);
      if (sharedCode == null) {
        expect(find.text('۰۱۰۰۷'), findsNothing);
      }
      expect(find.text('people00001'), findsNothing);
    });
  }

  testWidgets('کدهای تفصیلی از پرونده مجاز باز می‌شوند', (tester) async {
    await tester.pumpWidget(_app(const PartyDetailPage(
      profile: PartyProfile(
        id: 'ASOUD-PARTY-1',
        kind: PartyKind.individual,
        displayName: 'مشتری نمونه',
        roles: {PartyRole.customer},
        detailGroups: {'10000'},
        allowedActions: {'read_codes': true},
      ),
    )));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('کدهای تفصیلی'), 250,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('کدهای تفصیلی'));
    await tester.pumpAndSettle();
    expect(find.text('تفصیلی‌های مشتری'), findsOneWidget);
    expect(find.text('افزودن کد جدید'), findsOneWidget);
  });

  testWidgets('صفحه تفصیلی‌های شخص عملیات اتصال و ایجاد را نمایش می‌دهد',
      (tester) async {
    final repository = _FakePartyRepository();
    await tester.pumpWidget(_app(PartyLinksPage(
      repository: repository,
      profile: const PartyProfile(
        id: 'ASOUD-PARTY-1',
        kind: PartyKind.individual,
        displayName: 'تأمین‌کننده نمونه',
        roles: {PartyRole.supplier},
        detailGroups: {'20000'},
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.text('تفصیلی‌های تأمین‌کننده'), findsOneWidget);
    expect(find.text('اتصال کد موجود'), findsOneWidget);
    expect(find.text('افزودن کد جدید'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });



  for (final width in [320.0, 360.0, 390.0, 430.0]) {
    testWidgets('صفحه مشخصات مشتری در عرض $width بدون overflow است',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(const PartyDetailPage(
        profile: PartyProfile(
          id: 'ASOUD-PARTY-00001',
          kind: PartyKind.individual,
          displayName: 'احمد سماوات',
          roles: {PartyRole.customer, PartyRole.supplier},
          mobile: '09121234567',
          email: 'ahmad@example.com',
          province: 'تهران',
          city: 'تهران',
          address: 'خیابان نمونه',
          creditLimit: 25000000,
          floatingDetails: [
            FloatingDetail(
              id: '10001',
              code: '10001',
              title: 'احمد سماوات',
              type: 'Customer',
              groupId: '10000',
              groupTitle: 'مشتریان',
            ),
          ],
        ),
      )));
      await tester.pumpAndSettle();
      expect(find.text('پرونده شخص و شرکت'), findsOneWidget);
      expect(find.textContaining('10001'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('تماس'), 250,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('تماس'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('ویرایش اطلاعات'), 150,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('ویرایش اطلاعات'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'ویرایش اطلاعات')).onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('صفحه مدیریت اشخاص مطابق جریان مرجع نمایش داده می‌شود',
      (tester) async {
    await tester.pumpWidget(_app(const PartyManagementPage()));
    await tester.pumpAndSettle();
    expect(find.text('اشخاص و شرکت‌ها'), findsOneWidget);
    expect(find.text('همه'), findsOneWidget);
    expect(find.text('مشتریان'), findsOneWidget);
    expect(find.text('تأمین‌کنندگان'), findsOneWidget);
    expect(find.text('پرسنل'), findsOneWidget);
    expect(find.text('شخص جدید'), findsOneWidget);
    expect(find.text('بازاریاب'), findsNothing);
    await tester.tap(find.text('شخص جدید'));
    await tester.pumpAndSettle();
    expect(find.text('حقیقی'), findsOneWidget);
    expect(find.text('حقوقی'), findsOneWidget);
    // Roles change personnel fields without changing the accounting group.
    await tester.ensureVisible(find.text('پرسنل').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('پرسنل').last);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(find.text('بازاریاب'), findsOneWidget);
    expect(find.text('فروشنده'), findsOneWidget);
    expect(find.text('صندوق'), findsOneWidget);
    expect(find.text('تنخواه‌گردان'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -520));
    await tester.pumpAndSettle();
    expect(find.text('اطلاعات اصلی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets('فرم تأمین‌کننده در عرض $width بدون overflow است',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(const PartyFormPage(
        company: 'شرکت نمونه',
        initialRole: PartyRole.supplier,
      )));
      await tester.pumpAndSettle();
      expect(find.text('ایجاد تأمین‌کننده'), findsWidgets);
      expect(find.byIcon(Icons.tag_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('فرم پرسنل نقش و اطلاعات شغلی را نمایش می‌دهد', (tester) async {
    await tester.pumpWidget(_app(const PartyFormPage(
      company: 'شرکت نمونه',
      initialRole: PartyRole.employee,
    )));
    await tester.pumpAndSettle();
    expect(find.text('ایجاد پرسنل'), findsWidgets);
    await tester.scrollUntilVisible(find.text('اطلاعات شغلی و سازمانی'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('اطلاعات شغلی و سازمانی'), findsOneWidget);
  });
}

Widget _app(Widget home) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider<PartyRepository>.value(
            value: _FakePartyRepository(home is PartyDetailPage ? [home.profile] : [])),
        RepositoryProvider<DetailGroupRepository>.value(
            value: _FakeDetailGroupRepository()),
      ],
      child: MaterialApp(
        locale: const Locale('fa'),
        theme: AsoudTheme.light,
        home: Directionality(textDirection: TextDirection.rtl, child: home),
      ),
    );

class _FakePartyRepository extends Fake implements PartyRepository, PartyDirectoryRepository {
  _FakePartyRepository([this.rows = const []]);
  final List<PartyProfile> rows;

  @override
  Future<PartyPage> page({String? company, PartyRole? role, String? search,
      int start = 0, String status = 'all', PartyKind? kind, String? review}) async =>
      (items: rows, total: rows.length, nextStart: null, allowedActions: {'create': true});
  @override
  Future<FloatingDetail> createDetail({
    required String title,
    required String type,
    required String detailGroup,
    required String profileId,
  }) async =>
      FloatingDetail(
          id: '1',
          code: '${detailGroup}00001',
          title: title,
          type: type,
          groupId: detailGroup);

  @override
  Future<void> linkDetail(
      {required String detailId, required String profileId}) async {}

  @override
  Future<void> disableParty(String id) async {}

  @override
  Future<List<PartyProfile>> list(
          {String? company, PartyRole? role, String? search}) async =>
      rows;
  @override
  Future<List<FloatingDetail>> listDetails(
          {String? detailGroup, String? search}) async =>
      const [];
  @override
  Future<String> previewNextCode(String detailGroup) async =>
      '${detailGroup}00001';
  @override
  Future<PartyProfile> save(PartyProfile profile,
          {PartyRole? primaryRole,
          Set<String> detailGroups = const {}}) async =>
      profile;
}

class _FakeDetailGroupRepository implements DetailGroupRepository {
  @override
  Future<void> disableGroup(String id) async {}
  @override
  Future<List<DetailGroup>> getGroups() async => const [
        DetailGroup(id: 'people', code: '01000', title: 'اشخاص و شرکت‌ها'),
        DetailGroup(id: '20000', code: '20000', title: 'تأمین‌کنندگان'),
        DetailGroup(id: '30000', code: '30000', title: 'پرسنل'),
      ];
  @override
  Future<DetailGroup> saveGroup(
          {required String code, required String title, String? id}) async =>
      DetailGroup(id: id ?? code, code: code, title: title);
  @override
  Future<List<DetailGroup>> seedDefaults() => getGroups();
}
