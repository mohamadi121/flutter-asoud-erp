import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_record_store.dart';

class _Client extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;
  @override
  Future<dynamic> callAsoudMethod(String method,
          {Map<String, dynamic>? data}) async =>
      {
        'gender': ['Female', 'Male']
      };
}

class _People extends Fake implements PartyRepository {
  _People({this.existing = const [], this.review = false});
  final List<PartyProfile> existing;
  final bool review;
  final saved = <PartyProfile>[];

  @override
  Future<List<PartyProfile>> list(
          {String? company, PartyRole? role, String? search}) async =>
      existing;

  @override
  Future<PartyProfile> save(PartyProfile profile,
      {PartyRole? primaryRole, Set<String> detailGroups = const {}}) async {
    saved.add(profile);
    return PartyProfile(
        id: 'PARTY-9',
        company: profile.company,
        kind: profile.kind,
        displayName: profile.displayName,
        roles: profile.roles,
        identityReviewRequired: review);
  }
}

Future<void> _open(WidgetTester tester, _People people,
    {double width = 390, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(RepositoryProvider<PartyRepository>.value(
      value: people,
      child: MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: Directionality(
                  textDirection: TextDirection.rtl, child: child!)),
          home: PersonnelCreatePage(
              company: 'office',
              repository: PersonnelRepository(_Client(),
                  local: FakeLocalRecordStore())))));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _input(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
    matching: find.byType(TextFormField));

void main() {
  testWidgets('a new person is saved as personnel and identity review is told',
      (tester) async {
    final people = _People(review: true);
    await _open(tester, people);
    await tester.enterText(_input('نام'), 'سارا');
    await tester.enterText(_input('نام خانوادگی'), 'نمونه');
    await tester.enterText(_input('موبایل'), '۰۹۱۲۳۴۵۶۷۸۹');
    await _tap(tester, find.text('ذخیره'));
    expect(find.textContaining('بررسی هویت'), findsOneWidget);
    final person = people.saved.single;
    expect(person.roles, {PartyRole.employee});
    expect(person.mobile, '09123456789');
    expect(person.identityRequestId, isNotEmpty);
  });

  testWidgets('a name is required before anything is written', (tester) async {
    final people = _People();
    await _open(tester, people);
    await _tap(tester, find.text('ذخیره'));
    expect(people.saved, isEmpty);
    expect(find.text('نام را وارد کنید.'), findsOneWidget);
  });

  testWidgets('an existing person gets the role and keeps their data',
      (tester) async {
    const person = PartyProfile(
        id: 'PARTY-3',
        revision: 'r1',
        company: 'office',
        kind: PartyKind.individual,
        displayName: 'رضا نمونه',
        roles: {PartyRole.customer},
        address: 'نشانی',
        iban: 'IR000000000000000000000000');
    final people = _People(existing: [person]);
    await _open(tester, people);
    await tester.enterText(_input('کد ملی'), '0499370899');
    await _tap(tester, find.text('جست‌وجوی شخص موجود'));
    await _tap(tester, find.text('رضا نمونه'));
    await _tap(tester, find.text('افزودن'));
    final saved = people.saved.single;
    expect(saved.id, 'PARTY-3');
    expect(saved.revision, 'r1');
    expect(saved.roles, {PartyRole.customer, PartyRole.employee});
    expect(saved.address, 'نشانی');
    expect(saved.bankChanged, isFalse);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('the add screen fits $width with large text', (tester) async {
      await _open(tester, _People(), width: width, scale: 1.3);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
