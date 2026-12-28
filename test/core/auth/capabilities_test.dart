import 'package:asoud_erp/core/auth/capabilities.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:flutter/widgets.dart';

class _EmployeeClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
      userId: 'employee-test', fullName: 'کارمند آزمون', roles: ['Employee']);
}

void main() {
  testWidgets('missing provider denies access unless preview is deliberate',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (value) {
      context = value;
      return const SizedBox.shrink();
    }));
    expect((await capabilitiesOf(context)).canManageWorkflows, isFalse);
    expect((await capabilitiesOf(context, offlinePreview: true)).canManageWorkflows, isTrue);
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
    expect(Capabilities.fromRoles(['System Manager']).canManageOfficeStructure, isTrue);
    for (final role in ['HR Manager', 'Accounts Manager', createOfficeRole, 'Employee']) {
      expect(Capabilities.fromRoles([role]).canManageOfficeStructure, isFalse);
    }
    expect(Capabilities.fromRoles([createOfficeRole]).canCreateOffice, isTrue);
  });
  group('Capabilities.fromRoles', () {
    test('Administrator identity receives all capabilities', () {
      final capabilities = Capabilities.fromRoles(const [
        'Administrator',
        'System Manager',
        'Accounts Manager',
        'HR Manager',
        'Employee',
      ]);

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

    test('the server Administrator role alone grants every capability', () {
      final capabilities = Capabilities.fromRoles(const ['Administrator']);

      expect(capabilities.canManageWorkflows, isTrue);
      expect(capabilities.canManageRoles, isTrue);
      expect(capabilities.canWritePersonnel, isTrue);
      expect(capabilities.canWriteOwnHrRecords, isTrue);
      expect(capabilities.canSeeSettingsAdmin, isTrue);
      expect(capabilities.canReadRoleCatalog, isTrue);
      expect(capabilities.canReadOrganization, isTrue);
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
