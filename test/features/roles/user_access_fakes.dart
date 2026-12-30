import '../../helpers/authorized_test_client.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/dashboard/presentation/pages/settings_dashboard_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class UserAccessClient extends Fake implements FrappeApiClient {
  UserAccessClient({
    this.roles = const ['Administrator'],
    this.mode = 'ok',
    this.officePeople,
  });
  final List<String> roles;
  final List<Map<String, dynamic>>? officePeople;

  /// `ok`, `network` or `forbidden`: how `directory` fails.
  final String mode;
  final List<String> calls = [];
  Map<String, dynamic>? lastApply;

  @override
  bool get isAuthenticated => true;

  @override
  Stream<bool> get authenticationChanges => idleTestAuthenticationChanges();

  @override
  Future<FrappeUserContext> getCurrentUser() async => FrappeUserContext(
      userId: 'Administrator', fullName: 'Administrator', roles: roles, permissions: [if (roles.contains('Administrator')) 'site.admin']);

  @override
  Future<Map<String, dynamic>> callMethod(String method,
      {Map<String, dynamic>? data}) async {
    calls.add(method);
    if (method == 'asoud_erp.api.v1.access_profiles.list_profiles') {
      return _envelope({
        'profiles': [], 'catalog': [], 'secretariat_permissions': [],
        'catalog_layout': {'version': 0, 'modules': []}, 'examples': [],
      });
    }
    if (method == 'asoud_erp.api.v1.access_profiles.list_accounts') {
      return _envelope(officePeople ?? [
        {
          'name': 'EMP-TEST',
          'employee_name': 'کاربر نمونه',
          'designation': 'کارشناس',
          'department': 'منابع انسانی',
          'user_id': 'hr-manager@asoud-demo.local',
          'account_status': 'active',
        }
      ]);
    }
    if (method == 'asoud_erp.api.v1.access_profiles.get_account') {
      final person = (officePeople ?? const <Map<String, dynamic>>[]).where((p) => p['name'] == data?['employee']).firstOrNull;
      return _envelope({'employee': data?['employee'], 'title': person?['employee_name'] ?? '', 'user': person?['user_id'] ?? '', 'mobile': '', 'email': '', 'catalog': []});
    }
    throw StateError('Unexpected method: $method');
  }

  Map<String, dynamic> _envelope(Object? data) => {
        'message': {
          'ok': true,
          'meta': {'api_version': 'v1'},
          'data': data,
        },
      };
}

Widget userAccessApp(Widget child) =>
    MaterialApp(theme: AsoudTheme.light, home: child);

Widget userAccessSettings(FrappeApiClient client) => MaterialApp(
      theme: AsoudTheme.light,
      home: RepositoryProvider<FrappeApiClient>.value(
        value: client,
        child: const Directionality(
          textDirection: TextDirection.rtl,
          child: SettingsDashboardContent(company: 'شرکت نمونه آسود'),
        ),
      ),
    );
