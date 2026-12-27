import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';

class PersonnelCompensationRepository {
  const PersonnelCompensationRepository(this.client);
  final FrappeApiClient client;
  static const _api = 'asoud_erp.api.v1.payroll';

  Future<Map<String, dynamic>> list(String company, String employee, {int start = 0, String? effectiveDate}) =>
      _online('get_employee_compensation_records', {
        'company': company, 'employee': employee, 'limit_start': start,
        if (effectiveDate != null) 'effective_date': effectiveDate,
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

  Future<Map<String, dynamic>> _online(String method, Map<String, dynamic> data) async {
    final transport = client;
    final context = transport is FrappeClient ? transport.queueContext : null;
    final body = await client.callMethod('$_api.$method', data: data);
    if (transport is FrappeClient && transport.queueContext != context) {
      throw FrappeClient.queueContextChanged;
    }
    final result = AsoudApiResponse<Map<String, dynamic>>.fromFrappe(body, (value) {
      if (value is! Map) throw const ApiException.protocol();
      return Map<String, dynamic>.from(value);
    }).data;
    if (result['company_id'] != data['company'] || result['employee_id'] != data['employee']) {
      throw const ApiException.protocol();
    }
    return result;
  }
}
