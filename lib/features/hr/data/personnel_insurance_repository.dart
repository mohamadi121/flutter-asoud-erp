import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';

/// A separate, online response. Insurance numbers never enter personnel cache.
class PersonnelInsurance {
  PersonnelInsurance.fromJson(Map<String, dynamic> json)
      : employeeId = _required(json['employee_id']),
        companyId = _required(json['company_id']),
        providerId = _optional(json['provider_id']),
        providerLabel = _optional(json['provider_label']),
        number = _optional(json['insurance_number']),
        revision = _required(json['revision']),
        canEdit = json['can_edit'] == true,
        providers = Map.unmodifiable({
          if (json['providers'] case final List rows)
            for (final row in rows.whereType<Map>())
              _required(row['id']): _required(row['label']),
        });

  static String? _optional(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  static String _required(Object? value) =>
      _optional(value) ?? (throw const ApiException.protocol());

  final String employeeId, companyId, revision;
  final String? providerId, providerLabel, number;
  final bool canEdit;
  final Map<String, String> providers;
}

class PersonnelInsuranceRepository {
  const PersonnelInsuranceRepository(this.client);
  final FrappeApiClient client;

  ({int session, int office})? get sessionScope {
    final current = client;
    return current is FrappeClient ? current.queueContext : null;
  }

  Future<PersonnelInsurance> _call(
      String endpoint, Map<String, dynamic> data) async {
    final current = client;
    final scope = sessionScope;
    if (!current.isAuthenticated) {
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated,
          message: 'برای دسترسی به اطلاعات بیمه وارد حساب سازمانی شوید.');
    }
    final body = await current
        .callMethod('asoud_erp.api.v1.personnel_file.$endpoint', data: data);
    if (current is FrappeClient && current.queueContext != scope) {
      throw FrappeClient.queueContextChanged;
    }
    return AsoudApiResponse<PersonnelInsurance>.fromFrappe(body, (value) {
      if (value is! Map) throw const ApiException.protocol();
      return PersonnelInsurance.fromJson(Map<String, dynamic>.from(value));
    }).data;
  }

  Future<PersonnelInsurance> read(String personnelId) =>
      _call('get_insurance', {'name': personnelId});

  Future<PersonnelInsurance> save(
    String personnelId, {
    required Map<String, String?> values,
    required String revision,
    required String requestId,
  }) =>
      _call('save_insurance', {
        'name': personnelId,
        'values': values,
        'revision': revision,
        'request_id': requestId,
      });
}
