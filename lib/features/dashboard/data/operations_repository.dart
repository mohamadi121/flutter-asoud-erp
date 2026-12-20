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

    // Unlike the session profile cache, these reads must be live. A failed
    // refresh must not retain cards from the previous office or permissions.
    final results = await Future.wait([
      FrappeOfficeRepository(client).getDefaultOffice(),
      client.callAsoudMethod('asoud_erp.api.v1.auth.current_user'),
    ]);
    final office = results[0];
    if (office is! Office || office.name != company) {
      throw const ApiException(
        kind: ApiFailureKind.validation,
        message: 'دفتر جاری تغییر کرده است. دفتر را دوباره انتخاب کنید.',
      );
    }
    final rawUser = results[1];
    if (rawUser is! Map) throw const ApiException.protocol();
    final FrappeUserContext user;
    try {
      user = FrappeUserContext.fromJson(Map<String, dynamic>.from(rawUser));
    } on Object {
      throw const ApiException.protocol();
    }
    final roles = user.roles;
    final isAdmin =
        user.userId == 'Administrator' || roles.contains('System Manager');
    final hasHr = isAdmin ||
        roles.contains('HR Manager') ||
        (user.employeeId?.isNotEmpty == true && user.company == company);
    final hasFinance =
        isAdmin || Capabilities.fromRoles(roles).canSeeAccounting;
    final modules = {
      if (hasHr) OperationsModule.hr,
      if (hasFinance) OperationsModule.finance,
    };
    if (isAdmin) {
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
    return modules;
  }
}
