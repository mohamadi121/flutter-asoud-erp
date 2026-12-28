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
    final system =
        permissions.contains('site.admin') || names.contains('System Manager') || names.contains('Administrator');
    final accountsManager = names.contains('Accounts Manager');
    final accountsUser = names.contains('Accounts User');
    final purchaseManager = names.contains('Purchase Manager');
    final hrManager = names.contains('HR Manager');
    final hrUser = names.contains('HR User');
    final configurationWriter = system || accountsManager;
    final accessManagement = permissions.contains('access.scope_checked')
        ? permissions.contains('access.manage')
        : names.contains('Administrator') || names.contains('ASOUD Role Assigner');

    return Capabilities._(
      canManageWorkflows: configurationWriter,
      canManageRequestTypes: configurationWriter,
      canManageForms: system || accountsManager || purchaseManager || hrManager,
      canManageRoles: accessManagement,
      canManageOrganization: system || hrManager,
      canManageDocumentTemplates: system || accountsManager || purchaseManager,
      canManageContractTemplates: system || hrManager,
      canManageHiringTemplates: system || hrManager,
      canManageCertificateTemplates: system || hrManager,
      canManageIntroductionTemplates: system || hrManager,
      canManageSalaryTemplates: permissions.contains('salary.orders.design'),
      canReadSalarySettings: permissions.contains('salary.settings.read'),
      canIssueHrDocuments: system || hrManager || hrUser,
      canIssueSalaryOrders: permissions.contains('salary.orders.issue'),
      canApplySalaryOrders: permissions.contains('salary.orders.apply_financial'),
      canReadSalaryOrders: permissions.contains('salary.orders.view'),
      canManageOfficeStructure: system,
      canWritePersonnel: system,
      canManageUserAccess: accessManagement,
      canWriteHrRecords: system,
      canWriteOwnHrRecords: system || names.contains('Employee'),
      canSeeAccounting: system || accountsManager || accountsUser,
      canSeeReports: permissions.contains('reports.scope_checked')
          ? permissions.contains('reports.read')
          : system || accountsManager || accountsUser,
      canSeeSettingsAdmin: configurationWriter,
      canReadManagerViews:
          system || accountsManager || accountsUser || hrManager,
      canReadRoleCatalog: system || hrManager,
      canReadOrganization: system || hrManager || hrUser,
      // Creating an office is its own permission, not part of managing one.
      canCreateOffice: permissions.contains('access.scope_checked')
          ? permissions.contains('office.create')
          : system ||
          names.contains(createOfficeRole) ||
          permissions.contains('office.create'),
    );
  }

  static const full = Capabilities._(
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
    canSeeReports: false,
    canSeeSettingsAdmin: false,
    canReadManagerViews: false,
    canReadRoleCatalog: false,
    canReadOrganization: false,
    canCreateOffice: false,
  );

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
}) async {
  if (!client.isAuthenticated) return offlinePreview ? Capabilities.full : Capabilities.none;
  final user = await client.getCurrentUser();
  return Capabilities.fromRoles(user.roles, permissions: user.permissions);
}

/// Resolves the capability policy from the ambient client.
///
/// Only a deliberately entered offline preview is fully visible without a
/// session. Missing client providers and profile failures otherwise fail closed.
Future<Capabilities> capabilitiesOf(
  BuildContext context, {
  bool offlinePreview = false,
}) async {
  try {
    return await loadCapabilities(context.read<FrappeApiClient>(),
        offlinePreview: offlinePreview);
  } on ProviderNotFoundException {
    return offlinePreview ? Capabilities.full : Capabilities.none;
  } catch (_) {
    return Capabilities.fromRoles(const []);
  }
}
