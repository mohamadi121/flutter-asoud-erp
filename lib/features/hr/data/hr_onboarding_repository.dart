import 'dart:convert';

import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/utils/identity_request_id.dart';
import '../../office_setup/data/repositories/frappe_office_repository.dart';
import '../../office_setup/domain/entities/office.dart';

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

class PersonnelIdentityCandidate {
  const PersonnelIdentityCandidate({
    required this.profileId,
    required this.displayName,
    this.firstName,
    this.lastName,
    this.gender,
    this.birthDate,
    this.employeeId,
  });

  final String profileId, displayName;
  final String? firstName, lastName, gender, birthDate, employeeId;
  bool get hasEmployee => employeeId != null;
  bool get isVerified => true;
}

class PersonnelRegistrationOptions {
  PersonnelRegistrationOptions.fromJson(Map<String, dynamic> json)
      : supportsRegistration = json['personnel_registration'] == true,
        supportsLegacyRegistration = json['personnel_registration'] == false &&
            json['personnel_registration_version'] == 1,
        version = json['personnel_registration_version'] is int
            ? json['personnel_registration_version'] as int : 1,
        genders = _ids(json['gender']),
        employmentTypes = _ids(json['employment_type']),
        employmentTypeLabels = Map.unmodifiable(
          json['employment_type_labels'] is Map
              ? {
                  for (final entry in (json['employment_type_labels'] as Map).entries)
                    if (entry.key is String && entry.value is String)
                      entry.key as String: entry.value as String,
                }
              : const <String, String>{},
        ),
        codingPolicy = Map.unmodifiable(json['coding_policy'] is Map
            ? Map<String, dynamic>.from(json['coding_policy'] as Map)
            : const <String, dynamic>{});

  static List<String> _ids(Object? value) => value is List
      ? List.unmodifiable(value.whereType<String>()) : const [];

  final bool supportsRegistration;
  final bool supportsLegacyRegistration;
  final int version;
  final List<String> genders, employmentTypes;
  final Map<String, String> employmentTypeLabels;
  final Map<String, dynamic> codingPolicy;
  bool get requiresDedicatedAdditionalNumber => version >= 2;
  bool get canCreateAdditionalEmployment =>
      !requiresDedicatedAdditionalNumber || codingPolicy['allow_override'] == true;
  bool get canSetPersonnelNumber =>
      codingPolicy['allow_override'] == true &&
      (!requiresDedicatedAdditionalNumber || canAssignManualPersonCode);
  bool get requiresManualPersonCode => codingPolicy['allocation'] == 'manual';
  bool get canAssignManualPersonCode => codingPolicy['can_assign_manual'] == true;
}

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
    this.personnelNumber,
    this.effectivePersonnelNumber,
    this.identityReviewRequired = false,
  });

  factory PersonnelRegistration.fromJson(Map<String, dynamic> json) {
    final activation = json['activation'];

    return PersonnelRegistration(
      person: _text(json.containsKey('profile_id') ? json['profile_id'] : json['person']) ?? '',
      employee: _text(json.containsKey('employee_id') ? json['employee_id'] : json['employee']),
      user: _text(json.containsKey('user_id') ? json['user_id'] : json['user']),
      company: _text(json.containsKey('company_id') ? json['company_id'] : json['company']) ?? '',
      personId: _text(json['person_id']),
      branchId: _text(json['branch_id']),
      reusedPerson: json['reused_person'] == true,
      accountCreated: json['account_created'] == true,
      roles: json['roles'] is List
          ? (json['roles'] as List).map((e) => '$e').toList(growable: false)
          : const [],
      activation: activation is Map && _text(activation['method']) != null
          ? PersonnelActivation.fromJson(Map<String, dynamic>.from(activation))
          : null,
      hrLead: json['hr_lead'] == true,
      sharedPersonCode: _text(json['shared_person_code']),
      personnelNumber: _text(json['personnel_number']),
      effectivePersonnelNumber: _text(json.containsKey('effective_personnel_number')
          ? json['effective_personnel_number']
          : json['personnel_number'] ?? json['shared_person_code']),
      identityReviewRequired: json['identity_review_required'] == true,
    );
  }

  final String person;
  String? get profileId => person.isEmpty ? null : person;
  final String? personId, branchId;
  final String? employee;
  final String? user;
  final String company;
  String? get employeeId => employee;
  String? get userId => user;
  String get companyId => company;
  final bool reusedPerson;
  final bool accountCreated;
  final List<String> roles;
  final PersonnelActivation? activation;
  final bool hrLead;
  final String? sharedPersonCode, personnelNumber, effectivePersonnelNumber;
  final bool identityReviewRequired;
}

/// Calls of `asoud_erp.api.v1.hr_onboarding`. Online only (`callMethod`): a
/// one-time temporary password must never sit in the offline queue.
class HrOnboardingRepository {
  HrOnboardingRepository(this.client);
  final FrappeApiClient client;
  final _identityKeys = <String, String>{};
  final _registrations = <String, Future<PersonnelRegistration>>{};
  final _settingsRevisions = <String, Future<String>>{};
  final _settingsWrites = <String, Future<void>>{};

  static const _base = 'asoud_erp.api.v1.hr_onboarding';

  ({int session, int office})? get _scope {
    final current = client;
    return current is FrappeClient ? current.queueContext : null;
  }
  ({int session, int office})? get sessionScope => _scope;

  void _requireScope(({int session, int office})? scope) {
    if (scope != _scope) throw FrappeClient.queueContextChanged;
  }

