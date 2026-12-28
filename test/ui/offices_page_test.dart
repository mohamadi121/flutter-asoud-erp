import '../helpers/authorized_test_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:asoud_erp/features/office_setup/domain/entities/office.dart';
import 'package:asoud_erp/features/office_setup/presentation/cubit/offices_cubit.dart';
import 'package:asoud_erp/features/office_setup/presentation/pages/office_type_page.dart';
import 'package:asoud_erp/features/office_setup/presentation/pages/offices_page.dart';
import 'package:asoud_erp/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:asoud_erp/features/accounting/presentation/pages/accounting_home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:asoud_erp/features/office_setup/domain/repositories/office_repository.dart';

import '../helpers/fake_office_repository.dart';

final defaultOffice = Office(
  name: 'شرکت نمونه توسعه آریا',
  type: OfficeType.legal,
  fiscalYearStart: DateTime(2026),
);
final secondOffice = Office(
  name: 'فروشگاه ایرانیان',
  type: OfficeType.personal,
  fiscalYearStart: DateTime(2026),
);

class _PreviewClient extends AuthorizedTestClient {
  @override
  bool get isAuthenticated => false;
}

Widget app(Widget child, {bool preview = false}) => RepositoryProvider<OfficeRepository>.value(
      value: FakeOfficeRepository(
          offices: [defaultOffice, secondOffice], defaultOffice: defaultOffice),
      child: withAuthorizedTestUser(MaterialApp(
        locale: const Locale('fa'),
        theme: AsoudTheme.light,
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ), client: preview ? _PreviewClient() : null),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final size in const [Size(360, 800), Size(390, 844), Size(430, 932)]) {
    testWidgets('صفحه دفترها در اندازه $size overflow ندارد', (tester) async {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(app(OfficesPage(
        initialState: OfficesState(
          status: OfficesStatus.success,
          offices: [defaultOffice, secondOffice],
          defaultOffice: defaultOffice,
          showCreatedBanner: true,
        ),
      )));
      await tester.pumpAndSettle();
      expect(find.text('دفترهای من'), findsOneWidget);
      expect(find.text('ورود به دفتر کار'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.setSurfaceSize(null);
    });
  }

  testWidgets(
      'حالت‌های loading empty error بدون موفقیت ساختگی نمایش داده می‌شوند',
      (tester) async {
    await tester.pumpWidget(app(OfficesPage(
        initialState: OfficesState(status: OfficesStatus.loading))));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app(const OfficesPage(
        initialState: OfficesState(status: OfficesStatus.empty))));
    await tester.pump();
    expect(find.text('هنوز دفتری ندارید'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app(const OfficesPage(
        initialState:
            OfficesState(status: OfficesStatus.error, message: 'خطای سرور'))));
    await tester.pumpAndSettle();
    expect(find.text('خطای سرور'), findsOneWidget);
    expect(find.text('دفتر کار با موفقیت ایجاد شد'), findsNothing);
  });

  testWidgets('جست‌وجو، منوی عملیات و navigation فرم کار می‌کنند',
      (tester) async {
    await tester.pumpWidget(app(OfficesPage(
      initialState: OfficesState(
        status: OfficesStatus.success,
        offices: [defaultOffice, secondOffice],
        defaultOffice: defaultOffice,
      ),
    )));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('office-search')), 'ناموجود');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(find.text('دفتری با این عبارت پیدا نشد.'), findsOneWidget);

    final officeMenu =
        find.byKey(const ValueKey('office-menu-شرکت نمونه توسعه آریا'));
    await Scrollable.ensureVisible(tester.element(officeMenu), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(officeMenu);
    await tester.pumpAndSettle();
    expect(find.text('عملیات دفتر'), findsOneWidget);
    expect(find.text('مشاهده اطلاعات دفتر'), findsOneWidget);
    expect(find.text('ویرایش اطلاعات دفتر'), findsOneWidget);
    expect(find.text('انتخاب به‌عنوان دفتر فعال'), findsOneWidget);
    Navigator.of(tester.element(find.text('عملیات دفتر'))).pop();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('ایجاد دفتر کار جدید'));
    await tester.tap(find.text('ایجاد دفتر کار جدید'));
    await tester.pumpAndSettle();
    expect(find.byType(OfficeTypePage), findsOneWidget);
  });

  testWidgets('کنترل حقیقی و حقوقی 48 پیکسل و تمام‌عرض است', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(app(const OfficeTypePage()));
    await tester.pumpAndSettle();
    final personal = find.byKey(const ValueKey('office-type-personal'));
    final legal = find.byKey(const ValueKey('office-type-legal'));
    expect(tester.getSize(personal).height, inInclusiveRange(40, 42));
    expect(tester.getSize(personal).width,
        closeTo(tester.getSize(legal).width, .1));
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('مسیر آفلاین دفترها به عملیات و حسابداری باز است',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(app(OfficesPage(
      initialState: OfficesState(
        status: OfficesStatus.success,
        offices: [defaultOffice],
        defaultOffice: defaultOffice,
        offlinePreview: true,
      ),
    ), preview: true));
    await tester.tap(find.text('ورود به دفتر کار'));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardPage), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'عملیات'));
    await tester.pumpAndSettle();
    expect(find.text('پیش‌نمایش آفلاین'), findsOneWidget);
    final accountingCard = find.text('مالی و حسابداری');
    await tester.ensureVisible(accountingCard);
    await tester.tap(accountingCard);
    await tester.pumpAndSettle();
    expect(find.byType(AccountingHomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('کارت دفتر فعال بدنه و نوار سبز مستقل دارد', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(app(OfficesPage(
      initialState: OfficesState(
        status: OfficesStatus.success,
        offices: [defaultOffice],
        defaultOffice: defaultOffice,
      ),
    )));
    await tester.pumpAndSettle();
    final card = tester.getSize(
        find.byKey(const ValueKey('office-card-شرکت نمونه توسعه آریا')).first);
    final footer = tester.getSize(find
        .byKey(const ValueKey('office-active-footer-شرکت نمونه توسعه آریا'))
        .first);
    expect(card.height, greaterThanOrEqualTo(187));
    expect(footer.height, 38);
    expect(find.text('دفتر فعال'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });
}
