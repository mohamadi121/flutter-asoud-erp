import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/hr/data/hr_contracts_repository.dart';
import 'package:asoud_erp/features/hr/data/hr_contract_template_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_contract_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

void main() {
  test('contract preparation is a read and must never enter the mutation queue', () {
    expect(FrappeClient.isReadOnlyMethod('asoud_erp.api.v1.employment_contracts.prepare_contract'), isTrue);
    expect(FrappeClient.isReadOnlyMethod('asoud_erp.api.v1.employment_contracts.save_contract_draft'), isFalse);
  });
  const prefix = 'asoud_erp.api.v1.employment_contracts.';
  late _Client client;
  late ServerHrContractsRepository repository;
  setUp(() {
    client = _Client();
    repository = ServerHrContractsRepository(client);
  });
  // Separate fixtures match the return dictionaries of list_contracts/get_contract.
  const listRow = {
    'name': 'CNT-1405-00001', 'contract_id': 'CONT-00001',
    'employee': 'HR-EMP-00001', 'employee_name': 'محمد رضایی',
    'department': 'امور اداری', 'job_title': 'کارشناس اداری',
    'contract_type': 'مدت‌معین', 'start_date': '2026-10-23', 'end_date': '',
    'jalali_start_date': '۱۴۰۵/۰۸/۰۱', 'jalali_end_date': '',
    'status': 'نهایی', 'status_code': 'final', 'docstatus': 1,
    'is_signed': 1, 'template_version': 2,
  };
  const detail = {
    'contract_id': 'CONT-00001', 'contract_number': 'CNT-1405-00001',
    'employee': 'HR-EMP-00001', 'employee_name': 'محمد رضایی',
    'company': 'شرکت', 'start_date': '2026-10-23', 'end_date': '',
    'jalali_start_date': '۱۴۰۵/۰۸/۰۱', 'jalali_end_date': '', 'status': 'نهایی',
    'docstatus': 1, 'is_signed': 1, 'total_monthly': 200000000,
    'formatted_total_monthly': '۲۰۰٬۰۰۰٬۰۰۰ ریال', 'print_payload': {},
    'template_version': 2,
    'rendered_clauses': [{'id': 'clause_parties', 'title': 'طرفین', 'body': 'متن مصوب', 'order': 1}],
    'salary_table': [{'id': 'row_base', 'name': 'حقوق پایه', 'period': 'ماهانه', 'period_raw': 'monthly', 'fieldRef': 'payroll.base_salary', 'amount': 200000000.0, 'has_value': true}],
  };
  test('reads backend list and detail keys without losing snapshot', () async {
    when(() => client.callAsoudMethod('${prefix}list_contracts', data: any(named: 'data'))).thenAnswer((_) async => [listRow]);
    when(() => client.callAsoudMethod('${prefix}get_contract', data: any(named: 'data'))).thenAnswer((_) async => detail);
    final rows = await repository.listContracts(company: 'شرکت', query: 'محمد', statusFilter: 'نهایی', page: 2);
    expect(rows.single.id, 'CONT-00001');
    expect(rows.single.displayNumber, 'CNT-1405-00001');
    expect(rows.single.staffId, 'HR-EMP-00001');
    expect(rows.single.unit, 'امور اداری');
    expect(rows.single.templateVersion, 2);
    final record = await repository.getContract(company: 'شرکت', id: rows.single.id);
    expect(record.snapshotClauses.single.id, 'clause_parties');
    expect(record.salaries['payroll.base_salary'], 200000000);
    verify(() => client.callAsoudMethod('${prefix}list_contracts', data: {'company': 'شرکت', 'search': 'محمد', 'status': 'final', 'start': 20, 'page_length': 20})).called(1);
  });
  test('template keeps stable backend ids and salary rows', () async {
    when(() => client.callAsoudMethod('${prefix}get_contract_template', data: any(named: 'data'))).thenAnswer((_) async => {
      'template_id': 'template-1', 'version': 2, 'draft_version': 3, 'has_draft': true,
      'clauses': detail['rendered_clauses'],
      'salary_rows': [{'id': 'row_base', 'name': 'حقوق پایه', 'period': 'monthly', 'fieldRef': 'payroll.base_salary'}],
    });
    final template = await ServerHrContractTemplateRepository(client).getTemplate(company: 'شرکت');
    expect(template.id, 'template-1');
    expect(template.clauses.single.toJson()['id'], 'clause_parties');
    expect(template.payrollRows.single.toJson()['id'], 'row_base');
    expect(template.isPublished, false);
  });
  test('issuance only accepts a confirmed published revision', () async {
    final templateApi = ServerHrContractTemplateRepository(client);
    Future<dynamic> getPublished() => client.callAsoudMethod('${prefix}get_contract_template',
      data: {'company': 'شرکت', 'published_only': 1});
    when(getPublished).thenAnswer((_) async => {
      'template_id': 'template-1', 'version': 2, 'has_draft': true,
      'clauses': detail['rendered_clauses'], 'can_edit_template': true,
    });
    final draft = await templateApi.getPublishedTemplate(company: 'شرکت');
    expect(draft.isPublished, isFalse);
    expect(draft.canEditTemplate, isTrue);
    when(getPublished).thenAnswer((_) async => {
      'template_id': 'template-1', 'version': 2, 'published_revision': 'rev-2',
      'is_published': true, 'clauses': detail['rendered_clauses'],
    });
    final published = await templateApi.getPublishedTemplate(company: 'شرکت');
    expect(published.isPublished, isTrue);
    expect(published.clauses.single.body, 'متن مصوب');
  });
  test('a server overlap warning never finalizes before explicit confirmation', () async {
    final record = HrContractRecord.fromJson(detail).copyWith(id: '', status: 'پیش‌نویس');
    when(() => client.callAsoudMethod('${prefix}save_contract_draft', data: any(named: 'data')))
        .thenAnswer((_) async => {
              'requires_overlap_confirmation': true,
              'overlap_token': 'ack',
              'overlapping_contracts': [{'name': 'CONT-OLD', 'start_date': '2026-10-23', 'end_date': ''}],
            });
    await expectLater(repository.submitContract(company: 'شرکت', draft: record),
      throwsA(isA<ContractOverlapWarning>().having((e) => e.token, 'token', 'ack')));
    verifyNever(() => client.callAsoudMethod('${prefix}finalize_contract', data: any(named: 'data')));
  });
  test('catalog binding uses server field ids and payroll null stays missing', () async {
    when(() => client.callAsoudMethod('${prefix}get_contract_field_catalog', data: any(named: 'data'))).thenAnswer((_) async => {
      'categories': [{'key': 'personnel', 'authorized': true, 'fields': [{'id': 'personnel.employee_name', 'label': 'نام', 'type': 'Data'}]}],
    });
    final templates = ServerHrContractTemplateRepository(client);
    expect(await templates.getAvailableCatalogFields(company: 'شرکت'), {'personnel': ['نام']});
    expect(templates.fieldTag('personnel', 'نام'), '{{personnel.employee_name}}');
    when(() => client.callAsoudMethod('${prefix}prepare_contract', data: any(named: 'data'))).thenAnswer((_) async => {
      'employee_info': {'employee_name': 'محمد رضایی'},
      'company_info': {}, 'template_version': 1, 'rendered_clauses': [],
      'salary_table': [
        {'fieldRef': 'payroll.base_salary', 'amount': 200000000.0, 'has_value': true},
        {'fieldRef': 'payroll.housing', 'amount': null, 'has_value': false, 'formatted_amount': 'اطلاعات موجود نیست'},
      ],
    });
    expect(await repository.getStaffSalaries(company: 'شرکت', staffId: 'HR-EMP-00001', startDate: '2026-10-23'),
        {'payroll.base_salary': 200000000, 'payroll.housing': null});
    verify(() => client.callAsoudMethod('${prefix}prepare_contract', data: {
      'company': 'شرکت', 'employee': 'HR-EMP-00001', 'start_date': '2026-10-23',
    })).called(1);
  });
  test('contract staff keeps the technical link separate from the shared code', () {
    final employee = {'employee_code': 'HR-EMP-00001', 'display_name': 'پرسنل آزمایشی'};
    expect(EmployeeOption.fromJson(employee).id, 'HR-EMP-00001');
    expect(EmployeeOption.fromJson(employee).code, 'ثبت نشده');
    expect(EmployeeOption.fromJson({...employee, 'shared_person_code': '000128'}).code, '000128');
  });
  test('draft dates are ISO and finalization saves before using returned id', () async {
    final draft = HrContractRecord.fromJson(detail).copyWith(id: '', status: 'پیش‌نویس', startDate: '۱۴۰۵/۰۸/۰۱');
    when(() => client.callAsoudMethod('${prefix}save_contract_draft', data: any(named: 'data'))).thenAnswer((_) async => {
      'contract_id': 'CONT-00001', 'contract_number': 'پیش‌نویس', 'employee': 'HR-EMP-00001',
      'employee_name': 'محمد رضایی', 'start_date': '2026-10-23', 'end_date': '', 'status': 'پیش‌نویس', 'is_draft': true,
    });
    when(() => client.callAsoudMethod('${prefix}finalize_contract', data: any(named: 'data'))).thenAnswer((_) async => {
      'contract_id': 'CONT-00001', 'contract_number': 'CNT-1405-00001', 'status': 'نهایی', 'docstatus': 1, 'is_draft': false,
    });
    when(() => client.callAsoudMethod('${prefix}get_contract', data: any(named: 'data'))).thenAnswer((_) async => detail);
    final result = await repository.submitContract(company: 'شرکت', draft: draft);
    expect(result.id, 'CONT-00001');
    expect(result.employeeName, 'محمد رضایی');
    final saved = verify(() => client.callAsoudMethod('${prefix}save_contract_draft', data: captureAny(named: 'data'))).captured.single as Map;
    expect(saved['start_date'], '2026-10-23');
    expect(saved.containsKey('contract_id'), false);
    verify(() => client.callAsoudMethod('${prefix}finalize_contract', data: {'contract_id': 'CONT-00001'})).called(1);
  });
}
