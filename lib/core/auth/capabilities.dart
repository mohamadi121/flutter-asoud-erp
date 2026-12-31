import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../network/frappe_client.dart';

/// Native role the backend grants for «ایجاد دفتر کار» (independent of
/// managing an office). `login_state.capabilities.create_office` is the
/// authoritative flag; the role is the same fact as seen from `current_user`.
const createOfficeRole = 'ASOUD Office Creator';

/// Client-side presentation policy for authoritative ERPNext roles.
///
/// Server endpoints still enforce these permissions. This object only prevents
/// controls that the signed-in user cannot use from being rendered.
class Capabilities {
  const Capabilities._({
    this.canChangeFormStatus = false,
    this.canOpenSecretariat = false,
    this.canConfigureSecretariat = false,
    this.canReadParties = false,
    this.canCreatePersonnel = false,
    this.canIssueContracts = false,
    this.canIssueCertificates = false,
    this.canIssueIntroductions = false,
    this.canIssueHiringOrders = false,
    required this.canManageWorkflows,
    required this.canManageRequestTypes,
    required this.canManageForms,
    required this.canManageRoles,
    required this.canManageOrganization,
    required this.canManageDocumentTemplates,
    this.canManageContractTemplates = false,
    this.canManageHiringTemplates = false,
    this.canManageCertificateTemplates = false,
    this.canManageIntroductionTemplates = false,
    this.canManageSalaryTemplates = false,
    this.canReadSalarySettings = false,
    this.canIssueHrDocuments = false,
    this.canReadSalaryOrders = false,
    this.canIssueSalaryOrders = false,
    this.canApplySalaryOrders = false,
    this.canManageOfficeStructure = false,
    required this.canWritePersonnel,
    required this.canManageUserAccess,
    required this.canWriteHrRecords,
    required this.canWriteOwnHrRecords,
    required this.canSeeAccounting,
    required this.canReadChart,
    required this.canCreateChart,
    required this.canEditChart,
    required this.canDeleteChart,
    required this.canReadDetailGroups,
    required this.canManageDetailGroups,
    required this.canSeeReports,
    required this.canSeeSettingsAdmin,
    required this.canReadManagerViews,
    required this.canReadRoleCatalog,
    required this.canReadOrganization,
    required this.canCreateOffice,
  });

