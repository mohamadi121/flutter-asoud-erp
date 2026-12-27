import 'package:asoud_erp/core/auth/capabilities.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/features/roles/presentation/access_profiles_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../ui/office_access_profiles_test.dart' show Repo, app;

class _Failure extends Repo {
  _Failure(this.kind);
  final ApiFailureKind kind;
  @override
  Future<dynamic> call(String method, Map<String, dynamic> args) async =>
    throw ApiException(kind: kind, message: 'دسترسی به این دفتر مجاز نیست.');
}
void main() {
  test('native manager cannot infer site creation after authoritative scope response', () {
    expect(Capabilities.fromRoles(['System Manager'],
      permissions: ['access.scope_checked']).canCreateOffice, isFalse);
    expect(Capabilities.fromRoles(['System Manager'],
      permissions: ['access.scope_checked', 'site.admin', 'office.create']).canCreateOffice, isTrue);
  });
  for (final roles in [<String>['HR Manager'], ['Employee'], ['System Manager']]) {
    test('$roles cannot manage access through global role presentation', () {
      expect(Capabilities.fromRoles(roles).canManageUserAccess, isFalse);
      expect(Capabilities.fromRoles(roles).canManageRoles, isFalse);
    });
  }
  test('server company scope overrides stale local delegation', () {
    expect(Capabilities.fromRoles(['ASOUD Role Assigner'],
      permissions: ['access.scope_checked']).canManageUserAccess, isFalse);
    expect(Capabilities.fromRoles(['Employee'],
      permissions: ['access.scope_checked', 'access.manage']).canManageUserAccess, isTrue);
  });
  for (final width in [320.0, 390.0, 430.0]) {
    for (final kind in [ApiFailureKind.forbidden, ApiFailureKind.network]) {
      testWidgets('$kind never exposes writes at $width', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(AccessProfilesPage(company: 'A', repository: _Failure(kind))));
        await tester.pumpAndSettle();
        expect(find.text('پروفایل جدید'), findsNothing);
        expect(find.text('ورود پروفایل‌ها از اکسل'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
