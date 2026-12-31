import 'package:asoud_erp/core/auth/capabilities.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asoud_erp/features/employee/domain/employee_mode.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:flutter/widgets.dart';

class _EmployeeClient extends Fake implements FrappeApiClient {
  _EmployeeClient({this.user = const FrappeUserContext(
      userId: 'employee-test', fullName: 'کارمند آزمون', roles: ['Employee'])});

  final FrappeUserContext user;

  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => user;
}

void main() {
  for (var bits = 0; bits < 16; bits++) {
    test('chart operation combination $bits does not imply read or other writes', () {
      const operations = ['read', 'create', 'edit', 'delete'];
      final caps = Capabilities.fromRoles(['Employee'], permissions: [
        'business.scope_checked', 'business.assigned',
        for (var index = 0; index < operations.length; index++)
          if ((bits & (1 << index)) != 0) 'accounting.chart.${operations[index]}',
      ]);
      final actual = [caps.canReadChart, caps.canCreateChart, caps.canEditChart, caps.canDeleteChart];
      for (var index = 0; index < operations.length; index++) {
        expect(actual[index], (bits & (1 << index)) != 0);
      }
    });
  }
  test('live office scope wins over a stale manager role', () {
    final caps = Capabilities.fromRoles(['System Manager', 'HR Manager'],
        permissions: ['business.scope_checked', 'access.scope_checked', 'business.assigned']);
    expect(caps.canManageWorkflows, isFalse);
    expect(caps.canReadManagerViews, isFalse);
    expect(caps.canManageRoles, isFalse);
    expect(caps.canManageForms, isFalse);
    expect(caps.canWritePersonnel, isFalse);
    expect(caps.canOpenSecretariat, isFalse);
    expect(caps.canReadChart, isFalse);
    expect(caps.canManageOfficeStructure, isFalse);
    expect(caps.canSeeSettingsAdmin, isFalse);
    expect(caps.canReadRoleCatalog, isFalse);
  });

  test('create-only chart permission opens operations for an employee', () {
    const user = FrappeUserContext(userId: 'staff', fullName: 'کارمند',
      roles: ['Employee'], employeeId: 'EMP-01', permissionCompany: 'A',
      permissions: ['business.scope_checked', 'business.assigned', 'accounting.chart.create']);
    expect(isEmployeeOnly(user), isFalse);
    final caps = Capabilities.fromRoles(user.roles, permissions: user.permissions);
    expect(caps.canSeeAccounting, isTrue);
    expect(caps.canReadChart, isFalse);
  });

  test('a delegated lookup does not enable writes or global masters', () {
    final caps = Capabilities.fromRoles(['Employee'],
        permissions: ['business.scope_checked', 'business.assigned', 'accounting.chart.read']);
    expect(caps.canSeeAccounting, isTrue);
    expect(caps.canReadChart, isTrue);
    expect(caps.canEditChart, isFalse);
    expect(caps.canDeleteChart, isFalse);
    expect(caps.canReadDetailGroups, isFalse);
  });

  test('office permission survives serialization and opens only the assigned area', () {
    const linked = FrappeUserContext(
      userId: 'staff', fullName: 'کارمند', roles: ['Employee'], employeeId: 'EMP-01',
      permissionCompany: 'A', permissions: [
        'business.scope_checked', 'business.assigned', 'secretariat.open',
      ],
    );
    final user = FrappeUserContext.fromJson(linked.toJson());
    expect(user.permissionCompany, 'A');
    expect(isEmployeeOnly(user), isFalse);
    final caps = Capabilities.fromRoles(user.roles, permissions: user.permissions);
    expect(caps.canOpenSecretariat, isTrue);
    expect(caps.canConfigureSecretariat, isFalse);
    expect(caps.canManageRoles, isFalse);
    expect(isEmployeeOnly(const FrappeUserContext(
      userId: 'other', fullName: 'کارمند', roles: ['Employee'], employeeId: 'EMP-02',
      permissions: ['business.scope_checked', 'correspondence.compose'],
    )), isTrue);
  });

  test('workflow design can be delegated independently of HR and accounts', () {
    final caps = Capabilities.fromRoles(['Employee'], permissions: [
      'business.scope_checked', 'business.assigned', 'workflow.design',
    ]);
    expect(caps.canReadManagerViews, isTrue);
    expect(caps.canManageWorkflows, isTrue);
    expect(caps.canSeeAccounting, isFalse);
    expect(caps.canWritePersonnel, isFalse);
  });

  test('office capabilities apply only to the company supplied by the server',
      () async {
    final client = _EmployeeClient(user: const FrappeUserContext(
      userId: 'staff', fullName: 'کارمند', roles: ['Employee'],
      permissionCompany: 'A', permissions: [
        'business.scope_checked', 'business.assigned', 'workflow.design',
        'reports.scope_checked', 'reports.read',
      ],
    ));
    final matching = await loadCapabilities(client, company: 'A');
    final different = await loadCapabilities(client, company: 'B');
    expect(matching.canReadManagerViews, isTrue);
    expect(matching.canSeeReports, isTrue);
    expect(different.canReadManagerViews, isFalse);
    expect(different.canSeeReports, isFalse);
  });

  testWidgets('missing provider denies access unless preview is deliberate',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (value) {
      context = value;
      return const SizedBox.shrink();
    }));
    expect((await capabilitiesOf(context)).canManageWorkflows, isFalse);
    expect((await capabilitiesOf(context, offlinePreview: true, company: 'A'))
        .canManageWorkflows, isTrue);
  });

  test('signed-in employee cannot gain writes through preview flag', () async {
    final caps = await loadCapabilities(_EmployeeClient(), offlinePreview: true);
    expect(caps.canManageWorkflows, isFalse);
    expect(caps.canWritePersonnel, isFalse);
  });

  test('salary capabilities follow server grants independently of role names', () {
    final hr = Capabilities.fromRoles(['HR Manager'], permissions: ['salary.orders.view', 'salary.orders.issue']);
    expect(hr.canIssueSalaryOrders, isTrue);
    expect(hr.canApplySalaryOrders, isFalse);
    final payroll = Capabilities.fromRoles(['Payroll Manager'], permissions: ['salary.orders.view', 'salary.orders.apply_financial']);
    expect(payroll.canReadSalaryOrders, isTrue);
    expect(payroll.canIssueSalaryOrders, isFalse);
    expect(payroll.canManageSalaryTemplates, isFalse);
    expect(payroll.canApplySalaryOrders, isTrue);
    expect(Capabilities.fromRoles(['Accounts User']).canApplySalaryOrders, isFalse);
    expect(Capabilities.fromRoles(['System Manager']).canReadSalarySettings, isFalse);
    expect(Capabilities.fromRoles([], permissions: ['salary.settings.read']).canReadSalarySettings, isTrue);
    expect(Capabilities.fromRoles([], permissions: ['salary.orders.apply_financial']).canApplySalaryOrders, isTrue);
  });

  test('office structure is independent of HR and office creation', () {
    expect(Capabilities.fromRoles(['System Manager']).canManageOfficeStructure, isFalse);
    expect(Capabilities.fromRoles([], permissions: ['site.admin']).canManageOfficeStructure, isTrue);
    expect(Capabilities.fromRoles([], permissions: ['site.admin', 'business.scope_checked']).canManageOfficeStructure, isFalse);
    expect(Capabilities.fromRoles([], permissions: ['site.admin', 'business.scope_checked', 'setup.structure']).canManageOfficeStructure, isTrue);
    for (final role in ['HR Manager', 'Accounts Manager', createOfficeRole, 'Employee']) {
      expect(Capabilities.fromRoles([role]).canManageOfficeStructure, isFalse);
    }
    expect(Capabilities.fromRoles([createOfficeRole]).canCreateOffice, isTrue);
  });
  group('Capabilities.fromRoles', () {
    test('server designated administrator receives administrator capabilities', () {
      final capabilities = Capabilities.fromRoles(const [
        'Administrator',
        'System Manager',
        'Accounts Manager',
        'HR Manager',
        'Employee',
      ], permissions: const ['site.admin']);

      expect(capabilities.canManageWorkflows, isTrue);
      expect(capabilities.canManageRequestTypes, isTrue);
      expect(capabilities.canManageRoles, isTrue);
      expect(capabilities.canManageOrganization, isTrue);
      expect(capabilities.canManageDocumentTemplates, isTrue);
      expect(capabilities.canWritePersonnel, isTrue);
      expect(capabilities.canManageUserAccess, isTrue);
      expect(capabilities.canWriteHrRecords, isTrue);
      expect(capabilities.canWriteOwnHrRecords, isTrue);
      expect(capabilities.canSeeAccounting, isTrue);
      expect(capabilities.canSeeSettingsAdmin, isTrue);
    });

    test('role labels alone do not designate a system administrator', () {
      final capabilities = Capabilities.fromRoles(const ['Administrator']);

      expect(capabilities.canManageWorkflows, isFalse);
      expect(capabilities.canManageRoles, isFalse);
      expect(capabilities.canWritePersonnel, isFalse);
      expect(capabilities.canWriteOwnHrRecords, isFalse);
      expect(capabilities.canSeeSettingsAdmin, isFalse);
      expect(capabilities.canReadRoleCatalog, isFalse);
      expect(capabilities.canReadOrganization, isFalse);
    });

    test(
        'HR Manager manages organization but cannot grant access or edit accounting',
        () {
      final capabilities =
          Capabilities.fromRoles(const ['HR Manager', 'Employee']);

      expect(capabilities.canManageWorkflows, isFalse);
      expect(capabilities.canManageRequestTypes, isFalse);
      expect(capabilities.canManageRoles, isFalse);
      expect(capabilities.canManageOrganization, isTrue);
      expect(capabilities.canManageDocumentTemplates, isFalse);
      expect(capabilities.canWritePersonnel, isFalse);
      expect(capabilities.canManageUserAccess, isFalse);
      expect(capabilities.canWriteHrRecords, isFalse);
      // HR Manager who is also an employee may write their own records.
      expect(capabilities.canWriteOwnHrRecords, isTrue);
      expect(capabilities.canSeeAccounting, isFalse);
      expect(capabilities.canSeeSettingsAdmin, isFalse);
      expect(capabilities.canReadManagerViews, isTrue);
      expect(capabilities.canReadRoleCatalog, isTrue);
      expect(capabilities.canReadOrganization, isTrue);
    });

    test('Employee-only demo roles receive no manager capability', () {
      final capabilities = Capabilities.fromRoles(const ['Employee']);

      expect(capabilities.canManageWorkflows, isFalse);
      expect(capabilities.canManageRequestTypes, isFalse);
      expect(capabilities.canManageRoles, isFalse);
      expect(capabilities.canManageOrganization, isFalse);
      expect(capabilities.canManageDocumentTemplates, isFalse);
      expect(capabilities.canWritePersonnel, isFalse);
      expect(capabilities.canManageUserAccess, isFalse);
      expect(capabilities.canWriteHrRecords, isFalse);
      expect(capabilities.canWriteOwnHrRecords, isTrue);
      expect(capabilities.canSeeAccounting, isFalse);
      expect(capabilities.canSeeSettingsAdmin, isFalse);
      expect(capabilities.canReadManagerViews, isFalse);
      expect(capabilities.canReadRoleCatalog, isFalse);
      expect(capabilities.canReadOrganization, isFalse);
    });

    test('a non-employee manager cannot write even their own HR records', () {
      final capabilities = Capabilities.fromRoles(const ['Accounts Manager']);

      expect(capabilities.canSeeAccounting, isTrue);
      expect(capabilities.canWriteHrRecords, isFalse);
      expect(capabilities.canWriteOwnHrRecords, isFalse);
    });

    test('offline preview keeps every capability visible', () {
      final capabilities = Capabilities.fromRoles(
        const ['Employee'],
        offlinePreview: true,
      );

      expect(capabilities.canManageRoles, isTrue);
      expect(capabilities.canWritePersonnel, isTrue);
      expect(capabilities.canWriteOwnHrRecords, isTrue);
      expect(capabilities.canWriteHrRecords, isTrue);
    });
  });
}
