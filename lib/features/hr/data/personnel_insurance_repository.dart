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
        providerActive = json['provider_active'] as bool?,
        providerAssignable = json['provider_assignable'] as bool?,
        number = _optional(json['insurance_number']),
        revision = _required(json['revision']),
        canEdit = json['can_edit'] == true,
        supplementaryAvailable = json['supplementary_available'] == true,
        providerAccess = _optional(json['provider_access']),
        coverage = json['coverage'] is Map
            ? Map<String, dynamic>.unmodifiable(json['coverage'] as Map)
            : null,
        coverageHistory = _maps(json['coverage_history']),
        workplace = _workplace(json['workplace']),
        workplaceSettings = json['workplace'] is Map
            ? _maps((json['workplace'] as Map)['settings']).map(InsuranceWorkplace.fromJson).toList(growable: false)
            : const [],
        providers = Map.unmodifiable({
          if (json['providers'] case final List rows)
            for (final row in rows.whereType<Map>())
              _required(row['id']): _required(row['label']),
        });

  static String? _optional(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  static String _required(Object? value) =>
      _optional(value) ?? (throw const ApiException.protocol());

  static List<Map<String, dynamic>> _maps(Object? value) => value is List
      ? List.unmodifiable(value.whereType<Map>().map(Map<String, dynamic>.unmodifiable)) : const [];

  static InsuranceWorkplace? _workplace(Object? value) => value is Map && value['effective'] is Map
      ? InsuranceWorkplace.fromJson(Map<String, dynamic>.from(value['effective'] as Map)) : null;

  final String employeeId, companyId, revision;
  final String? providerId, providerLabel, number;
  final bool canEdit, supplementaryAvailable;
  final String? providerAccess;
  final bool? providerActive, providerAssignable;
  final Map<String, String> providers;
  final Map<String, dynamic>? coverage;
  final List<Map<String, dynamic>> coverageHistory;
  final InsuranceWorkplace? workplace;
  final List<InsuranceWorkplace> workplaceSettings;
  String? coverageText(String field) => _optional(coverage?[field]);
}

class InsuranceWorkplace {
  InsuranceWorkplace.fromJson(Map<String, dynamic> json)
      : scope = PersonnelInsurance._required(json['scope']),
        label = PersonnelInsurance._required(json['label']),
        workshopCode = PersonnelInsurance._optional(json['workshop_code']),
        branchCode = PersonnelInsurance._optional(json['insurance_branch_code']),
        targetId = PersonnelInsurance._optional(json['target_id']),
        revision = PersonnelInsurance._optional(json['revision']);

  final String scope, label;
  final String? workshopCode, branchCode, revision, targetId;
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

  Future<PersonnelInsurance> saveWorkplace(String personnelId, String scope, {
    required Map<String, String?> values, required String revision, required String requestId,
  }) => _call('save_insurance_workplace', {
    'name': personnelId, 'scope': scope, 'values': values, 'revision': revision, 'request_id': requestId,
  });
}
