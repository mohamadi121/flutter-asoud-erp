import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_details_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _People extends Fake implements PartyRepository, PartyIdentityReviewRepository {
  @override
  bool get supportsOnlineIdentityReview => true;
  String? source;
  PartyProfile row = const PartyProfile(
    id: 'target', company: 'دفتر مقصد', kind: PartyKind.individual,
    displayName: 'پرسنل آزمایشی', roles: {}, identityReviewRequired: true, canReviewIdentity: true,
  );

  @override
  Future<IdentityReviewOptions> identityReviewOptions(String company, String profile) async {
    expect(company, 'دفتر مقصد');
    expect(profile, 'target');
    return (canConfirm: false, sources: [(id: 'source', name: 'پرسنل آزمایشی', office: 'دفتر مبدأ')]);
  }

  @override
  Future<void> reviewIdentity(String profile, {String? source}) async {
    expect(profile, 'target');
    this.source = source;
    row = const PartyProfile(
      id: 'target', company: 'دفتر مقصد', kind: PartyKind.individual,
      displayName: 'پرسنل آزمایشی', roles: {},
      sharedPersonCode: 'ASOUD-PERSON-00000001', identityVerificationStatus: 'Verified',
    );
  }

  @override
  Future<List<PartyProfile>> list({String? company, PartyRole? role, String? search}) async => [row];
}

void main() {
  testWidgets('review uses the authorized source and refreshes the same record', (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final people = _People();
    await tester.pumpWidget(RepositoryProvider<PartyRepository>.value(
      value: people, child: MaterialApp(home: PartyDetailsPage(profile: people.row)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('نیازمند بررسی'), findsOneWidget);
    await tester.tap(find.byTooltip('بررسی هویت'));
    await tester.pumpAndSettle();
    expect(find.text('دفتر مبدأ'), findsOneWidget);
    await tester.tap(find.text('پیوند به هویت پرسنل آزمایشی'));
    await tester.pumpAndSettle();
    expect(people.source, 'source');
    expect(find.text('تأییدشده'), findsOneWidget);
    expect(find.byTooltip('بررسی هویت'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unauthorized account sees state but no review control', (tester) async {
    final people = _People()
      ..row = const PartyProfile(
        id: 'target', company: 'دفتر مقصد', kind: PartyKind.individual,
        displayName: 'پرسنل آزمایشی', roles: {},
        sharedPersonCode: 'ASOUD-PERSON-00000002', identityVerificationStatus: 'Pending',
      );
    await tester.pumpWidget(RepositoryProvider<PartyRepository>.value(
      value: people, child: MaterialApp(home: PartyDetailsPage(profile: people.row)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('در انتظار تأیید'), findsOneWidget);
    expect(find.byTooltip('بررسی هویت'), findsNothing);
  });
}
