import 'dart:async';

import '../../../core/network/api_exception.dart';
import '../../../core/offline/offline_failure.dart';
import '../../../core/utils/jalali_date.dart';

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
  return {
    'profile': {
      ...personal,
      'id': json['profile_id'],
      'display_name': header['name'],
      'company': header['company'],
      'department_label':
          organization['department_name'] ?? header['department_name'],
      'job_title_label': header['designation_label'] ?? header['designation'],
      'employment_type': header['employment_type'],
      'date_of_joining': header['date_of_joining'],
      'employee_status': header['status'],
      'shared_person_code': header['shared_person_code'],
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

class PersonnelFile {
  PersonnelFile._(Map<String, dynamic> json)
      : raw = Map<String, dynamic>.unmodifiable(json),
        financialHidden = false,
        profileId = _string(json['profile_id']),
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
        activity = _list(json['activity'], ActivityItem.fromJson);

  factory PersonnelFile.fromJson(Map<String, dynamic> json) =>
      PersonnelFile._(json);

  PersonnelFile._filtered(this.raw,
      {required this.documents,
      required this.documentFollowupCount,
      required Map<String, dynamic> detail,
      required Map<String, dynamic> displayDetail})
      : financialHidden = true,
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

  /// The payload this file was parsed from; [hideFinancialDocuments] rebuilds
  /// it with the own-view rules applied.
  final Map<String, dynamic> raw;

  /// True in the own view, where «مالی» documents are removed.
  final bool financialHidden;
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
        linked = _bool(json['linked']);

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
        reportsTo = _optional(json['reports_to'], ManagerSummary.fromJson);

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
        defaultShift = _string(json['default_shift']);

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
        docstatus = _int(json['docstatus']),
        state = _string(json['state']),
        daysRemaining = json['days_remaining'] == null
            ? null
            : _int(json['days_remaining']),
        terms = _string(json['terms']),
        file = _optional(json['file'], AttachmentRef.fromJson);

  factory ContractSummary.fromJson(Map<String, dynamic> json) =>
      ContractSummary._(json);

  final String name, startDate, endDate, status, signedOn, state, terms;
  final String number, registeredOn, renewedFrom, renewalStatus, addendumOf;
  final bool canRenew;
  final bool isSigned;
  final int docstatus;
  final int? daysRemaining;
  final AttachmentRef? file;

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
}

class SalaryAssignment {
  const SalaryAssignment(
      {this.name = '',
      this.salaryStructure = '',
      this.fromDate = '',
      this.base = 0,
      this.variable = 0,
      this.currency = ''});

  factory SalaryAssignment.fromJson(Map<String, dynamic> json) =>
      SalaryAssignment(
          name: _string(json['name']),
          salaryStructure: _string(json['salary_structure']),
          fromDate: _string(json['from_date']),
          base: _double(json['base']),
          variable: _double(json['variable']),
          currency: _string(json['currency']));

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
  'Employment',
  'Medical',
  'Financial',
  'Other',
];

String documentCategoryLabel(String key) => switch (key) {
      'Identity' => 'هویتی',
      'Education' => 'تحصیلی',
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
      this.filename = ''});

  factory PersonnelDocument.fromJson(Map<String, dynamic> json) =>
      PersonnelDocument(
          id: _string(json['id']),
          title: _string(json['title']),
          category: _string(json['category']),
          documentNumber: _string(json['document_number']),
          issueDate: _string(json['issue_date']),
          expiryDate: _string(json['expiry_date']),
          status: _string(json['status']),
          filename: _string(json['filename']));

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

class HistoryEvent {
  const HistoryEvent(
      {this.kind = '',
      this.title = '',
      this.date = '',
      this.details = '',
      this.reference});

  factory HistoryEvent.fromJson(Map<String, dynamic> json) => HistoryEvent(
      kind: _string(json['kind']),
      title: _string(json['title']),
      date: _string(json['date']),
      details: _string(json['details']),
      reference: json['reference']?.toString());

  final String kind, title, date, details;
  final String? reference;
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
        employee = _string(json['employee']),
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
        workReportToday = json['work_report_today']?.toString(),
        notificationSummary = _object(json['notifications']),
        dailyLinks = _object(json['daily_links']),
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
  final Set<String> sectionErrors;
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
      this.expiresOn = ''});

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
      name: _string(json['name']),
      title: _string(json['title']),
      summary: _string(json['summary']),
      date: _string(json['date']),
      expiresOn: _string(json['expires_on']));

  final String name, title, summary, date, expiresOn;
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
      if (canEdit && legacy.isNotEmpty) 'legacy': legacy,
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
