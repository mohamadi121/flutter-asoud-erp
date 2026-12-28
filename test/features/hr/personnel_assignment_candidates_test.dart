import '../../helpers/authorized_test_client.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/utils/failure_message.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/features/hr/data/organization_repository.dart';
import 'package:asoud_erp/features/hr/domain/organization_chart.dart';
import 'package:asoud_erp/features/hr/presentation/pages/organization_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository extends Fake implements OrganizationRepository {
  Object? failure;
  List<OrgPosition>? saved;
  @override
  Stream<bool> get authenticationChanges => const Stream.empty();
  @override
  Future<void> dispose() async {}
  @override
  Future<List<OrganizationEmployee>> employees(String company) async => const [
    OrganizationEmployee('employee:E', 'پرسنل آزمایشی'),
  ];
  @override
  Future<OrganizationSnapshot> save(String company, List<OrgPosition> rows, int revision) async {
    saved = rows;
    return OrganizationSnapshot(rows, revision + 1, false);
  }
  @override
  Future<OrganizationSnapshot> load(String company) async => const OrganizationSnapshot([
    OrgPosition(code: 'CURRENT', title: 'جایگاه فعلی', departmentId: 'ACTIVE',
        department: 'واحد فعال', capacity: 1, occupants: ['employee:E'],
        history: [{'employee': 'employee:E', 'started_at': null}]),
    OrgPosition(code: 'FREE', title: 'جایگاه آزاد', departmentId: 'ACTIVE',
        department: 'واحد فعال', capacity: 1),
    OrgPosition(code: 'DISABLED', title: 'جایگاه غیرفعال', departmentId: 'DISABLED',
        department: 'واحد غیرفعال', capacity: 1),
    OrgPosition(code: 'FULL', title: 'جایگاه تکمیل', departmentId: 'ACTIVE',
        department: 'واحد فعال', capacity: 1, occupants: ['employee:OTHER']),
  ], 1, false);
  @override
  Future<Map<String, dynamic>> units(String company) async {
    if (failure != null) throw failure!;
    return {'can_manage': true, 'units': [
      {'name': 'ACTIVE', 'department_name': 'واحد فعال', 'disabled': 0},
      {'name': 'DISABLED', 'department_name': 'واحد غیرفعال', 'disabled': 1},
    ]};
  }
}

Future<void> _open(WidgetTester tester, _Repository repository, double width) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(withAuthorizedTestUser(MaterialApp(home: PersonnelOrganizationAssignmentPage(
    company: 'شرکت', employeeId: 'E', repository: repository,
  ))));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('assignment candidates keep current full position and exclude disabled units at $width', (tester) async {
      await _open(tester, _Repository(), width);
      expect(find.text('جایگاه فعلی'), findsOneWidget);
      expect(find.text('جایگاه آزاد'), findsOneWidget);
      expect(find.text('جایگاه غیرفعال'), findsNothing);
      expect(find.text('جایگاه تکمیل'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('unit permission failure has retry and keeps current position', (tester) async {
    final repository = _Repository()..failure = const ApiException(
      kind: ApiFailureKind.forbidden, message: 'forbidden');
    await _open(tester, repository, 390);
    expect(find.text(forbiddenFailureMessage), findsOneWidget);
    expect(find.text('جایگاه فعلی'), findsOneWidget);
    expect(find.text('جایگاه آزاد'), findsNothing);
    repository.failure = null;
    await tester.tap(find.text('دریافت دوباره واحدها'));
    await tester.pumpAndSettle();
    expect(find.text('جایگاه آزاد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('dossier movement preserves reason and uses one effective date for reporting', (tester) async {
    final repository = _Repository();
    await _open(tester, repository, 390);
    await tester.tap(find.text('جایگاه آزاد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('انتقال یا ارتقای پرسنل'), findsOneWidget);
    final reason = find.descendant(of: find.byWidgetPredicate(
        (widget) => widget is AppTextField && widget.label == 'دلیل تغییر'),
        matching: find.byType(TextFormField));
    await tester.enterText(reason, 'انتقال مصوب');
    await tester.tap(find.text('ثبت تغییر انتساب'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('مدیر مستقیم'), findsOneWidget);
    expect(find.textContaining('تاریخ مؤثر تغییر:'), findsOneWidget);
    await tester.tap(find.text('ثبت انتساب'));
    await tester.pumpAndSettle();
    final destination = repository.saved!.singleWhere((row) => row.code == 'FREE');
    expect(destination.activeEmployees, ['employee:E']);
    expect(repository.saved!.singleWhere((row) => row.code == 'CURRENT').activeEmployees, isEmpty);
    expect(repository.saved!.singleWhere((row) => row.code == 'CURRENT').history,
        [{'employee': 'employee:E', 'started_at': null}]);
    final json = destination.toJson();
    final movement = (json['assignment_changes'] as List).single as Map;
    final reporting = (json['reporting_changes'] as List).single as Map;
    expect(movement['kind'], 'transfer');
    expect(movement['reason'], 'انتقال مصوب');
    expect(reporting['effective_date'], movement['effective_date']);
    expect(tester.takeException(), isNull);
  });
}
