import 'dart:async';

import '../../../core/network/api_exception.dart';
import '../../../core/offline/offline_failure.dart';
import '../../../core/utils/jalali_date.dart';
import 'personnel_record.dart';

Map<String, dynamic> _object(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};
String _string(Object? value) => value?.toString() ?? '';
int _int(Object? value) => value is num ? value.toInt() : 0;
double _double(Object? value) => value is num ? value.toDouble() : 0;
bool _bool(Object? value) => value == true || value == 1;
T? _optional<T>(Object? value, T Function(Map<String, dynamic>) parse) =>
    value == null ? null : parse(_object(value));
List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) parse) =>
    value is List
        ? List<T>.unmodifiable(value.map((row) => parse(_object(row))))
        : const [];

// Old servers may omit detail from the self response. Adapt the same authorized
// snapshot; never do a second employee/office lookup or grant edit rights.
Map<String, dynamic> _selfDisplayDetail(Map<String, dynamic> json) {
  final detail = _object(json['detail']);
  if (detail.isNotEmpty) return detail;
  final header = _object(json['header']);
  final personal = _object(json['personal']);
  final emergency = _object(personal['emergency']);
  final organization = _object(json['organization']);
  final reference = PersonnelReference.fromJson(json);
  return {
    'profile': {
      ...personal,
      'id': reference.routeId,
      'employee_id': reference.employeeId,
      'person_id': reference.personId,
      'profile_id': reference.profileId,
      'personnel_number': reference.personnelNumber,
      'employee_number': reference.identityLinkConflict || reference.hasEffectivePersonnelNumber
          ? reference.displayPersonnelNumber : reference.displayPersonnelNumber ?? organization['employee_number'],
      if (reference.hasEffectivePersonnelNumber)
        'effective_personnel_number': reference.displayPersonnelNumber,
      'identity_link_conflict': reference.identityLinkConflict,
      'company_id': reference.companyId,
      'branch_id': reference.branchId,
      'user_id': reference.userId,
      'record_state': reference.recordState,
      'display_name': header['name'],
      'company': header['company'],
      'department_label':
          organization['department_name'] ?? header['department_name'],
      'job_title_label': header['designation_label'] ?? header['designation'],
      'employment_type': header['employment_type'],
      'date_of_joining': header['date_of_joining'],
      'employee_status': header['status'],
      'shared_person_code': reference.identityLinkConflict
          ? null : reference.sharedPersonCode ?? header['shared_person_code'],
      'photo_record': header['photo_record'],
      'needs_employee_details':
          !_bool(header['linked']) && _string(header['employee_code']).isEmpty,
      'reports_to_label': _object(organization['reports_to'])['name'],
      'emergency_contact_name': emergency['name'],
      'emergency_phone': emergency['phone'],
      'emergency_relation': emergency['relation'],
    },
    'records': const [],
    'revision': json['revision'],
    'can_edit': false,
  };
}

/// Server state of an overview card. `error` is a section that failed.
class OverviewCard {
  const OverviewCard(this.state, {this.reason, this.values = const {}});

  factory OverviewCard.fromJson(Object? json) {
    final map = _object(json);
    final state = _string(map['state']);
    final reason = map['reason']?.toString();
    return OverviewCard(state.isEmpty ? 'unavailable' : state,
        reason: state.isEmpty ? 'error' : reason, values: map);
  }

  /// ok, zero, not_recorded, unavailable, not_permitted or not_configured.
  final String state;
  final String? reason;
  final Map<String, dynamic> values;
}

Map<String, OverviewCard> _cards(Object? value) => Map.unmodifiable({
      for (final entry in _object(value).entries)
        entry.key: OverviewCard.fromJson(entry.value)
    });

class CollaborationStatus {
  const CollaborationStatus({this.code = '', this.label = ''});

  static CollaborationStatus? fromJson(Object? json) {
    final map = _object(json);
    final label = _string(map['label']);
    return label.isEmpty
        ? null
        : CollaborationStatus(code: _string(map['code']), label: label);
  }

  final String code, label;
}

/// A value the server names as still missing, and the section that holds it.
class MissingField {
  const MissingField(
      {this.field = '',
      this.label = '',
      this.section = '',
      this.blocking = false});

  factory MissingField.fromJson(Map<String, dynamic> json) => MissingField(
      field: _string(json['field']),
      label: _string(json['label']),
      section: _string(json['section']),
      blocking: _bool(json['blocking']));

  final String field, label, section;
  final bool blocking;
}

class PersonnelFile {
  PersonnelFile._(Map<String, dynamic> json)
      : raw = Map<String, dynamic>.unmodifiable(json),
        financialHidden = false,
        profileId = _string(PersonnelReference.fromJson(json).profileId),
        canEdit = _bool(json['can_edit']),
        adminIdentity = _bool(json['admin_identity']),
        revision = _string(json['revision']),
        detail = Map<String, dynamic>.unmodifiable(_object(json['detail'])),
        displayDetail =
            Map<String, dynamic>.unmodifiable(_selfDisplayDetail(json)),
        header = PersonnelHeader.fromJson(_object(json['header'])),
        personal = PersonalInfo.fromJson(_object(json['personal'])),
        organization = OrganizationInfo.fromJson(_object(json['organization'])),
        employment = EmploymentInfo.fromJson(_object(json['employment'])),
        openRequests = _object(json['open_requests']),
        sectionStates = _object(json['section_states']),
        documentFollowupCount = json['document_followup_count'] == null
            ? null
            : _int(json['document_followup_count']),
        contracts = _list(json['contracts'], ContractSummary.fromJson),
        contractsVisible = json['contracts_visible'] != false,
        salary = SalarySummary.fromJson(_object(json['salary'])),
        documents = _list(json['documents'], PersonnelDocument.fromJson),
        history = _list(json['history'], HistoryEvent.fromJson),
        attendance = _optional(json['attendance'], AttendanceSummary.fromJson),
        leave = _list(json['leave'], LeaveBalance.fromJson),
        activity = _list(json['activity'], ActivityItem.fromJson),
        cards = _cards(json['cards']),
        historyTruncated = _bool(json['history_truncated']);