  factory Capabilities.fromRoles(
    Iterable<String> roles, {
    bool offlinePreview = false,
    Iterable<String> permissions = const [],
  }) {
    if (offlinePreview) return full;
    final names = roles.map((role) => role.trim()).toSet();
    final checked = permissions.contains('business.scope_checked');
    final system = permissions.contains('site.admin');
    final legacyManager = !checked && names.contains('System Manager');
    bool permits(String key, bool legacy) => checked ? permissions.contains(key) : legacy;
    final accountsManager = names.contains('Accounts Manager');
    final accountsUser = names.contains('Accounts User');
    final purchaseManager = names.contains('Purchase Manager');
    final hrManager = names.contains('HR Manager');
    final hrUser = names.contains('HR User');
    final configurationWriter = system || accountsManager || legacyManager;
    final legacyAccounts = configurationWriter || accountsUser;
    final hasOfficeAssignment = permissions.contains('business.assigned');
    final sharedMasters = system || !hasOfficeAssignment;
    final workflowDesign = permits('workflow.design', configurationWriter);
    final chartRead = permits('accounting.chart.read', legacyAccounts);
    final chartCreate = permits('accounting.chart.create', configurationWriter);
    final accessManagement = permissions.contains('access.scope_checked')
        ? permissions.contains('access.manage')
        : system || names.contains('ASOUD Role Assigner');

    final issuer = system || hrManager || hrUser;
    final contracts = permits('hr.contract.issue', issuer);
    final certificates = permits('hr.certificate.issue', issuer);
    final introductions = permits('hr.introduction.issue', issuer);
    final hiring = permits('hr.hiring.issue', issuer);
    return Capabilities._(
      canChangeFormStatus: permits('forms.lifecycle', system),
      canOpenSecretariat: permits('secretariat.open', system),
      canConfigureSecretariat: permits('secretariat.settings.open', system),
      canReadParties: permits('party.read', system || accountsManager || accountsUser),
      canCreatePersonnel: permits('hr.personnel.create', system),
      canIssueContracts: contracts,
      canIssueCertificates: certificates,
      canIssueIntroductions: introductions,
      canIssueHiringOrders: hiring,
      canManageWorkflows: workflowDesign,
      canManageRequestTypes: workflowDesign,
      canManageForms: permits('forms.design', system || accountsManager || purchaseManager || hrManager),
      canManageRoles: accessManagement,
      canManageOrganization: permits('organization.manage', system || hrManager),
      canManageDocumentTemplates: permits('documents.design', system || accountsManager || purchaseManager),
      canManageContractTemplates: permits('hr.contract.design', system || hrManager),
      canManageHiringTemplates: permits('hr.hiring.design', system || hrManager),
      canManageCertificateTemplates: permits('hr.certificate.design', system || hrManager),
      canManageIntroductionTemplates: permits('hr.introduction.design', system || hrManager),
      canManageSalaryTemplates: permissions.contains('salary.orders.design'),
      canReadSalarySettings: permissions.contains('salary.settings.read'),
      canIssueHrDocuments: contracts || certificates || introductions || hiring,
      canIssueSalaryOrders: permissions.contains('salary.orders.issue'),
      canApplySalaryOrders: permissions.contains('salary.orders.apply_financial'),
      canReadSalaryOrders: permissions.contains('salary.orders.view'),
      canManageOfficeStructure: permits('setup.structure', system || permissions.contains('setup.structure')),
      canWritePersonnel: permits('hr.personnel.edit', system),
      canManageUserAccess: accessManagement,
      canWriteHrRecords: permits('hr.personnel.edit', system),
      canWriteOwnHrRecords: system || names.contains('Employee'),
      canSeeAccounting: chartRead || chartCreate || permissions.contains('party.read') ||
          permissions.contains('reports.read') || (sharedMasters && legacyAccounts),
      canReadChart: chartRead,
      canCreateChart: chartCreate,
      canEditChart: permits('accounting.chart.edit', configurationWriter),
      canDeleteChart: permits('accounting.chart.delete', configurationWriter),
      canReadDetailGroups: sharedMasters && legacyAccounts,
      canManageDetailGroups: sharedMasters && configurationWriter,
      canSeeReports: permissions.contains('reports.scope_checked')
          ? permissions.contains('reports.read')
          : system || accountsManager || accountsUser,
      canSeeSettingsAdmin: permits('setup.structure', configurationWriter),
      canReadManagerViews: workflowDesign ||
          (!hasOfficeAssignment &&
              (system || accountsManager || accountsUser || hrManager)),
      canReadRoleCatalog: checked ? accessManagement : system || hrManager,
      canReadOrganization: permits('organization.read', system || hrManager || hrUser),
      // Creating an office is its own permission, not part of managing one.
      canCreateOffice: permissions.contains('access.scope_checked')
          ? permissions.contains('office.create')
          : system ||
          names.contains(createOfficeRole) ||
          permissions.contains('office.create'),
    );
  }

  static const full = Capabilities._(
    canChangeFormStatus: true,
    canOpenSecretariat: true,
    canConfigureSecretariat: true,
    canReadParties: true,
    canCreatePersonnel: true,
    canIssueContracts: true,
    canIssueCertificates: true,
    canIssueIntroductions: true,
    canIssueHiringOrders: true,
    canManageWorkflows: true,
    canManageRequestTypes: true,
    canManageForms: true,
    canManageRoles: true,
    canManageOrganization: true,
    canManageDocumentTemplates: true,
    canManageContractTemplates: true,
    canManageHiringTemplates: true,
    canManageCertificateTemplates: true,
    canManageIntroductionTemplates: true,
    canManageSalaryTemplates: true,
    canReadSalarySettings: true,
    canIssueHrDocuments: true,
    canIssueSalaryOrders: true,
    canApplySalaryOrders: true,
    canReadSalaryOrders: true,
    canManageOfficeStructure: true,
    canWritePersonnel: true,
    canManageUserAccess: true,
    canWriteHrRecords: true,
    canWriteOwnHrRecords: true,
    canSeeAccounting: true,
    canReadChart: true,
    canCreateChart: true,
    canEditChart: true,
    canDeleteChart: true,
    canReadDetailGroups: true,
    canManageDetailGroups: true,
    canSeeReports: true,
    canSeeSettingsAdmin: true,
    canReadManagerViews: true,
    canReadRoleCatalog: true,
    canReadOrganization: true,
    canCreateOffice: true,
  );

