import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/hr/data/personnel_insurance_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client extends Fake implements FrappeApiClient {
  String state = 'ok';
  bool restricted = false;
  final updates = <Map<String, dynamic>>[];

  @override
  bool get isAuthenticated => true;

  @override
  Future<Map<String, dynamic>> callMethod(String method,
      {Map<String, dynamic>? data}) async {
    final Map<String, dynamic> result;
    switch (method.split('.').last) {
      case 'get_insurance':
        result = {
          'employee_id': 'EMP-TEST',
          'company_id': 'OFFICE',
          'revision': 'REVISION',
          'provider_id': 'ARCHIVE',
          'provider_label': 'بیمه سابق',
          'provider_active': false,
          'provider_assignable': false,
          'insurance_number': '0042',
          'can_edit': true,
          'provider_access': 'empty',
          'providers': [],
        };
      case 'get_personnel_catalog':
        if (state == 'offline') {
          throw const ApiException(
              kind: ApiFailureKind.network,
              message: 'ارتباط با سرور برقرار نشد.');
        }
        result = {
          'state': state,
          'scope_restricted': restricted,
          'can_manage_scope': state == 'ok',
          'rows': state != 'ok'
              ? []
              : [
                  if (data?['manage'] == true)
                    {
                      'id': 'ARCHIVE',
                      'label': 'بیمه سابق',
                      'active': false,
                      'allowed': false,
                      'can_edit': true,
                    },
                ],
        };
      case 'save_personnel_catalog':
        updates.add(data!);
        restricted = data['restricted'] == true;
        result = {'scope_restricted': restricted};
      default:
        throw const ApiException.protocol();
    }
    return {
      'message': {
        'ok': true,
        'data': result,
        'meta': {'api_version': 'v1'}
      }
    };
  }
}

Future<void> _open(WidgetTester tester, Widget page, double width) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    builder: (_, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: page,
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('inactive insurer stays visible in the dossier at $width',
        (tester) async {
      await _open(
          tester,
          PersonnelInsurancePage(
            personnelId: 'EMP-TEST',
            repository: PersonnelInsuranceRepository(_Client()),
            canEdit: true,
          ),
          width);
      expect(find.text('بیمه سابق'), findsOneWidget);
      expect(find.text('غیرفعال؛ در سابقه حفظ شده است'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('office manager can activate explicitly restricted insurer scope',
      (tester) async {
    final client = _Client();
    await _open(tester,
        PersonnelReferenceSettingsPage(company: 'OFFICE', client: client), 390);
    await tester.tap(find.text('بیمه‌گر'));
    await tester.pumpAndSettle();
    expect(find.text('بیمه سابق'), findsOneWidget);
    expect(find.text('غیرفعال'), findsOneWidget);
    await tester.tap(find.text('فعال‌سازی محدودهٔ دفتر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فعال‌سازی'));
    await tester.pumpAndSettle();
    expect(client.updates.single, containsPair('restricted', true));
    expect(client.updates.single, containsPair('company', 'OFFICE'));
    expect(find.text('فقط بیمه‌گران تأییدشدهٔ دفتر قابل تخصیص‌اند.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'insurer permissions and an empty catalog have distinct explanations',
      (tester) async {
    final client = _Client()..state = 'forbidden';
    await _open(tester,
        PersonnelReferenceSettingsPage(company: 'OFFICE', client: client), 390);
    await tester.tap(find.text('بیمه‌گر'));
    await tester.pumpAndSettle();
    expect(find.text('مجوز مشاهدهٔ این مرجع وجود ندارد.'), findsOneWidget);
    client.state = 'empty';
    await tester.tap(find.byTooltip('جست‌وجو'));
    await tester.pumpAndSettle();
    expect(find.text('بیمه‌گر قابل انتخابی یافت نشد.'), findsOneWidget);
    client.state = 'offline';
    await tester.tap(find.byTooltip('جست‌وجو'));
    await tester.pumpAndSettle();
    expect(find.text('ارتباط با سرور برقرار نشد. اتصال اینترنت را بررسی کنید.'),
        findsOneWidget);
    expect(find.text('بیمه‌گر قابل انتخابی یافت نشد.'), findsNothing);
  });
}