  factory PersonnelFile.fromJson(Map<String, dynamic> json) =>
      PersonnelFile._(json);

  PersonnelFile._filtered(this.raw,
      {required this.documents,
      required this.documentFollowupCount,
      required Map<String, dynamic> detail,
      required Map<String, dynamic> displayDetail})
      : financialHidden = true,
        cards = _ownCards(_cards(raw['cards']), documentFollowupCount),
        historyTruncated = _bool(raw['history_truncated']),
        profileId = _string(raw['profile_id']),
        canEdit = _bool(raw['can_edit']),
        adminIdentity = _bool(raw['admin_identity']),
        revision = _string(raw['revision']),
        detail = Map<String, dynamic>.unmodifiable(detail),
        displayDetail = Map<String, dynamic>.unmodifiable(displayDetail),
        header = PersonnelHeader.fromJson(_object(raw['header'])),
        personal = PersonalInfo.fromJson(_object(raw['personal'])),
        organization = OrganizationInfo.fromJson(_object(raw['organization'])),
        employment = EmploymentInfo.fromJson(_object(raw['employment'])),
        openRequests = _object(raw['open_requests']),
        sectionStates = _object(raw['section_states']),
        contracts = _list(raw['contracts'], ContractSummary.fromJson),
        contractsVisible = raw['contracts_visible'] != false,
        salary = SalarySummary.fromJson(_object(raw['salary'])),
        history = _list(raw['history'], HistoryEvent.fromJson),
        attendance = _optional(raw['attendance'], AttendanceSummary.fromJson),
        leave = _list(raw['leave'], LeaveBalance.fromJson),
        activity = _list(raw['activity'], ActivityItem.fromJson);

  final String profileId, revision;
  PersonnelReference get reference => PersonnelReference.fromJson(raw);
  String? get employeeId => reference.employeeId;
  String? get personId => reference.personId;
  String? get companyId => reference.companyId;
  String? get branchId => reference.branchId;
  String? get userId => reference.userId;
  String? get sharedPersonCode => reference.identityLinkConflict
      ? null : reference.sharedPersonCode ?? header.sharedPersonCode;
  String? get personnelNumber => reference.personnelNumber;
  final Map<String, dynamic> detail, displayDetail;
  final bool canEdit;
  final bool adminIdentity;
  final PersonnelHeader header;
  final PersonalInfo personal;
  final OrganizationInfo organization;
  final EmploymentInfo employment;
  final Map<String, dynamic> openRequests;
  final Map<String, dynamic> sectionStates;
  final int? documentFollowupCount;
  final List<ContractSummary> contracts;
  final bool contractsVisible;
  final SalarySummary salary;
  final List<PersonnelDocument> documents;
  final List<HistoryEvent> history;
  final AttendanceSummary? attendance;
  final List<LeaveBalance> leave;
  final List<ActivityItem> activity;

  /// Empty from an older server.
  final Map<String, OverviewCard> cards;
  final bool historyTruncated;

  /// The payload this file was parsed from; [hideFinancialDocuments] rebuilds
  /// it with the own-view rules applied.
  final Map<String, dynamic> raw;

  /// True in the own view, where «مالی» documents are removed.
  final bool financialHidden;
}

// The own view hides financial documents, so their follow-up count follows.
Map<String, OverviewCard> _ownCards(
    Map<String, OverviewCard> cards, int? followUp) {
  final card = cards['documents_followup'];
  if (card == null || followUp == null || !const {'ok', 'zero'}.contains(card.state)) {
    return cards;
  }
  return Map.unmodifiable({
    ...cards,
    'documents_followup': OverviewCard(followUp == 0 ? 'zero' : 'ok',
        values: {...card.values, 'count': followUp}),
  });
}

class PersonnelHeader {
  PersonnelHeader._(Map<String, dynamic> json)
      : name = _string(json['name']),
        employeeCode = json['employee_code']?.toString(),
        sharedPersonCode = json['shared_person_code']?.toString(),
        designation = _string(json['designation']),
        designationLabel = json['designation_label']?.toString(),
        department = _string(json['department']),
        departmentName = _string(json['department_name']),
        company = _string(json['company']),
        status = _string(json['status']),
        photoRecord = json['photo_record']?.toString(),
        employmentType = _string(json['employment_type']),
        dateOfJoining = _string(json['date_of_joining']),
        serviceLength =
            _optional(json['service_length'], ServiceLength.fromJson),
        linked = _bool(json['linked']),
        collaborationStatus =
            CollaborationStatus.fromJson(json['collaboration_status']),
        jobLabel = _string(json['job_label']),
        employmentTypeLabel = _string(json['employment_type_label']),
        positionLabel = _string(json['position_label']);

  factory PersonnelHeader.fromJson(Map<String, dynamic> json) =>
      PersonnelHeader._(json);

  final String name,
      designation,
      department,
      departmentName,
      company,
      status,
      employmentType,
      dateOfJoining;
  final String? employeeCode, sharedPersonCode, photoRecord, designationLabel;
  final ServiceLength? serviceLength;
  final bool linked;
  final CollaborationStatus? collaborationStatus;
  final String jobLabel, employmentTypeLabel, positionLabel;

  bool get isActive => status == 'Active';
}

class ServiceLength {
  const ServiceLength({this.years = 0, this.months = 0, this.days = 0});

  factory ServiceLength.fromJson(Map<String, dynamic> json) => ServiceLength(
      years: _int(json['years']),
      months: _int(json['months']),
      days: _int(json['days']));

  final int years, months, days;

  String get label {
    final parts = [
      if (years > 0) '${toPersianDigits(years)} سال',
      if (months > 0) '${toPersianDigits(months)} ماه',
    ];
    return parts.isEmpty ? 'کمتر از یک ماه' : parts.join(' و ');
  }
}

