import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

/// An idle session stream whose cancellation completes inside the test zone.
Stream<bool> idleTestAuthenticationChanges() => Stream<bool>.multi((controller) {
      controller.onCancel = () async {};
    }, isBroadcast: true);

/// Explicitly signed-in administrator fixture for tests of authorized edits.
/// Unexpected endpoints still fail; no fabricated success or network access.
class AuthorizedTestClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Stream<bool> get authenticationChanges => idleTestAuthenticationChanges();

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
        userId: 'test-admin',
        fullName: 'مدیر آزمون',
        roles: ['System Manager'],
        permissions: [
          'access.scope_checked',
          'site.admin',
          'access.manage',
          'office.create',
        ],
      );

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    // Tests using the old personnel repository model an older server.
    if (method == 'asoud_erp.api.v1.personnel_file.get_personnel_file') {
      throw const ApiException(
        kind: ApiFailureKind.protocol,
        message: 'Test fixture exposes the legacy personnel API',
        statusCode: 404,
      );
    }
    throw StateError('Unexpected fixture endpoint: $method');
  }
}

Widget withAuthorizedTestUser(Widget child, {FrappeApiClient? client}) =>
    RepositoryProvider<FrappeApiClient>.value(
      value: client ?? AuthorizedTestClient(),
      child: child,
    );
