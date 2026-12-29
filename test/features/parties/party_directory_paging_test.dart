import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:asoud_erp/features/parties/presentation/cubit/parties_cubit.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_related_section.dart';

class _RelatedDirectory extends Fake implements PartyDirectoryRepository {
  @override
  Future<Map<String, dynamic>> related(
          String company, String id, String section,
          {int start = 0}) async =>
      {
        'items': [
          {
            'name': 'contact-private-id',
            'first_name': 'نماینده شرکت',
            'phone': '02112345678',
            'modified': 'revision'
          }
        ],
        'next_start': null,
        'options': {},
        'warnings': [],
        'allowed_actions': {'read': true, 'create': false, 'write': false},
      };
}

class _Directory extends Fake
    implements PartyRepository, PartyDirectoryRepository {
  final requests = <({
    String? search,
    String status,
    int start,
    Completer<PartyPage> result
  })>[];

  @override
  Future<PartyPage> page(
      {String? company,
      PartyRole? role,
      String? search,
      int start = 0,
      String status = 'all',
      PartyKind? kind,
      String? review}) {
    final result = Completer<PartyPage>();
    requests
        .add((search: search, status: status, start: start, result: result));
    return result.future;
  }
}

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('native related records stay read-only and fit RTL at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
          home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                  body: ListView(children: [
                PartyRelatedSection(
                  profile: const PartyProfile(
                      id: 'party',
                      company: 'office',
                      kind: PartyKind.organization,
                      displayName: 'شرکت',
                      roles: {},
                      bankHidden: true),
                  repository: _RelatedDirectory(),
                )
              ])))));
      await tester.pumpAndSettle();
      expect(find.text('نماینده شرکت'), findsOneWidget);
      expect(find.text('contact-private-id'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.text('حساب‌های بانکی'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  test('a denied reload clears previously visible party rows', () async {
    final repository = _Directory();
    final cubit = PartiesCubit(repository, company: 'office');
    final first = cubit.load();
    repository.requests.single.result.complete((
      items: const [
        PartyProfile(
            id: 'private',
            kind: PartyKind.individual,
            displayName: 'Private',
            roles: {})
      ],
      total: 1,
      nextStart: null,
      allowedActions: {'read': true}
    ));
    await first;
    expect(cubit.state.items, hasLength(1));
    final reload = cubit.load();
    expect(cubit.state.items, isEmpty);
    repository.requests.last.result.completeError(StateError('access revoked'));
    await reload;
    expect(cubit.state.status, PartiesStatus.failure);
    expect(cubit.state.items, isEmpty);
    await cubit.close();
  });

  test('server search and inactive paging ignore an older response', () async {
    final repository = _Directory();
    final cubit = PartiesCubit(repository, company: 'office');
    final old = cubit.load(search: 'old');
    final current = cubit.load(search: 'new', status: 'inactive', start: 30);
    expect(repository.requests.last.search, 'new');
    expect(repository.requests.last.status, 'inactive');
    expect(repository.requests.last.start, 30);
    repository.requests.last.result.complete((
      items: [],
      total: 70,
      nextStart: 60,
      allowedActions: {'create': false}
    ));
    await current;
    repository.requests.first.result.complete((
      items: [],
      total: 99,
      nextStart: null,
      allowedActions: {'create': true}
    ));
    await old;
    expect(cubit.state.total, 70);
    expect(cubit.state.nextStart, 60);
    expect(cubit.state.allowedActions['create'], isFalse);
    await cubit.close();
  });
}
