import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/hr/data/personnel_compensation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

const _module = 'asoud_erp.api.v1.payroll';

void main() {
  test('loads native assignment for the selected effective date', () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    final repository = PersonnelCompensationRepository(client);
    Future<Map<String, dynamic>> call() => client.callMethod(
      '$_module.get_employee_compensation_records',
      data: {'company': 'Office', 'employee': 'EMP-01', 'limit_start': 0, 'search': '', 'effective_date': '2026-12-28'},
    );
    when(call).thenAnswer((_) async => {'message': {'ok': true, 'data': {
      'company_id': 'Office', 'employee_id': 'EMP-01',
      'assignment': {'base': '0', 'variable': '12'}, 'fixed_source_revision': 'source-token',
    }}});
    final data = await repository.list('Office', 'EMP-01', effectiveDate: '2026-12-28');
    expect((data['assignment'] as Map)['base'], '0');
    expect(data['fixed_source_revision'], 'source-token');
    verify(call).called(1);
  });

  test('saves a revisioned draft through the online-only API', () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    final repository = PersonnelCompensationRepository(client);
    const values = {'salary_component': 'Benefit', 'amount': '10.05'};
    Future<Map<String, dynamic>> call() => client.callMethod(
          '$_module.save_employee_compensation_record',
          data: {
            'company': 'Office',
            'employee': 'EMP-01',
            'values': values,
            'request_id': 'draft-request',
            'name': 'SAL-01',
            'revision': 'opaque-token',
            'reason': 'اصلاح مبلغ',
          },
        );
    when(call).thenAnswer((_) async => {
          'message': {
            'ok': true,
            'data': {'company_id': 'Office', 'employee_id': 'EMP-01', 'docstatus': 0},
          },
        });
    final result = await repository.save(
      company: 'Office', employee: 'EMP-01', values: values,
      requestId: 'draft-request', name: 'SAL-01', revision: 'opaque-token', reason: 'اصلاح مبلغ',
    );
    expect(result['docstatus'], 0);
    verify(call).called(1);
    verify(() => client.isAuthenticated).called(1);
    verifyNoMoreInteractions(client);
  });

  test('rejects a response for another employment', () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    final repository = PersonnelCompensationRepository(client);
    when(() => client.callMethod(
          '$_module.get_employee_compensation_records',
          data: {'company': 'Office', 'employee': 'EMP-01', 'limit_start': 20, 'search': ''},
        )).thenAnswer((_) async => {
          'message': {
            'ok': true,
            'data': {'company_id': 'Office', 'employee_id': 'EMP-02'},
          },
        });
    await expectLater(repository.list('Office', 'EMP-01', start: 20),
        throwsA(isA<ApiException>()));
  });
}