class PersonalInfo {
  PersonalInfo._(Map<String, dynamic> json)
      : nationalId = _string(json['national_id']),
        fatherName = _string(json['father_name']),
        birthDate = _string(json['birth_date']),
        gender = _string(json['employee_gender']),
        maritalStatus = _string(json['marital_status']),
        familyBackground = _string(json['family_background']),
        bloodGroup = _string(json['blood_group']),
        mobile = _string(json['mobile']),
        phone = _string(json['phone']),
        email = _string(json['email']),
        companyEmail = _string(json['company_email']),
        address = _string(json['address_line']),
        province = _string(json['province']),
        city = _string(json['city']),
        postalCode = _string(json['postal_code']),
        permanentAddress = _string(json['permanent_address']),
        emergency = EmergencyContact.fromJson(_object(json['emergency'])),
        education = _list(json['education'], EducationRow.fromJson),
        previousWork = _list(json['previous_work'], PreviousWork.fromJson);

  factory PersonalInfo.fromJson(Map<String, dynamic> json) =>
      PersonalInfo._(json);

  final String nationalId,
      fatherName,
      birthDate,
      gender,
      maritalStatus,
      familyBackground,
      bloodGroup,
      mobile,
      phone,
      email,
      companyEmail,
      address,
      province,
      city,
      postalCode,
      permanentAddress;
  final EmergencyContact emergency;
  final List<EducationRow> education;
  final List<PreviousWork> previousWork;
}

class EmergencyContact {
  const EmergencyContact({this.name = '', this.phone = '', this.relation = ''});

  factory EmergencyContact.fromJson(Map<String, dynamic> json) =>
      EmergencyContact(
          name: _string(json['name']),
          phone: _string(json['phone']),
          relation: _string(json['relation']));

  final String name, phone, relation;
}

class EducationRow {
  const EducationRow(
      {this.qualification = '',
      this.school = '',
      this.level = '',
      this.yearOfPassing,
      this.major = ''});

  factory EducationRow.fromJson(Map<String, dynamic> json) => EducationRow(
      qualification: _string(json['qualification']),
      school: _string(json['school']),
      level: _string(json['level']),
      yearOfPassing: json['year_of_passing'] == null
          ? null
          : _int(json['year_of_passing']),
      major: _string(json['major']));

  final String qualification, school, level, major;
  final int? yearOfPassing;
}

class PreviousWork {
  const PreviousWork(
      {this.company = '', this.designation = '', this.experience = ''});

  factory PreviousWork.fromJson(Map<String, dynamic> json) => PreviousWork(
      company: _string(json['company']),
      designation: _string(json['designation']),
      experience: _string(json['experience']));

  final String company, designation, experience;
}

/// Dedicated online data for the editable native Employee child tables.
class PersonnelBackground {
  PersonnelBackground.fromJson(Map<String, dynamic> json)
      : section = _string(json['section']),
        companyId = _string(json['company_id']),
        employeeId = _string(json['employee_id']),
        revision = _string(json['revision']),
        available = _bool(json['available']),
        canEdit = _bool(json['can_edit']),
        rows = _list(json['rows'], BackgroundRow.fromJson),
        settings = Map.unmodifiable(_object(json['settings'])),
        highest = _optional(json['highest'], BackgroundRow.fromJson),
        extended = _bool(json['extended']),
        members = _list(json['members'], BackgroundRow.fromJson),
        documents = _list(json['documents'], BackgroundRow.fromJson),
        levels = List.unmodifiable((json['levels'] as List? ?? const []).whereType<String>());

  final String section, companyId, employeeId, revision;
  final bool available, canEdit;
  final List<BackgroundRow> rows;
  final List<BackgroundRow> members, documents;
  final Map<String, dynamic> settings;
  final BackgroundRow? highest;
  final bool extended;
  final List<String> levels;
}

class BackgroundRow {
  BackgroundRow.fromJson(Map<String, dynamic> json)
      : id = _string(json['id']), values = Map.unmodifiable(json);

  final String id;
  final Map<String, dynamic> values;
  String text(String key) => _string(values[key]);
}

class OrganizationInfo {
  OrganizationInfo._(Map<String, dynamic> json)
      : company = _string(json['company']),
        department = _string(json['department']),
        departmentName = _string(json['department_name']),
        departmentPath = json['department_path'] is List
            ? List<String>.unmodifiable(
                (json['department_path'] as List).map(_string))
            : const [],
        designation = _string(json['designation']),
        branch = _string(json['branch']),
        employeeNumber = _string(json['employee_number']),
        directReports = _int(json['direct_reports']),
        reportsTo = _optional(json['reports_to'], ManagerSummary.fromJson),
        managerSource = json['manager_source']?.toString(),
        managerEditable = json['manager_editable'] != false,
        managerAssignedOn = _string(json['manager_assigned_on']),
        managerHistory =
            _list(json['manager_history'], ManagerChange.fromJson);

  factory OrganizationInfo.fromJson(Map<String, dynamic> json) =>
      OrganizationInfo._(json);

  final String company,
      department,
      departmentName,
      designation,
      branch,
      employeeNumber;
  final List<String> departmentPath;
  final int directReports;
  final ManagerSummary? reportsTo;

  /// `chart`, `manual` or null.
  final String? managerSource;
  final bool managerEditable;
  final String managerAssignedOn;
  final List<ManagerChange> managerHistory;
}

class ManagerChange {
  const ManagerChange(
      {this.date = '',
      this.managerName = '',
      this.previousName = '',
      this.by = '',
      this.reason = ''});

  factory ManagerChange.fromJson(Map<String, dynamic> json) => ManagerChange(
      date: _string(json['date']),
      managerName: _string(json['manager_name']),
      previousName: _string(json['previous_name']),
      by: _string(json['by']),
      reason: _string(json['reason']));

  final String date, managerName, previousName, by, reason;
}

class ManagerSummary {
  const ManagerSummary(
      {this.employee = '',
      this.name = '',
      this.designation = '',
      this.departmentName = ''});

  factory ManagerSummary.fromJson(Map<String, dynamic> json) => ManagerSummary(
      employee: _string(json['employee']),
      name: _string(json['name']),
      designation: _string(json['designation']),
      departmentName: _string(json['department_name']));

