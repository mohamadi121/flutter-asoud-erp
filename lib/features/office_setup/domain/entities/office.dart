import 'package:equatable/equatable.dart';

enum OfficeType { personal, legal }

class Office extends Equatable {
  const Office({
    required this.name,
    String? companyId,
    required this.type,
    required this.fiscalYearStart,
    this.nationalId,
    this.economicCode,
    this.generateDetailCode = true,
    this.ownerFullName,
    this.registrationNumber,
    this.activityType,
    this.companyType,
    this.parentOffice,
    this.parentCompany,
    this.isGroup = false,
    this.branches = const [],
    this.canCreateBranch = false,
    this.codingPolicy = const {},
    this.structure = 'independent',
    this.workplaceSettings = const {},
    this.structureChanges = const {},
    this.phone,
    this.landline,
    this.email,
    this.website,
    this.province,
    this.city,
    this.address,
    this.postalCode,
    this.fiscalYear,
    this.chartTemplate,
    this.description,
    this.lastSyncedAt,
    this.setupComplete = false,
    this.officeSaved,
    this.accountingSaved,
    this.rolesSaved,
  }) : _companyId = companyId;

  final String name;
  final String? _companyId;
  String get companyId => _companyId ?? name;
  final OfficeType type;
  final DateTime fiscalYearStart;
  final String? nationalId;
  final String? economicCode;
  final bool generateDetailCode;
  final String? ownerFullName;
  final String? registrationNumber;
  final String? activityType;
  final String? companyType;
  final String? parentOffice, parentCompany;
  final bool isGroup, canCreateBranch;
  final List<String> branches;
  final Map<String, dynamic> codingPolicy;
  final String structure;
  final Map<String, dynamic> workplaceSettings;
  final Map<String, dynamic> structureChanges;
  final String? phone, email, website, province, city, address, postalCode;
  final String? landline;
  final String? fiscalYear, chartTemplate, description;
  final DateTime? lastSyncedAt;
  final bool setupComplete;
  final bool? officeSaved;
  final bool? accountingSaved;
  final bool? rolesSaved;

  int get savedStepCount {
    if (officeSaved != null || accountingSaved != null || rolesSaved != null) {
      return (officeSaved == true ? 1 : 0) +
          (accountingSaved == true ? 1 : 0) +
          (rolesSaved == true ? 1 : 0);
    }
    return setupComplete ? 3 : 0;
  }

  @override
  List<Object?> get props => [
        name,
        companyId,
        type,
        fiscalYearStart,
        nationalId,
        economicCode,
        generateDetailCode,
        ownerFullName,
        registrationNumber,
        activityType,
        companyType,
        parentOffice, parentCompany, isGroup, branches, canCreateBranch, codingPolicy,
        structure, workplaceSettings, structureChanges,
        phone,
        landline,
        email,
        website,
        province,
        city,
        address,
        postalCode,
        fiscalYear,
        chartTemplate,
        description,
        lastSyncedAt,
        setupComplete,
        officeSaved,
        accountingSaved,
        rolesSaved,
      ];
}