  static const none = Capabilities._(
    canManageWorkflows: false,
    canManageRequestTypes: false,
    canManageForms: false,
    canManageRoles: false,
    canManageOrganization: false,
    canManageDocumentTemplates: false,
    canManageContractTemplates: false,
    canManageHiringTemplates: false,
    canManageCertificateTemplates: false,
    canManageIntroductionTemplates: false,
    canManageSalaryTemplates: false,
    canWritePersonnel: false,
    canManageUserAccess: false,
    canWriteHrRecords: false,
    canWriteOwnHrRecords: false,
    canSeeAccounting: false,
    canReadChart: false,
    canCreateChart: false,
    canEditChart: false,
    canDeleteChart: false,
    canReadDetailGroups: false,
    canManageDetailGroups: false,
    canSeeReports: false,
    canSeeSettingsAdmin: false,
    canReadManagerViews: false,
    canReadRoleCatalog: false,
    canReadOrganization: false,
    canCreateOffice: false,
  );

  final bool canChangeFormStatus;
  final bool canOpenSecretariat;
  final bool canConfigureSecretariat;
  final bool canReadParties;
  final bool canCreatePersonnel;
  final bool canIssueContracts;
  final bool canIssueCertificates;
  final bool canIssueIntroductions;
  final bool canIssueHiringOrders;
  final bool canManageWorkflows;
  final bool canManageRequestTypes;
  final bool canManageForms;
  final bool canManageRoles;
  final bool canManageOrganization;
  final bool canManageDocumentTemplates;
  final bool canManageContractTemplates;
  final bool canManageHiringTemplates;
  final bool canManageCertificateTemplates;
  final bool canManageIntroductionTemplates;
  final bool canManageSalaryTemplates;
  final bool canReadSalarySettings;
  final bool canIssueHrDocuments;
  final bool canReadSalaryOrders;
  final bool canIssueSalaryOrders, canApplySalaryOrders;
  final bool canManageOfficeStructure;
  final bool canWritePersonnel;
  final bool canManageUserAccess;
  final bool canWriteHrRecords;
  final bool canWriteOwnHrRecords;
  final bool canSeeAccounting;
  final bool canReadChart;
  final bool canCreateChart;
  final bool canEditChart;
  final bool canDeleteChart;
  final bool canReadDetailGroups;
  final bool canManageDetailGroups;
  final bool canSeeReports;
  final bool canSeeSettingsAdmin;
  final bool canReadManagerViews;
  final bool canReadRoleCatalog;
  final bool canReadOrganization;
  final bool canCreateOffice;
}

Future<Capabilities> loadCapabilities(
  FrappeApiClient client, {
  bool offlinePreview = false,
  String? company,
}) async {
  if (!client.isAuthenticated) return offlinePreview ? Capabilities.full : Capabilities.none;
  final user = await (client is FrappeClient
      ? client.getCurrentUser(allowOffline: false) : client.getCurrentUser());
  if (company != null &&
      user.permissions.contains('business.scope_checked') &&
      user.permissionCompany != company) {
    return Capabilities.none;
  }
  return Capabilities.fromRoles(user.roles, permissions: user.permissions);
}

/// Resolves the capability policy from the ambient client.
///
/// Only a deliberately entered offline preview is fully visible without a
/// session. Missing client providers and profile failures otherwise fail closed.
Future<Capabilities> capabilitiesOf(
  BuildContext context, {
  bool offlinePreview = false,
  String? company,
}) async {
  try {
    return await loadCapabilities(context.read<FrappeApiClient>(),
        offlinePreview: offlinePreview, company: company);
  } on ProviderNotFoundException {
    return offlinePreview ? Capabilities.full : Capabilities.none;
  } catch (_) {
    return Capabilities.fromRoles(const []);
  }
}