  final String employee, name, designation, departmentName;
}

class EmploymentInfo {
  EmploymentInfo._(Map<String, dynamic> json)
      : employmentType = _string(json['employment_type']),
        dateOfJoining = _string(json['date_of_joining']),
        status = _string(json['status']),
        serviceLength =
            _optional(json['service_length'], ServiceLength.fromJson),
        scheduledConfirmationDate =
            _string(json['scheduled_confirmation_date']),
        finalConfirmationDate = _string(json['final_confirmation_date']),
        contractEndDate = _string(json['contract_end_date']),
        noticeDays = _int(json['notice_number_of_days']),
        relievingDate = _string(json['relieving_date']),
        relievingReason = _string(json['relieving_reason']),
        statusChangedAt = _string(json['status_changed_at']),
        settlementStatus = _string(_object(json['settlement'])['status']),
        settlementState = _string(_object(json['settlement'])['state']),
        holidayList = _string(json['holiday_list']),
        defaultShift = _string(json['default_shift']),
        employmentTypeLabel = _string(json['employment_type_label']),
        collaborationStatus =
            CollaborationStatus.fromJson(json['collaboration_status']),
        missingFields = _list(json['missing_fields'], MissingField.fromJson),
        probationStatus = _string(_object(json['probation'])['status']),
        probationLabel = _string(_object(json['probation'])['label']),
        probationEndDate = _string(_object(json['probation'])['end_date']),
        probationApplicable = _object(json['probation'])['applicable'] as bool?,
        noticeState = _string(_object(json['notice'])['state']),
        lastStatusChange =
            Map<String, dynamic>.unmodifiable(_object(json['last_status_change']));

  factory EmploymentInfo.fromJson(Map<String, dynamic> json) =>
      EmploymentInfo._(json);

  final String employmentType,
      dateOfJoining,
      status,
      scheduledConfirmationDate,
      finalConfirmationDate,
      contractEndDate,
      relievingDate,
      relievingReason,
      statusChangedAt,
      settlementStatus,
      settlementState,
      holidayList,
      defaultShift;
  final ServiceLength? serviceLength;
  final int noticeDays;
  final String employmentTypeLabel,
      probationStatus,
      probationLabel,
      probationEndDate,
      noticeState;
  final bool? probationApplicable;
  final CollaborationStatus? collaborationStatus;
  final List<MissingField> missingFields;

  /// `{state, date, from, to}`; empty from an older server.
  final Map<String, dynamic> lastStatusChange;
}

class ContractSummary {
  ContractSummary._(Map<String, dynamic> json)
      : name = _string(json['name']),
        number = _string(json['number']),
        registeredOn = _string(json['registered_on']),
        renewedFrom = _string(json['renewed_from']),
        addendumOf = _string(json['addendum_of']),
        renewalStatus = _string(json['renewal_status']),
        canRenew = _bool(json['can_renew']),
        startDate = _string(json['start_date']),
        endDate = _string(json['end_date']),
        status = _string(json['status']),
        isSigned = _bool(json['is_signed']),
        signedOn = _string(json['signed_on']),
        signatureMethod = _string(json['signature_method']),
        externalRecord = _bool(json['external_record']),
        docstatus = _int(json['docstatus']),
        state = _string(json['state']),
        daysRemaining = json['days_remaining'] == null
            ? null
            : _int(json['days_remaining']),
        terms = _string(json['terms']),
        contractType = _string(json['contract_type']),
        statusLabel = _string(json['status_label']),
        overlaps = json['overlaps'] is List
            ? List<String>.unmodifiable((json['overlaps'] as List).map(_string))
            : const [],
        file = _optional(json['file'], AttachmentRef.fromJson);

  factory ContractSummary.fromJson(Map<String, dynamic> json) =>
      ContractSummary._(json);

  final String name, startDate, endDate, status, signedOn, state, terms;
  final String number, registeredOn, renewedFrom, renewalStatus, addendumOf;
  final bool canRenew;
  final bool isSigned;
  final bool externalRecord;
  final String signatureMethod;
  final int docstatus;
  final int? daysRemaining;
  final AttachmentRef? file;

  /// Empty when none was recorded.
  final String contractType, statusLabel;
  final List<String> overlaps;

  String get stateLabel => switch (state) {
        'draft' => 'پیش‌نویس',
        'unsigned' => 'امضا نشده',
        'upcoming' => 'آینده',
        'active' => 'فعال',
        'expired' => 'منقضی',
        _ => state,
      };
}

class AttachmentRef {
  const AttachmentRef({this.id = '', this.filename = ''});

  factory AttachmentRef.fromJson(Map<String, dynamic> json) => AttachmentRef(
      id: _string(json['id']), filename: _string(json['filename']));

  final String id, filename;
}

class SalarySummary {
  SalarySummary._(Map<String, dynamic> json)
      : visible = _bool(json['visible']),
        initialAssignmentState = _string(json['initial_assignment_state']),
        currency = _string(json['currency']),
        current = _optional(json['current'], SalaryAssignment.fromJson),
        history = _list(json['history'], SalaryAssignment.fromJson),
        latestSlip = _optional(json['latest_slip'], SalarySlipSummary.fromJson),
        state = _string(json['state']),
        conflict = _bool(json['conflict']),
        conflictDate = _string(json['conflict_date']),
        conflicts = _list(json['conflicts'], SalaryAssignment.fromJson),
        employmentStatus =
            CollaborationStatus.fromJson(json['employment_status']),
        legacy = json['legacy'] == null
            ? null
            : Map<String, String>.unmodifiable(_object(json['legacy'])
                .map((key, value) => MapEntry(key, _string(value))));

  factory SalarySummary.fromJson(Map<String, dynamic> json) =>
      SalarySummary._(json);

  final bool visible;
  final String initialAssignmentState;
  final String currency;
  final SalaryAssignment? current;
  final List<SalaryAssignment> history;
  final SalarySlipSummary? latestSlip;
  final Map<String, String>? legacy;

