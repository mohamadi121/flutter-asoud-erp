import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:asoud_erp/features/parties/presentation/cubit/parties_cubit.dart';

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
