import 'dart:convert';

import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/utils/identity_request_id.dart';

/// `data.activation` of `hr_onboarding.register_personnel` /
/// `issue_temporary_password`.
///
/// * temporary password: `{method: "temporary_password", temporary_password,
///   expires_in_hours: 72, must_change_on_first_login: true, note}` (shown once)
/// * invitation: `{method: "invite", expires_in_hours: 72, sent_to}`
class PersonnelActivation {
  const PersonnelActivation({
    required this.method,
    this.temporaryPassword,
    this.expiresInHours,
    this.mustChangeOnFirstLogin = false,
    this.sentTo,
    this.note,
  });

  factory PersonnelActivation.fromJson(Map<String, dynamic> json) {
    String? text(Object? v) {
      final value = '${v ?? ''}'.trim();
      return value.isEmpty ? null : value;
    }

    final hours = json['expires_in_hours'];
    return PersonnelActivation(
      method: '${json['method'] ?? ''}',
      temporaryPassword: text(json['temporary_password']),
      expiresInHours: hours is num ? hours.toInt() : null,
      mustChangeOnFirstLogin: json['must_change_on_first_login'] == true,
      sentTo: text(json['sent_to']),
      note: text(json['note']),
    );
  }

  final String method;
  final String? temporaryPassword;
  final int? expiresInHours;
  final bool mustChangeOnFirstLogin;
  final String? sentTo;
  final String? note;

  bool get isTemporaryPassword => method == 'temporary_password';
}

/// `hr_onboarding.register_personnel` answer:
/// `{person, employee, user, company, reused_person, account_created, roles,
/// activation, hr_lead}`.
class PersonnelRegistration {
  const PersonnelRegistration({
    required this.person,
    this.employee,
    this.user,
    this.company = '',
    this.reusedPerson = false,
    this.accountCreated = false,
    this.roles = const [],
    this.activation,
    this.hrLead = false,
    this.personId,
    this.branchId,
    this.sharedPersonCode,
    this.identityReviewRequired = false,
  });

  factory PersonnelRegistration.fromJson(Map<String, dynamic> json) {
    final activation = json['activation'];
    String? text(Object? v) {
      final value = '${v ?? ''}'.trim();
      return value.isEmpty ? null : value;
    }

    return PersonnelRegistration(
      person: text(json['profile_id'] ?? json['person']) ?? '',
      employee: text(json['employee_id'] ?? json['employee']),
      user: text(json['user_id'] ?? json['user']),
      company: text(json['company_id'] ?? json['company']) ?? '',
      personId: text(json['person_id']),
      branchId: text(json['branch_id']),
      reusedPerson: json['reused_person'] == true,
      accountCreated: json['account_created'] == true,
      roles: json['roles'] is List
          ? (json['roles'] as List).map((e) => '$e').toList(growable: false)
          : const [],
      activation: activation is Map
          ? PersonnelActivation.fromJson(Map<String, dynamic>.from(activation))
          : null,
      hrLead: json['hr_lead'] == true,
      sharedPersonCode: text(json['shared_person_code']),
      identityReviewRequired: json['identity_review_required'] == true,
    );
  }

  final String person;
  String? get profileId => person.isEmpty ? null : person;
  final String? personId, branchId;
  final String? employee;
  final String? user;
  final String company;
  final bool reusedPerson;
  final bool accountCreated;
  final List<String> roles;
  final PersonnelActivation? activation;
  final bool hrLead;
  final String? sharedPersonCode;
  final bool identityReviewRequired;
}

/// Calls of `asoud_erp.api.v1.hr_onboarding`. Online only (`callMethod`): a
/// one-time temporary password must never sit in the offline queue.
class HrOnboardingRepository {
  HrOnboardingRepository(this.client);
  final FrappeApiClient client;
  final _identityKeys = <String, String>{};

  static const _base = 'asoud_erp.api.v1.hr_onboarding';

  Future<Map<String, dynamic>> _call(String method,
      Map<String, dynamic> data) async {
    final body = await client.callMethod('$_base.$method', data: data);
    final envelope = body['message'];
    final result = envelope is Map ? envelope['data'] : null;
    if (envelope is! Map || envelope['ok'] != true || result is! Map) {
      throw const ApiException.protocol();
    }
    return Map<String, dynamic>.from(result);
  }

  /// Omitting accountMode preserves the legacy registration behavior.
  /// Use `none` to register an employment with optional contact details.
  Future<PersonnelRegistration> register({
    required String company,
    required String firstName,
    required String lastName,
    String? mobile,
    String? email,
    String? nationalId,
    String? gender,
    String? birthDate,
    String? dateOfJoining,
    String? jobTitle,
    String? department,
    List<String> roles = const [],
    String activation = 'invite',
    String? requestId,
    String? identityRequestId,
    String? accountMode,
    String? profileId,
    bool newEmployment = false,
  }) async {
    final payload = <String, dynamic>{
        'company': company,
        'first_name': firstName,
        'last_name': lastName,
        if (mobile != null) 'mobile': mobile,
        if (email != null) 'email': email,
        if (nationalId != null) 'national_id': nationalId,
        if (gender != null) 'gender': gender,
        if (birthDate != null) 'birth_date': birthDate,
        if (dateOfJoining != null) 'date_of_joining': dateOfJoining,
        if (jobTitle != null) 'job_title': jobTitle,
        if (department != null) 'department': department,
        if (roles.isNotEmpty) 'roles': roles,
        if (accountMode != 'none') 'activation': activation,
        if (accountMode != null) 'account_mode': accountMode,
        if (profileId != null) 'profile_id': profileId,
        if (newEmployment) 'new_employment': true,
        if (requestId != null) 'request_id': requestId,
    };
    final key = jsonEncode(payload);
    final request = identityRequestId ??
        _identityKeys.putIfAbsent(key, newIdentityRequestId);
    return PersonnelRegistration.fromJson(await _call('register_personnel', {
      ...payload,
      'identity_request_id': request,
    }));
  }

  Future<PersonnelRegistration> manageAccount({
    required String company,
    required String employeeId,
    required String accountMode,
    String? email,
    String? userId,
    String activation = 'invite',
  }) async => PersonnelRegistration.fromJson(
      await _call('manage_personnel_account', {
        'company': company,
        'employee_id': employeeId,
        'account_mode': accountMode,
        if (email != null) 'email': email,
        if (userId != null) 'user_id': userId,
        if (accountMode == 'create') 'activation': activation,
      }));

  /// `issue_temporary_password(party_profile)`: a new temporary password,
  /// valid 72 hours, shown once.
  Future<PersonnelActivation> issueTemporaryPassword(
          String partyProfile) async =>
      PersonnelActivation.fromJson(
          await _call('issue_temporary_password', {'party_profile': partyProfile}));
}