  /// Empty from an older server.
  final String state, conflictDate;
  final bool conflict;
  final List<SalaryAssignment> conflicts;
  final CollaborationStatus? employmentStatus;
}

class SalaryAssignment {
  const SalaryAssignment(
      {this.name = '',
      this.salaryStructure = '',
      this.fromDate = '',
      this.base = 0,
      this.variable = 0,
      this.currency = '',
      this.conflict = false});

  factory SalaryAssignment.fromJson(Map<String, dynamic> json) =>
      SalaryAssignment(
          name: _string(json['name']),
          salaryStructure: _string(json['salary_structure']),
          fromDate: _string(json['from_date']),
          base: _double(json['base']),
          variable: _double(json['variable']),
          currency: _string(json['currency']),
          conflict: _bool(json['conflict']));

  final bool conflict;
  final String name, salaryStructure, fromDate, currency;
  final double base, variable;
}

class SalarySlipSummary {
  SalarySlipSummary._(Map<String, dynamic> json)
      : name = _string(json['name']),
        startDate = _string(json['start_date']),
        endDate = _string(json['end_date']),
        grossPay = _double(json['gross_pay']),
        totalDeduction = _double(json['total_deduction']),
        netPay = _double(json['net_pay']),
        earnings = _list(json['earnings'], SalaryLine.fromJson),
        deductions = _list(json['deductions'], SalaryLine.fromJson);

  factory SalarySlipSummary.fromJson(Map<String, dynamic> json) =>
      SalarySlipSummary._(json);

  final String name, startDate, endDate;
  final double grossPay, totalDeduction, netPay;
  final List<SalaryLine> earnings, deductions;
}

class SalaryLine {
  const SalaryLine({this.component = '', this.amount = 0});

  factory SalaryLine.fromJson(Map<String, dynamic> json) => SalaryLine(
      component: _string(json['component']), amount: _double(json['amount']));

  final String component;
  final double amount;
}

const personnelDocumentCategories = [
  'Identity',
  'Education',
  'Training',
  'Employment',
  'Medical',
  'Financial',
  'Other',
];

String documentCategoryLabel(String key) => switch (key) {
      'Identity' => 'هویتی',
      'Education' => 'تحصیلی',
      'Training' => 'آموزشی',
      'Employment' => 'استخدامی',
      'Medical' => 'پزشکی',
      'Financial' => 'مالی',
      'Other' || '' => 'سایر',
      _ => key,
    };

/// The employee's own view never shows «مالی» documents; the old my-info page
/// hid them with the same rule. HR viewing another person is unaffected.
bool isFinancialDocument(String category) =>
    category.trim().toLowerCase() == 'financial';

/// Ids of the financial documents of [file]; `document` records carry the
/// document id in `name` and have no category of their own.
Set<String> financialDocumentIds(PersonnelFile file) => {
      for (final document in file.documents)
        if (isFinancialDocument(document.category) && document.id.isNotEmpty)
          document.id,
    };

/// A `document` record hidden in the own view: its name is a financial
/// document id, or the row carries the financial category itself.
bool isHiddenFinancialRecord(Map record, Set<String> financialIds) =>
    record['kind'] == 'document' &&
    (financialIds.contains('${record['name'] ?? ''}') ||
        isFinancialDocument('${record['document_category'] ?? ''}'));

/// [file] as the employee's own view sees it: the financial documents and the
/// records pointing at them are removed. The server payload stays untouched;
/// this only changes what the own screen renders.
PersonnelFile hideFinancialDocuments(PersonnelFile file) {
  final ids = financialDocumentIds(file);
  final documents =
      file.documents.where((d) => !isFinancialDocument(d.category)).toList();
  // The own view renders displayDetail (the server detail, or the header
  // fallback); it must lose the financial records and the financial document
  // ids it carries.
  final displayDetail = _hideFinancialRecords(file.displayDetail, ids);
  // The server counts follow-ups over the same documents; subtracting the
  // hidden ones keeps the tile consistent with the filtered list.
  final followUp = file.documentFollowupCount == null
      ? null
      : (file.documentFollowupCount! -
              file.documents
                  .where((document) => isFinancialDocument(document.category))
                  .where((document) => const {
                        'expired',
                        'expiring',
                      }.contains(document.status))
                  .length)
          .clamp(0, file.documentFollowupCount!);
  return PersonnelFile._filtered(file.raw,
      documents: documents,
      documentFollowupCount: followUp,
      detail: displayDetail,
      displayDetail: displayDetail);
}

Map<String, dynamic> _hideFinancialRecords(
        Map<String, dynamic> detail, Set<String> ids) =>
    detail['records'] is! List
        ? detail
        : {
            ...detail,
            'records': [
              for (final row in detail['records'] as List)
                if (row is! Map || !isHiddenFinancialRecord(row, ids)) row,
            ],
          };

class PersonnelDocument {
  const PersonnelDocument(
      {this.id = '',
      this.title = '',
      this.category = '',
      this.documentNumber = '',
      this.issueDate = '',
      this.expiryDate = '',
      this.status = '',
      this.filename = '',
      this.documentType = '',
      this.expiryState = '',
      this.notes = '',
      this.uploadedBy = '',
      this.uploadedOn = '',
      this.created = '',
      this.accessLevel = '',
      this.source = '',
      this.sourceLabel = '',
      this.readOnly = false,
      this.versions = const [],
      this.download});

  factory PersonnelDocument.fromJson(Map<String, dynamic> json) =>
      PersonnelDocument(
          id: _string(json['id']),
          title: _string(json['title']),
          category: _string(json['category']),
          documentNumber: _string(json['document_number']),
          issueDate: _string(json['issue_date']),
          expiryDate: _string(json['expiry_date']),
          status: _string(json['status']),
          filename: _string(json['filename']),
          documentType: _string(json['document_type']),
          expiryState: _string(json['expiry_state']),
          notes: _string(json['notes']),
          uploadedBy: _string(json['uploaded_by']),
          uploadedOn: _string(json['uploaded_on']),
          created: _string(json['created']),
          accessLevel: _string(json['access_level']),
          source: _string(json['source']),
          sourceLabel: _string(json['source_label']),
          readOnly: _bool(json['read_only']),
          versions: _list(json['versions'], DocumentVersion.fromJson),
          download: _optional(json['download'], DocumentDownload.fromJson));