  Future<T> _online<T>(String method, Map<String, dynamic> data,
      T Function(Object?) decode) async {
    final scope = _scope;
    final body = await client.callMethod(method, data: data);
    _requireScope(scope);
    return AsoudApiResponse<T>.fromFrappe(body, decode).data;
  }

  Map<String, dynamic> _map(Object? value) {
    if (value is! Map) throw const ApiException.protocol();
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> _call(String method, Map<String, dynamic> data) =>
      _online('$_base.$method', data, _map);

  Future<PersonnelRegistrationOptions> options(String company) async {
    final scope = _scope;
    final response = await client.callAsoudMethod(
        'asoud_erp.api.v1.party.get_form_options', data: {'company': company});
    _requireScope(scope);
    return PersonnelRegistrationOptions.fromJson(_map(response));
  }

  Future<List<Office>> offices() async {
    final scope = _scope;
    final offices = await FrappeOfficeRepository(client).listOffices();
    _requireScope(scope);
    return offices;
  }

  Future<List<PersonnelIdentityCandidate>> findVerifiedCandidates({
    required String company,
    required String query,
  }) async {
    final search = query.trim();
    if (search.isEmpty) return const [];
    return _online('$_base.search_verified_personnel',
        {'company': company, 'search': search}, (value) {
      if (value is! List) throw const ApiException.protocol();
      return [
        for (final row in value.whereType<Map>())
          if (_text(row['profile_id']) != null && _text(row['display_name']) != null)
            PersonnelIdentityCandidate(
              profileId: _text(row['profile_id'])!,
              displayName: _text(row['display_name'])!,
              firstName: _text(row['first_name']),
              lastName: _text(row['last_name']),
              gender: _text(row['gender']),
              birthDate: _text(row['birth_date']),
              employeeId: _text(row['employee_id']),
            ),
      ];
    });
  }

  /// Complete organization settings with the revision from the Employee's
  /// own file. Retrying an uncertain write reuses the same revision and ID.
  Future<void> updateEmploymentSettings({
    required String company,
    required String employeeId,
    String? branchId,
    String? employmentType,
    required String requestId,
  }) {
    final values = {
      if (branchId != null) 'branch': branchId,
      if (employmentType != null) 'employment_type': employmentType,
    };
    if (values.isEmpty) return Future.value();
    final scope = _scope;
    final key = jsonEncode([scope?.session, company, employeeId, requestId, values]);
    return _settingsWrites.putIfAbsent(key, () async {
      try {
        final revision = await _settingsRevisions.putIfAbsent(key, () async {
          final opened = await _online('asoud_erp.api.v1.personnel.get_personnel',
              {'name': employeeId}, _map);
          if (opened['employee_id'] != employeeId || opened['company_id'] != company ||
              _text(opened['revision']) == null) {
            throw const ApiException.protocol();
          }
          return opened['revision'] as String;
        });
        _requireScope(scope);
        final saved = await _online('asoud_erp.api.v1.personnel.update_personnel', {
          'name': employeeId, 'revision': revision, 'request_id': requestId,
          'values': values,
        }, _map);
        if (saved['employee_id'] != employeeId || saved['company_id'] != company) {
          throw const ApiException.protocol();
        }
      } on ApiException catch (error) {
        if (error.kind == ApiFailureKind.conflict) _settingsRevisions.remove(key);
        rethrow;
      } finally {
        _settingsWrites.remove(key);
      }
    });
  }

  /// Omitting accountMode preserves the legacy registration behavior.
  /// Use `none` to register an employment with optional contact details.
  Future<PersonnelRegistration> register({
    required String company,
    required String? firstName,
    String? lastName,
    String? mobile,
    String? email,
    String? nationalId,
    String? gender,
    String? birthDate,
    String? dateOfJoining,
    String? jobTitle,
    String? department,
    String? branchId,
    String? employmentType,
    String? personnelNumber,
    String? manualPersonCode,
    List<String> detailGroups = const [],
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
        if (firstName != null) 'first_name': firstName,
        if (lastName != null) 'last_name': lastName,
        if (mobile != null) 'mobile': mobile,
        if (email != null) 'email': email,
        if (nationalId != null) 'national_id': nationalId,
        if (gender != null) 'gender': gender,
        if (birthDate != null) 'birth_date': birthDate,
        if (dateOfJoining != null) 'date_of_joining': dateOfJoining,
        if (jobTitle != null) 'job_title': jobTitle,
        if (department != null) 'department': department,
        if (branchId != null) 'branch': branchId,
        if (employmentType != null) 'employment_type': employmentType,
        if (personnelNumber != null) 'personnel_number': personnelNumber,
        if (manualPersonCode != null) 'manual_person_code': manualPersonCode,
        if (detailGroups.isNotEmpty) 'detail_groups': detailGroups,
        if (roles.isNotEmpty) 'roles': roles,
        if (accountMode != 'none') 'activation': activation,
        if (accountMode != null) 'account_mode': accountMode,
        if (profileId != null) 'profile_id': profileId,
        if (newEmployment) 'new_employment': true,
        if (requestId != null) 'request_id': requestId,
    };
    final key = jsonEncode([_scope?.session, payload, identityRequestId]);
    final request = identityRequestId ??
        _identityKeys.putIfAbsent(key, newIdentityRequestId);
    return _registrations.putIfAbsent(key, () async {
      try {
        return PersonnelRegistration.fromJson(await _call('register_personnel', {
          ...payload,
          'identity_request_id': request,
        }));
      } finally {
        _registrations.remove(key);
      }
    });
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
