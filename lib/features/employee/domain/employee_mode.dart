import '../../../core/network/frappe_client.dart';

/// Roles that keep the office dashboard instead of the employee panel.
const managerRoles = {
  'System Manager',
  'Administrator',
  'Accounts Manager',
  'Accounts User',
  'HR Manager',
  'HR User',
  'Sales Manager',
  'Purchase Manager',
  'Stock Manager',
};

/// A user linked to an Employee without any management role sees their own panel.
bool isEmployeeOnly(FrappeUserContext user) =>
    user.employeeId != null &&
    !user.roles.any(managerRoles.contains) &&
    !user.permissions.any((key) => const {
      'site.admin', 'access.manage', 'accounting.chart.read', 'accounting.chart.create', 'secretariat.open', 'forms.design',
      'workflow.design', 'documents.design', 'calendar.holidays', 'party.read', 'organization.read', 'reports.read',
      'hr.personnel.view', 'hr.contract.issue', 'hr.hiring.issue',
      'hr.introduction.issue', 'hr.certificate.issue', 'salary.settings.read',
      'salary.orders.issue', 'salary.orders.view', 'hr.office.open',
    }.contains(key));
