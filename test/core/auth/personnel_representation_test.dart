import 'package:asoud_erp/core/auth/personnel_representation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('representation uses the Employee link within the selected company',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (value) {
      context = value;
      return const SizedBox.shrink();
    }));
    final calls = <(String, String)>[];
    final launcher = PersonnelRepresentationLauncher(
        (_, company, employee, reason) async => calls.add((company, employee)));

    await launcher.openForEmployeeRow(context, 'C-01', {
      'company_id': 'C-01',
      'employee_id': 'EMP-12',
      'name': 'رکورد قدیمی',
      'employee_number': '0012',
    }, 'بررسی پرونده');
    expect(calls, [('C-01', 'EMP-12')]);
    expect(
        () => launcher.openForEmployeeRow(context, 'C-01', {
              'company_id': 'C-02',
              'employee_id': 'EMP-12',
            }, 'بررسی پرونده'),
        throwsStateError);
    expect(
        () => launcher.openForEmployeeRow(context, 'C-01', {
              'employee_number': '0012',
            }, 'بررسی پرونده'),
        throwsStateError);
    expect(calls, hasLength(1));
  });
}
