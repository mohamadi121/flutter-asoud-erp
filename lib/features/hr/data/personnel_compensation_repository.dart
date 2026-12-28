import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';

class PersonnelCompensationRepository {
  const PersonnelCompensationRepository(this.client);
  final FrappeApiClient client;
  static const _api = 'asoud_erp.api.v1.payroll';

  Future<Map<String, dynamic>> list(String company, String employee, {int start = 0, String? effectiveDate, String search = '', int? historyStart}) =>
      _online('get_employee_compensation_records', {
        'company': company, 'employee': employee, 'limit_start': start, 'search': search,
        if (effectiveDate != null) 'effective_date': effectiveDate,
        if (historyStart != null) 'history_start': historyStart,
      });

  Future<Map<String, dynamic>> save({
    required String company,
    required String employee,
    required Map<String, dynamic> values,
    required String requestId,
    String? name,
    String? revision,
    String? reason,
  }) => _online('save_employee_compensation_record', {
        'company': company, 'employee': employee, 'values': values,
        'request_id': requestId,
        if (name != null) 'name': name,
        if (revision != null) 'revision': revision,
        if (reason != null) 'reason': reason,
      });

  Future<Map<String, dynamic>> settings(String company, {String kind = 'structure',
    String? name, String search = '', String state = '', int start = 0}) => _online('get_salary_setup', {
      'company': company, 'kind': kind, 'search': search, 'state': state, 'start': start,
      if (name != null) 'name': name,
    });

  Future<Map<String, dynamic>> saveSettings(String company, String kind, Map<String, dynamic> values,
    {String? name, String? revision}) => _online('save_salary_setup', {
      'company': company, 'kind': kind, 'values': values,
      if (name != null) 'name': name, if (revision != null) 'revision': revision,
    });

  Future<Map<String, dynamic>> changeState(String company, String kind, Map row,
    String action, String reason, {String? employee}) => _online('change_salary_record_state', {
      'company': company, 'kind': kind, 'name': row['name'],
      'revision': row['state_revision'] ?? row['revision'], 'action': action, 'reason': reason,
    }, employee: employee);

  Future<Map<String, dynamic>> _online(String method, Map<String, dynamic> data, {String? employee}) async {
    final transport = client;
    final context = transport is FrappeClient ? transport.queueContext : null;
    if (!client.isAuthenticated) throw StateError('نشست کاربر در دسترس نیست.');
    if (transport is FrappeClient && transport.queueOffice != data['company']) {
      throw FrappeClient.queueContextChanged;
    }
    final body = await client.callMethod('$_api.$method', data: data);
    if (transport is FrappeClient && transport.queueContext != context) {
      throw FrappeClient.queueContextChanged;
    }
    final result = AsoudApiResponse<Map<String, dynamic>>.fromFrappe(body, (value) {
      if (value is! Map) throw const ApiException.protocol();
      return Map<String, dynamic>.from(value);
    }).data;
    if (result['company_id'] != data['company'] || ((data['employee'] ?? employee) != null && result['employee_id'] != (data['employee'] ?? employee))) {
      throw const ApiException.protocol();
    }
    return result;
  }
}
