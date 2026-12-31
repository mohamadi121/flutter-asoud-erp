import '../../../core/auth/capabilities.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';
import '../../office_setup/data/repositories/frappe_office_repository.dart';
import '../../office_setup/domain/entities/office.dart';

enum OperationsModule { hr, secretariat, finance }

class OperationsRepository {
  const OperationsRepository(this.client);

  final FrappeApiClient client;

  Future<Set<OperationsModule>> available(String company) async {
    if (!client.isAuthenticated) {
      throw const ApiException(
        kind: ApiFailureKind.unauthenticated,
        message: 'نشست کاربری فعال نیست',
      );
    }

    final transport = client;
    final scope = transport is FrappeClient ? transport.queueContext : null;
    // Unlike the session profile cache, these reads must be live. A failed
    // refresh must not retain cards from the previous office or permissions.
    final results = await Future.wait([
      FrappeOfficeRepository(client).getDefaultOffice(),
      client is FrappeClient ? (client as FrappeClient).getCurrentUser(allowOffline: false)
          : client.callAsoudMethod('asoud_erp.api.v1.auth.current_user'),
    ]);
    final office = results[0];
    if (office is! Office || office.name != company) {
      throw const ApiException(
        kind: ApiFailureKind.validation,
        message: 'دفتر جاری تغییر کرده است. دفتر را دوباره انتخاب کنید.',
      );
    }
    final rawUser = results[1];
    if (rawUser is! Map && rawUser is! FrappeUserContext) throw const ApiException.protocol();
    final FrappeUserContext user;
    try {
      user = rawUser is FrappeUserContext ? rawUser
          : FrappeUserContext.fromJson(Map<String, dynamic>.from(rawUser as Map));
    } on Object {
      throw const ApiException.protocol();
    }
    if (user.permissions.contains('business.scope_checked') &&
        user.permissionCompany != company) {
      throw const ApiException(
        kind: ApiFailureKind.validation,
        message: 'دفتر مجوزها تغییر کرده است. دوباره دفتر را انتخاب کنید.',
      );
    }
    final capabilities = Capabilities.fromRoles(
      user.roles,
      permissions: user.permissions,
    );
    // The HR dashboard owns this office-scoped policy. Do not infer access
    // from account roles or an Employee link, which may be stale or unscoped.
    final hasHr = await _hrAccess(company);
    final hasFinance = capabilities.canSeeAccounting;
    final modules = {
      if (hasHr) OperationsModule.hr,
      if (hasFinance) OperationsModule.finance,
    };
    if (capabilities.canOpenSecretariat) {
      // Check the existing endpoint and its office-scoped ACL, not merely
      // the role: a valid, empty secretariat list still permits entry.
      try {
        final data = await client.callAsoudMethod(
          'asoud_erp.api.v1.secretariats.list_secretariats',
          data: {
            'company': company,
            'status': 'active',
            'search': '',
            'start': 0
          },
        );
        if (data is! Map ||
            data['company'] != company ||
            data['items'] is! List) {
          throw const ApiException.protocol();
        }
        modules.add(OperationsModule.secretariat);
      } on ApiException catch (error) {
        if (error.kind != ApiFailureKind.forbidden) rethrow;
      }
    }
    if (!client.isAuthenticated || (transport is FrappeClient && transport.queueContext != scope)) {
      throw FrappeClient.queueContextChanged;
    }
    return modules;
  }

  Future<bool> _hrAccess(String company) async {
    try {
      final data = await client.callAsoudMethod(
        'asoud_erp.api.v1.hr.get_navigation_access',
        data: {'company': company},
      );
      if (data is! Map ||
          data['company'] != company ||
          data['allowed'] is! bool) {
        throw const ApiException.protocol();
      }
      return data['allowed'] as bool;
    } on ApiException catch (error) {
      if (error.kind == ApiFailureKind.forbidden) return false;
      rethrow;
    }
  }
}