  final String documentType,
      expiryState,
      notes,
      uploadedBy,
      uploadedOn,
      created,
      accessLevel,
      source,
      sourceLabel;

  /// A reference to a document of another module: never edited here.
  final bool readOnly;

  /// Replaced files, as the server lists them.
  final List<DocumentVersion> versions;

  /// Null when there is no file, or from an older server.
  final DocumentDownload? download;

  final String id,
      title,
      category,
      documentNumber,
      issueDate,
      expiryDate,
      status,
      filename;

  String get categoryLabel => documentCategoryLabel(category);
  String get statusLabel => switch (status) {
        'valid' => 'معتبر',
        'expiring' => 'رو به انقضا',
        'expired' => 'منقضی',
        'pending' => 'در انتظار تأیید',
        'no_expiry' => 'بدون تاریخ انقضا',
        _ => status,
      };
}

class DocumentVersion {
  const DocumentVersion(
      {this.id = '',
      this.filename = '',
      this.uploadedBy = '',
      this.uploadedOn = '',
      this.replacedOn = '',
      this.replacedBy = ''});

  factory DocumentVersion.fromJson(Map<String, dynamic> json) =>
      DocumentVersion(
          id: _string(json['id']),
          filename: _string(json['filename']),
          uploadedBy: _string(json['uploaded_by']),
          uploadedOn: _string(json['uploaded_on']),
          replacedOn: _string(json['replaced_on']),
          replacedBy: _string(json['replaced_by']));

  final String id, filename, uploadedBy, uploadedOn, replacedOn, replacedBy;
}

/// The server call that returns the file of a document row.
class DocumentDownload {
  const DocumentDownload({this.method = '', this.args = const {}});

  factory DocumentDownload.fromJson(Map<String, dynamic> json) =>
      DocumentDownload(
          method: _string(json['method']),
          args: Map<String, dynamic>.unmodifiable(_object(json['args'])));

  final String method;
  final Map<String, dynamic> args;
}

class HistoryEvent {
  const HistoryEvent(
      {this.kind = '',
      this.title = '',
      this.date = '',
      this.details = '',
      this.reference,
      this.by = '',
      this.changes = const []});

  factory HistoryEvent.fromJson(Map<String, dynamic> json) => HistoryEvent(
      kind: _string(json['kind']),
      title: _string(json['title']),
      date: _string(json['date']),
      details: _string(json['details']),
      reference: json['reference']?.toString(),
      by: _string(json['by']),
      changes: _list(json['changes'], HistoryChange.fromJson));

  final String kind, title, date, details, by;
  final String? reference;
  final List<HistoryChange> changes;
}

class HistoryChange {
  const HistoryChange(
      {this.field = '', this.label = '', this.oldValue = '', this.newValue = ''});

  factory HistoryChange.fromJson(Map<String, dynamic> json) => HistoryChange(
      field: _string(json['field']),
      label: _string(json['label']),
      oldValue: _string(json['old']),
      newValue: _string(json['new']));

  final String field, label, oldValue, newValue;
}

class AttendanceSummary {
  AttendanceSummary._(Map<String, dynamic> json)
      : fromDate = _string(json['from_date']),
        toDate = _string(json['to_date']),
        present = _int(json['present']),
        absent = _int(json['absent']),
        onLeave = _int(json['on_leave']),
        halfDay = _int(json['half_day']),
        lateEntries = _int(json['late_entries']),
        earlyExits = _int(json['early_exits']),
        lastCheckin = _optional(json['last_checkin'], CheckinSummary.fromJson);

  factory AttendanceSummary.fromJson(Map<String, dynamic> json) =>
      AttendanceSummary._(json);

  final String fromDate, toDate;
  final int present, absent, onLeave, halfDay, lateEntries, earlyExits;
  final CheckinSummary? lastCheckin;
}

class CheckinSummary {
  const CheckinSummary({this.time = '', this.logType = ''});

  factory CheckinSummary.fromJson(Map<String, dynamic> json) => CheckinSummary(
      time: _string(json['time']), logType: _string(json['log_type']));

  final String time, logType;
}

/// One page of `get_attendance`.
class AttendancePage {
  AttendancePage.fromJson(Map<String, dynamic> json)
      : state = _string(json['state']),
        fromDate = _string(json['from_date']),
        toDate = _string(json['to_date']),
        rows = _list(json['rows'], AttendanceDay.fromJson),
        company = _string(json['company']),
        workplace = _string(json['workplace']),
        defaultShift = _string(json['default_shift']),
        shifts = _list(json['shifts'], AttendanceShift.fromJson),
        manualReasons = _object(json['manual_reasons']).map((key, value) => MapEntry(key, _string(value))),
        total = _int(json['total']),
        workSummary = _object(json['work_summary']),
        requestWarnings = (json['request_warnings'] as List? ?? const [])
            .map((item) => Map<String, dynamic>.from(item as Map)).toList(),
        today = DateTime.tryParse(_string(json['today'])),
        person = _object(json['person']),
        canRequest = json['can_request'] as bool?,
        summary = json['summary'] is Map
            ? Map<String, int>.unmodifiable(_object(json['summary'])
                .map((key, value) => MapEntry(key, _int(value))))
            : null,
        overtimeState = _string(_object(json['overtime'])['state']);

  final String state, fromDate, toDate, overtimeState;
  final String company, workplace, defaultShift;
  final Map<String, String> manualReasons;
  final List<AttendanceShift> shifts;
  final List<AttendanceDay> rows;
  final int total;
  final Map<String, int>? summary;
  final Map<String, dynamic> workSummary, person;
  final List<Map<String, dynamic>> requestWarnings;
  final DateTime? today;
  final bool? canRequest;
}

