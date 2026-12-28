import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';
import '../domain/hr_models.dart';
import '../domain/hr_repository.dart';

class FrappeHrRepository implements ScopedWorkReportRepository {
  const FrappeHrRepository(this.client);
  final FrappeApiClient client;
  Future<dynamic> _call(String method, [Map<String, dynamic>? data]) =>
      client.callAsoudMethod('asoud_erp.api.v1.hr.$method', data: data);

  Map<String, dynamic> _object(Object? value) {
    if (value is! Map) throw const ApiException.protocol();
    return Map<String, dynamic>.from(value);
  }

  List<Map<String, dynamic>> _rows(Object? value) {
    if (value is! List) throw const ApiException.protocol();
    return value.map(_object).toList(growable: false);
  }
  @override
  Future<HrDashboard> dashboard(String company) async {
    return HrDashboard.fromJson(
      _object(await _call('get_dashboard', {'company': company})),
    );
  }

  @override
  Future<HrEmployee> myProfile() async {
    final employee = HrEmployee.fromJson(_object(await _call('get_my_profile')));
    final current = client;
    if (current is FrappeClient && current.queueOffice != null &&
        employee.companyId != current.queueOffice) {
      throw const ApiException(
        kind: ApiFailureKind.forbidden,
        message: 'پروندهٔ پرسنلی در دفتر انتخاب‌شده در دسترس نیست.',
      );
    }
    return employee;
  }
  @override
  Future<List<HrEmployee>> team({String query = ''}) async =>
      _rows(await _call('list_team', {'query': query}))
          .map(HrEmployee.fromJson)
          .toList();
  @override
  Future<List<Map<String, dynamic>>> organization(String company) async =>
      _rows(await _call('organization_tree', {'company': company}));
  String? get _activeCompany {
    final current = client;
    return current is FrappeClient ? current.queueOffice : null;
  }

  @override
  Future<List<WorkReport>> reports() async =>
      _rows(await _call('list_reports',
        _activeCompany == null ? null : {'company': _activeCompany}))
          .map(WorkReport.fromJson)
          .toList();

  @override
  Future<WorkReportBatch> reportsForOffice(String company,
      {required int start, required int length}) async {
    _checkReportOffice(company);
    final size = length.clamp(1, 99).toInt();
    final rows = _rows(await _call('list_reports', {
      'company': company, 'limit_start': start, 'limit_page_length': size + 1,
    }));
    return WorkReportBatch(rows.take(size).map(WorkReport.fromJson).toList(),
      hasMore: rows.length > size);
  }

  @override
  Future<WorkReport> saveReport(WorkReport report) async =>
      _save(report, _activeCompany);

  @override
  Future<WorkReport> saveReportForOffice(String company, WorkReport report) =>
      _save(report, company);

  void _checkReportOffice(String? company) {
    final active = _activeCompany;
    if (company != null && active != null && company != active) {
      throw FrappeClient.queueContextChanged;
    }
  }

  Future<WorkReport> _save(WorkReport report, String? company) async {
    _checkReportOffice(company);
    final result = _object(await _call('save_report', {'payload': {
      ...report.toJson(), if (company != null) 'company': company,
    }}));
    return WorkReport.fromJson({...report.toJson(), ...result});
  }
  @override
  Future<List<HrCommunication>> communications({String box = 'inbox'}) async =>
      (await _call('list_communications', {'box': box}) as List)
          .whereType<Map>()
          .map((e) => HrCommunication.fromJson(Map<String, dynamic>.from(e)))
          .toList();
  @override
  Future<HrCommunication> sendCommunication(HrCommunication value) async {
    final result = Map<String, dynamic>.from(
        await _call('create_communication', {'payload': value.toJson()})
            as Map);
    return HrCommunication(
        id: result['name']?.toString() ?? '',
        subject: value.subject,
        content: value.content,
        recipients: value.recipients,
        status: result['status']?.toString() ?? 'Sent');
  }

  @override
  Future<List<Map<String, dynamic>>> notifications() async =>
      (await _call('list_notifications') as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
}
