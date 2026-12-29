import 'package:equatable/equatable.dart';

enum PartyKind { individual, organization }

enum PartyRole { customer, supplier, employee, shareholder, other }

enum PersonIdentityStatus {
  verified('تأییدشده'),
  pending('در انتظار تأیید'),
  review('نیازمند بررسی'),
  missing('ثبت نشده');

  const PersonIdentityStatus(this.label);
  final String label;
}

class PartyProfile extends Equatable {
  const PartyProfile({
    this.id,
    this.allowedActions = const {},
    this.company,
    required this.kind,
    required this.displayName,
    this.firstName,
    this.lastName,
    required this.roles,
    this.nationalId,
    this.nationality,
    this.residenceCountry,
    this.foreignIdentifier,
    this.mobile,
    this.phone,
    this.email,
    this.website,
    this.province,
    this.city,
    this.address,
    this.postalCode,
    this.bankName,
    this.iban,
    this.accountNumber,
    this.birthDate,
    this.employeeGender,
    this.dateOfJoining,
    this.fatherName,
    this.birthCertificateNumber,
    this.birthCertificateIssuePlace,
    this.employmentType,
    this.jobTitle,
    this.department,
    this.description,
    this.aliasName,
    this.managerName,
    this.registrationNumber,
    this.economicCode,
    this.foundingDate,
    this.secondaryPhone,
    this.creditLimit,
    this.openingBalance,
    this.balanceType,
    this.cardNumber,
    this.accountHolder,
    this.region,
    this.neighborhood,
    this.plaque,
    this.unit,
    this.latitude,
    this.longitude,
    this.employeeRoles = const {},
    this.detailGroups = const {},
    this.floatingDetails = const [],
    this.disabled = false,
    this.pendingSync = false,
    this.identityRequestId,
    this.sharedPersonCode,
    this.manualPersonCode,
    this.codeReviewRequired = false,
    this.identityReviewRequired = false,
    this.identityVerificationStatus,
    this.canReviewIdentity = false,
    this.positionCode,
    this.positionLabel,
    this.employee,
    this.personId,
    this.userId,
    this.branchId,
    this.personnelNumber,
    this.revision,
    this.operationalRoles,
    this.operationalRolesChanged = false,
    this.bankChanged,
    this.bankUnavailable = false,
    this.bankHidden = false,
    this.ignoredFields = const [],
  });

  final Map<String, bool> allowedActions;

  /// The linked Employee; its HR data is edited in the personnel file only.
  final String? employee;
  final String? personId, userId, branchId, personnelNumber;
  String? get employeeId => employee;
  String? get profileId => id;
  String? get companyId => company;

  /// `profile_revision` of the row these values were read from.
  final String? revision;
  final Set<String>? operationalRoles;

  /// Request metadata. `bankChanged`: false leaves the stored bank data alone,
  /// true sends it (online only), null sends the values as they are.
  final bool operationalRolesChanged;
  final bool? bankChanged;

  /// True for a row read from the device, which never holds bank numbers.
  final bool bankUnavailable;

  /// The server left the bank data out: this account may not see it.
  final bool bankHidden;

  /// Keys the server did not apply in the last save.
  final List<String> ignoredFields;

  /// Local save result metadata; never sent to the server.
  final bool pendingSync;
  final String? identityRequestId, sharedPersonCode, manualPersonCode;
  final String? positionCode, positionLabel;
  final bool identityReviewRequired, codeReviewRequired;
  final String? identityVerificationStatus;
  final bool canReviewIdentity;
  /// True when everything shown is equal; the save stamp may differ.
  bool sameData(PartyProfile other) => _Snapshot(data) == _Snapshot(other.data);

  PersonIdentityStatus get identityStatus {
    if (identityReviewRequired) return PersonIdentityStatus.review;
    return switch (identityVerificationStatus) {
      'Verified' => PersonIdentityStatus.verified,
      'Pending' => PersonIdentityStatus.pending,
      _ => PersonIdentityStatus.missing,
    };
  }
  final String? id, company;
  final PartyKind kind;
  final String displayName;
  final String? firstName, lastName;
  final Set<PartyRole> roles;
  final String? nationalId, mobile, phone, email, website;
  final String? nationality, residenceCountry, foreignIdentifier;
  final String? province, city, address, postalCode;
  final String? bankName, iban, accountNumber;
  final String? birthDate, employeeGender, dateOfJoining;
  final String? fatherName, birthCertificateNumber;
  final String? birthCertificateIssuePlace;
  final String? employmentType, jobTitle, department, description;
  final String? aliasName, managerName, registrationNumber, economicCode;
  final String? foundingDate, secondaryPhone;
  final double? creditLimit, openingBalance, latitude, longitude;
  final String? balanceType, cardNumber, accountHolder;
  final String? region, neighborhood, plaque, unit;
  final Set<String> employeeRoles;
  final Set<String> detailGroups;
  final List<FloatingDetail> floatingDetails;
  final bool disabled;

  @override
  List<Object?> get props => [
        allowedActions,...data, revision];

  /// Everything shown to the user, without the save stamp.
  List<Object?> get data => [
        nationality, residenceCountry, foreignIdentifier,
        employee,
        personId,
        userId,
        branchId,
        personnelNumber,
        operationalRoles,
        bankUnavailable,
        bankHidden,
        id,
        pendingSync,
        identityRequestId,
        sharedPersonCode,
        positionCode,
        positionLabel,
        codeReviewRequired,
        identityReviewRequired,
        identityVerificationStatus,
        canReviewIdentity,
        company,
        kind,
        displayName,
        firstName,
        lastName,
        roles,
        nationalId,
        mobile,
        phone,
        email,
        website,
        province,
        city,
        address,
        postalCode,
        bankName,
        iban,
        accountNumber,
        birthDate,
        employeeGender,
        dateOfJoining,
        fatherName,
        birthCertificateNumber,
        birthCertificateIssuePlace,
        employmentType,
        jobTitle,
        department,
        description,
        aliasName,
        managerName,
        registrationNumber,
        economicCode,
        foundingDate,
        secondaryPhone,
        creditLimit,
        openingBalance,
        balanceType,
        cardNumber,
        accountHolder,
        region,
        neighborhood,
        plaque,
        unit,
        latitude,
        longitude,
        employeeRoles,
        detailGroups,
        floatingDetails,
        disabled,
      ];
}

class _Snapshot extends Equatable {
  const _Snapshot(this.props);
  @override
  final List<Object?> props;
}

class FloatingDetail extends Equatable {
  const FloatingDetail({
    required this.id,
    required this.code,
    required this.title,
    required this.type,
    required this.groupId,
    this.groupTitle,
    this.linkedDocument,
    this.linkedDoctype,
  });
  final String id, code, title, type, groupId;
  final String? groupTitle;
  final String? linkedDocument, linkedDoctype;
  @override
  List<Object?> get props =>
      [id, code, title, type, groupId, groupTitle, linkedDocument, linkedDoctype];
}