class AttendanceShift {
  AttendanceShift.fromJson(Map<String, dynamic> json)
      : name = _string(json['shift']), location = _string(json['location']),
        fromDate = _string(json['from_date']), toDate = _string(json['to_date']);
  final String name, location, fromDate, toDate;
}

class AttendanceDay {
  AttendanceDay.fromJson(Map<String, dynamic> json)
      : date = _string(json['date']),
        work = Map<String, dynamic>.unmodifiable(json),
        statusLabel = _string(json['status_label']),
        inTime = _string(json['in_time']),
        outTime = _string(json['out_time']),
        workingHours = json['working_hours'] == null ? null : _double(json['working_hours']),
        lateEntry = _bool(json['late_entry']),
        earlyExit = _bool(json['early_exit']),
        checkins = _list(json['checkins'], AttendanceCheckin.fromJson);

  final String date, statusLabel, inTime, outTime;
  final double? workingHours;
  final bool lateEntry, earlyExit;
  final List<AttendanceCheckin> checkins;
  final Map<String, dynamic> work;
}

class AttendanceCheckin {
  const AttendanceCheckin({this.time = '', this.label = '', this.shift = '',
    this.source = '', this.actor = '', this.reason = '', this.notes = '', this.recordedAt = ''});

  factory AttendanceCheckin.fromJson(Map<String, dynamic> json) =>
      AttendanceCheckin(
          time: _string(json['time']),
          label: _string(json['log_type_label']), shift: _string(json['shift']),
          source: _string(json['source']), actor: _string(json['actor']),
          reason: _string(json['reason']), notes: _string(json['notes']),
          recordedAt: _string(json['recorded_at']));

  final String time, label;
  final String shift, source, actor, reason, notes, recordedAt;
}

class LeaveBalance {
  const LeaveBalance(
      {this.leaveType = '',
      this.totalLeaves = 0,
      this.leavesTaken = 0,
      this.leavesPendingApproval = 0,
      this.remainingLeaves = 0,
      this.expiredLeaves = 0});

  factory LeaveBalance.fromJson(Map<String, dynamic> json) => LeaveBalance(
      leaveType: _string(json['leave_type']),
      totalLeaves: _double(json['total_leaves']),
      leavesTaken: _double(json['leaves_taken']),
      leavesPendingApproval: _double(json['leaves_pending_approval']),
      remainingLeaves: _double(json['remaining_leaves']),
      expiredLeaves: _double(json['expired_leaves']));

  final String leaveType;
  final double totalLeaves,
      leavesTaken,
      leavesPendingApproval,
      remainingLeaves,
      expiredLeaves;
}

class ActivityItem {
  const ActivityItem(
      {this.date = '',
      this.title = '',
      this.details = '',
      this.by = '',
      this.kind = ''});

  factory ActivityItem.fromJson(Map<String, dynamic> json) => ActivityItem(
      date: _string(json['date']),
      title: _string(json['title']),
      details: _string(json['details']),
      by: _string(json['by']),
      kind: _string(json['kind']));

  final String date, title, details, by, kind;
}

class EmployeeHome {
  EmployeeHome._(Map<String, dynamic> json)
      : profileId = json['profile_id']?.toString(),
        employee = _string(json['employee_id'] ?? json['employee']),
        adminIdentity = _bool(json['admin_identity']),
        name = _string(json['name']),
        designation = _string(json['designation']),
        departmentName = _string(json['department_name']),
        company = _string(json['company']),
        photoRecord = json['photo_record']?.toString(),
        date = _string(json['date']),
        employmentLink = json['employment_link']?.toString(),
        pendingRequests = (json['pending_requests'] as num?)?.toInt(),
        attendanceToday = _object(json['attendance_today']),
        attendanceReviews = (json['attendance_reviews'] as List? ?? const [])
            .whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList(),
        workReportToday = json['work_report_today']?.toString(),
        notificationSummary = _object(json['notifications']),
        dailyLinks = _object(json['daily_links']),
        dayStart = DateTime.tryParse('${json['day_start'] ?? ''}'),
        dayEnd = DateTime.tryParse('${json['day_end'] ?? ''}'),
        staleSections = Set<String>.from(json['stale_sections'] as List? ?? const []),
        sectionErrors = (json['section_errors'] as List? ?? const [])
            .whereType<String>()
            .toSet(),
        counts = HomeCounts.fromJson(_object(json['counts'])),
        lastCheckin = _optional(json['last_checkin'], CheckinSummary.fromJson),
        announcements = _list(json['announcements'], Announcement.fromJson);

  factory EmployeeHome.fromJson(Map<String, dynamic> json) =>
      EmployeeHome._(json);

  final String? profileId, photoRecord;
  final String employee, name, designation, departmentName, company, date;
  final bool adminIdentity;
  final String? employmentLink, workReportToday;
  final int? pendingRequests;
  final Map<String, dynamic> attendanceToday, notificationSummary, dailyLinks;
  final List<Map<String, dynamic>> attendanceReviews;
  final Set<String> sectionErrors, staleSections;
  final DateTime? dayStart, dayEnd;
  final HomeCounts counts;
  final CheckinSummary? lastCheckin;
  final List<Announcement> announcements;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;
}

class HomeCounts {
  const HomeCounts(
      {this.openRequests = 0,
      this.openTasks = 0,
      this.unreadNotifications = 0,
      this.pendingLeaveApplications = 0,
      this.leaveRemaining = 0});

  factory HomeCounts.fromJson(Map<String, dynamic> json) => HomeCounts(
      openRequests: _int(json['open_requests']),
      openTasks: _int(json['open_tasks']),
      unreadNotifications: _int(json['unread_notifications']),
      pendingLeaveApplications: _int(json['pending_leave_applications']),
      leaveRemaining: _double(json['leave_remaining']));

  final int openRequests,
      openTasks,
      unreadNotifications,
      pendingLeaveApplications;
  final double leaveRemaining;
}

class Announcement {
  const Announcement(
      {this.name = '',
      this.title = '',
      this.summary = '',
      this.date = '',
      this.expiresOn = '', this.important = false, this.isRead = false});

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
      name: _string(json['name']),
      title: _string(json['title']),
      summary: _string(json['summary']),
      date: _string(json['date']),
      expiresOn: _string(json['expires_on']),
      important: json['important'] == true || json['important'] == 1,
      isRead: json['read'] == true || json['read'] == 1);

  final String name, title, summary, date, expiresOn;
  final bool important, isRead;
}

/// Offline, unreachable or missing-endpoint failures, where the older
/// personnel detail (cache, local profiles, demo) can stand in for the file.
bool canUseLegacyPersonnelFile(Object error) =>
    error is TimeoutException ||
    isRetryableOfflineFailure(error) ||
    (error is ApiException && error.statusCode == 404);

bool isLocalPersonnelId(String id) =>
    id.startsWith('LOCAL-') || id.startsWith('personnel-import-');

const _legacyBenefits = [
  'base_salary',
  'housing_allowance',
  'transport_allowance',
  'other_allowances',
  'deductions',
  'net_salary',
];

DateTime _addMonths(DateTime date, int months) {
  final month = date.month - 1 + months;
  final year = date.year + month ~/ 12;
  final lastDay = DateTime(year, month % 12 + 2, 0).day;
  return DateTime(year, month % 12 + 1, date.day.clamp(1, lastDay));
}

Map<String, int>? _legacyServiceLength(String joining, DateTime today) {
  final start = DateTime.tryParse(joining);
  if (start == null) return null;
  final end = DateTime(today.year, today.month, today.day);
  if (start.isAfter(end)) return null;
  var months = (end.year - start.year) * 12 + end.month - start.month;
  if (_addMonths(start, months).isAfter(end)) months--;
  final days = end.difference(_addMonths(start, months)).inDays;
  return {'years': months ~/ 12, 'months': months % 12, 'days': days};
}

/// Builds a personnel file from the older `get_personnel` detail payload.
PersonnelFile personnelFileFromLegacy(Map<String, dynamic> detail,
    {DateTime? today}) {
  final profile = _object(detail['profile']);
  String value(String key) => _string(profile[key]);
  final id = value('id');
  final code = value('employee_code');
  final status = _bool(profile['disabled']) ? 'Left' : 'Active';
  final service =
      _legacyServiceLength(value('date_of_joining'), today ?? DateTime.now());
  final records = [
    for (final row
        in detail['records'] is List ? detail['records'] as List : [])
      _object(row)
  ];
  final newest = [...records]..sort(
      (a, b) => _string(b['record_date']).compareTo(_string(a['record_date'])));
  final canEdit = _bool(detail['can_edit']);
  final legacy = {
    for (final key in _legacyBenefits)
      if (value(key).isNotEmpty) key: value(key)
  };
  return PersonnelFile.fromJson({
    'profile_id': id,
    'legacy_source': true,
    'detail': detail,
    'can_edit': canEdit,
    'revision': _string(detail['revision']),
    'header': {
      'name': value('display_name'),
      'employee_code': code.isEmpty || isLocalPersonnelId(code) ? null : code,
      'shared_person_code': profile['shared_person_code'],
      'designation': value('job_title'),
      'department': value('department'),
      'department_name': value('department'),
      'status': status,
      'photo_record': profile['photo_record'],
      'employment_type': value('employment_type'),
      'date_of_joining': value('date_of_joining'),
      'service_length': service,
    },
    'personal': {
      for (final key in [
        'national_id',
        'father_name',
        'birth_date',
        'employee_gender',
        'marital_status',
        'blood_group',
        'mobile',
        'phone',
        'email',
        'company_email',
        'address_line',
        'province',
        'city',
        'postal_code',
      ])
        key: value(key),
      'emergency': {
        'name': value('emergency_contact_name'),
        'phone': value('emergency_phone'),
        'relation': value('emergency_relation'),
      },
    },
    'organization': {
      'department': value('department'),
      'department_name': value('department'),
      'designation': value('job_title'),
      'branch': value('branch'),
      if (profile['reports_to'] != null && value('reports_to').isNotEmpty)
        'reports_to': profile['reports_to'] is Map
            ? profile['reports_to']
            : {
                'employee': value('reports_to'),
                'name': value('reports_to_name').isNotEmpty
                    ? value('reports_to_name')
                    : value('reports_to'),
              },
    },
    'employment': {
      'employment_type': value('employment_type'),
      'date_of_joining': value('date_of_joining'),
      'status': status,
      'service_length': service,
      'final_confirmation_date': value('final_confirmation_date'),
      'contract_end_date': value('contract_end_date'),
      'notice_number_of_days': int.tryParse(value('notice_number_of_days')),
    },
    'salary': {
      'visible': true,
      'state': 'unavailable',
      if (canEdit && legacy.isNotEmpty) 'legacy': legacy,
    },
    // The older payload cannot tell these apart, so none of them reads as zero.
    'cards': {
      'tenure': service == null
          ? {'state': 'not_recorded', 'reason': 'missing_start_date'}
          : {'state': 'ok', 'value': service},
      'contract_end': value('contract_end_date').isEmpty
          ? {'state': 'unavailable'}
          : {
              'state': 'ok',
              'end_date': value('contract_end_date'),
              'source': 'employee'
            },
      for (final name in [
        'leave',
        'attendance',
        'open_requests',
        'documents_followup',
        'activity'
      ])
        name: {'state': 'unavailable'},
    },
    'documents': [
      for (final row in records)
        if (row['kind'] == 'document')
          {
            'id': row['name'],
            'title': row['title'],
            'issue_date': row['record_date'],
            'status': 'no_expiry',
            'category': '',
          },
    ],
    'history': [
      for (final row in records)
        if (row['kind'] == 'history')
          {
            'kind': 'internal',
            'title': row['title'],
            'date': row['record_date']
          },
    ],
    'activity': [
      for (final row in newest.take(5))
        {'title': row['title'], 'date': row['record_date']},
    ],
  });
}
