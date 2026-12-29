import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:asoud_erp/core/offline/offline_sync_service.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/core/widgets/bank_fields.dart';
import 'package:asoud_erp/features/accounting/domain/entities/detail_group.dart';
import 'package:asoud_erp/features/accounting/domain/repositories/detail_group_repository.dart';
import 'package:asoud_erp/features/parties/data/repositories/frappe_party_repository.dart';
import 'package:asoud_erp/features/parties/data/repositories/server_first_party_repository.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_details_page.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_record_store.dart';

const _save = 'asoud_erp.api.v1.party.save_party';
const _stale =
    'اطلاعات این شخص پس از باز شدن فرم تغییر کرده است؛ فرم را دوباره باز کنید.';
const _iban = 'IR062960000000100324200001';
const _network = ApiException(kind: ApiFailureKind.network, message: 'offline');
const _timeout =
    ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
const _staleFailure = ApiException(
    kind: ApiFailureKind.validation, statusCode: 417, message: _stale);

/// A `list_parties` row, keys as in docs/api/party.md in the backend repo.
Map<String, dynamic> _row([Map<String, dynamic> extra = const {}]) => {
      'name': 'ASOUD-PARTY-00016',
      'company': 'دفتر',
      'party_type': 'Individual',
      'display_name': 'سارا احمدی',
      'first_name': 'سارا',
      'last_name': 'احمدی',
      'roles': ['Employee'],
      'employee': 'HR-EMP-00011',
      'profile_revision': 'rev-1',
      'operational_roles': <String>[],
      'employee_roles': '["salesperson"]',
      'latitude': null,
      'longitude': null,
      'birth_date': '1992-05-11',
      'employee_gender': 'Female',
      'date_of_joining': '2024-04-21',
      'employment_type': 'Intern',
      'department': 'Sales - A',
      'job_title': 'کارشناس فروش',
      'bank_name': null,
      'iban': _iban,
      'account_number': null,
      'card_number': null,
      'account_holder': null,
      ...extra,
    };

/// The server behind the real repositories.
class _Server extends Fake implements FrappeApiClient {
  Map<String, dynamic> row = _row();
  final saves = <Map<String, dynamic>>[];
  final direct = <Map<String, dynamic>>[];
  final failures = <Object>[];
  final directFailures = <Object>[];
  List<String> ignored = const [];
  String chartState = 'ok';
  Object? listFailure;

  @override
  bool get isAuthenticated => false;

  Map<String, dynamic> _saved(Map<String, dynamic> data) {
    if (failures.isNotEmpty) throw failures.removeAt(0);
    return {...row, 'profile_revision': 'rev-saved', 'ignored_fields': ignored};
  }

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    if (method.endsWith('.get_form_options')) {
      return {
        'can_edit_financial': true,
        'gender': ['Female', 'Male'],
        'employment_type': ['Intern'],
        'employment_type_labels': {'Intern': 'کارورز'},
        'department': ['Sales - A'],
        'department_labels': {'Sales - A': 'فروش'},
        'chart_jobs': <Map<String, String>>[],
        'chart_jobs_state': chartState,
        'chart_jobs_unlinked': 0,
      };
    }
    if (method.endsWith('.list_parties')) {
      if (listFailure != null) throw listFailure!;
      return [row];
    }
    if (method.endsWith('.get_party')) {
      if (listFailure != null) throw listFailure!;
      return row;
    }
    if (method == _save) {
      saves.add(data!);
      return _saved(data);
    }
    throw const ApiException.protocol();
  }

  @override
  Future<Map<String, dynamic>> callMethod(String method,
      {Map<String, dynamic>? data}) async {
    direct.add(data!);
    if (directFailures.isNotEmpty) throw directFailures.removeAt(0);
    return {
      'message': {'ok': true, 'data': _saved(data)}
    };
  }
}

class _Groups extends Fake implements DetailGroupRepository {
  @override
  Future<List<DetailGroup>> getGroups() async => const [
        DetailGroup(
            id: 'people', code: '30000', title: 'اشخاص', partyRole: 'Customer')
      ];
}

Future<PartyProfile> _profile(_Server server) async =>
    (await FrappePartyRepository(server).list(company: 'دفتر')).single;

Widget _app(_Server server, PartyRepository repository, Widget home,
        {double scale = 1}) =>
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<FrappeApiClient>.value(value: server),
        RepositoryProvider<PartyRepository>.value(value: repository),
        RepositoryProvider<DetailGroupRepository>.value(value: _Groups()),
      ],
      child: MaterialApp(
        theme: AsoudTheme.light,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child:
                Directionality(textDirection: TextDirection.rtl, child: child!)),
        home: home,
      ),
    );

Future<void> _open(WidgetTester tester, _Server server,
    {PartyRepository? repository, double width = 390, double scale = 1}) async {
  // Tall enough that every section is built.
  tester.view.physicalSize = Size(width, 5000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final profile = await _profile(server);
  await tester.pumpWidget(_app(
      server,
      repository ?? FrappePartyRepository(server),
      PartyFormPage(
          company: 'دفتر',
          initialRole: PartyRole.employee,
          profile: profile),
      scale: scale));
  await tester.pumpAndSettle();
}

Future<void> _expand(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text(title));
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.text('ذخیره'));
  await tester.pumpAndSettle();
}

Finder _input(String label) => find.descendant(
    of: find.byWidgetPredicate(
        (widget) => widget is AppTextField && widget.label == label),
    matching: find.byType(TextFormField));

void main() {
  testWidgets('an untouched edit sends the revision and changes nothing',
      (tester) async {
    final server = _Server();
    await _open(tester, server);
    await _submit(tester);
    final sent = server.saves.single;
    expect(sent['revision'], 'rev-1');
    expect(sent['employee_roles'], '["salesperson"]');
    expect(sent.containsKey('operational_roles'), isFalse);
    expect(sent['latitude'], isNull);
    for (final key in [
      'department',
      'job_title',
      'employment_type',
      'date_of_joining',
      'position_code',
      'iban',
      'card_number',
      'account_number',
      'credit_limit',
      'opening_balance',
      'balance_type',
    ]) {
      expect(sent.containsKey(key), isFalse, reason: key);
    }
    expect(server.direct, isEmpty);
  });

  testWidgets('a full mobile number is visible at 320', (tester) async {
    final server = _Server()..row = _row({'mobile': '09356374708'});
    await _open(tester, server, width: 320);
    await _expand(tester, 'اطلاعات اصلی');
    final mobile = _input('شماره موبایل');
    expect(tester.getSize(mobile).width, greaterThan(200));
    expect(tester.getTopLeft(mobile).dy,
        greaterThan(tester.getBottomLeft(_input('کد ملی')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('cash and sales duties go to operational_roles only',
      (tester) async {
    final server = _Server();
    await _open(tester, server);
    await tester.tap(find.text('صندوق'));
    await tester.pumpAndSettle();
    await _submit(tester);
    expect(server.saves.single['operational_roles'], '["صندوق"]');
    expect(server.saves.single['employee_roles'], '["salesperson"]');
  });

  testWidgets('HR data of a linked person is read only and the role stays',
      (tester) async {
    final server = _Server()..ignored = ['roles'];
    await _open(tester, server);
    await _expand(tester, 'اطلاعات شغلی و سازمانی');
    expect(find.text('این اطلاعات در پرونده پرسنلی ویرایش می‌شوند.'),
        findsOneWidget);
    expect(find.text('واحد سازمانی: فروش'), findsOneWidget);
    expect(find.text('نوع همکاری: کارورز'), findsOneWidget);
    expect(find.widgetWithText(AppSelectField, 'جایگاه سازمانی'), findsNothing);
    await tester.tap(find.text('پرسنل'));
    await tester.tap(find.text('مشتری'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ذخیره'));
    // The saving indicator keeps running behind the notice.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(server.saves.single['roles'], contains('Employee'));
    expect(find.textContaining('این موارد اعمال نشد: نقش پرسنل'),
        findsOneWidget);
    expect(find.byType(PartyFormPage), findsOneWidget);
    await tester.tap(find.text('باشه'));
    await tester.pumpAndSettle();
    expect(find.byType(PartyFormPage), findsNothing);
  });

  testWidgets('a stale save keeps the typed value and offers a reload',
      (tester) async {
    final server = _Server()..failures.add(_staleFailure);
    await _open(tester, server);
    await _expand(tester, 'راه‌های ارتباطی');
    await tester.enterText(_input('تلفن ثابت'), '02112345678');
    // Someone else changed a shown value in the meantime.
    server.row = _row({'profile_revision': 'rev-2', 'city': 'ورامین'});
    await _submit(tester);
    expect(server.saves, hasLength(1));
    expect(find.textContaining(_stale), findsWidgets);
    await tester.tap(find.text('ادامه ویرایش'));
    await tester.pumpAndSettle();
    expect(find.byType(PartyFormPage), findsOneWidget);
    expect(find.text('02112345678'), findsOneWidget);
    await tester
        .tap(find.text('دریافت اطلاعات تازه (جایگزین مقادیر فرم)'));
    await tester.pumpAndSettle();
    expect(find.text('02112345678'), findsNothing);
    await _submit(tester);
    expect(server.saves.last['revision'], 'rev-2');
    expect(server.saves.last['city'], 'ورامین');
  });

  testWidgets('a stamp that moved without a visible change is sent again',
      (tester) async {
    final server = _Server()..failures.add(_staleFailure);
    await _open(tester, server);
    server.row = _row({'profile_revision': 'rev-photo'});
    await _submit(tester);
    expect(server.saves.map((sent) => sent['revision']),
        ['rev-1', 'rev-photo']);
    expect(find.byType(PartyFormPage), findsNothing);
  });

  testWidgets('a changed IBAN is sent online only, a cleared one as empty',
      (tester) async {
    final server = _Server();
    await _open(tester, server);
    await _expand(tester, 'اطلاعات بانکی');
    final field = find.descendant(
        of: find.byType(IbanField), matching: find.byType(TextFormField));
    expect(tester.widget<TextFormField>(field).controller!.text,
        _iban.substring(2));
    await tester.enterText(field, '');
    await _submit(tester);
    expect(server.saves, isEmpty);
    expect(server.direct.single['iban'], '');
    expect(server.direct.single['revision'], 'rev-1');
  });

  testWidgets('an offline bank change stores and queues nothing',
      (tester) async {
    final server = _Server();
    final local = FakeLocalRecordStore();
    await _open(tester, server,
        repository: ServerFirstPartyRepository(FrappePartyRepository(server),
            local: local));
    await _expand(tester, 'اطلاعات بانکی');
    await tester.enterText(
        find.descendant(
            of: find.byType(CardNumberField),
            matching: find.byType(TextFormField)),
        '۶۰۳۷۹۹۰۰۰۰۰۰۰۰۰۶');
    server.failures.add(_network);
    await _submit(tester);
    expect(server.direct.single['card_number'], '6037990000000006');
    expect(server.saves, isEmpty);
    expect(find.textContaining('چیزی ثبت نشد'), findsOneWidget);
    expect(local.records, isEmpty);
    expect(find.byType(PartyFormPage), findsOneWidget);
  });

  for (final state in {
    'empty': 'هنوز جایگاهی در ساختار سازمانی تعریف نشده است.',
    'not_permitted':
        'دسترسی مجاز نیست: حساب شما جایگاه‌های سازمانی را نمی‌بیند.',
    'ok': 'برای این واحد جایگاهی تعریف نشده است',
  }.entries) {
    testWidgets('the position field says why it is empty: ${state.key}',
        (tester) async {
      final server = _Server()
        ..chartState = state.key
        ..row = _row({'employee': null});
      await _open(tester, server, width: 320, scale: 1.3);
      await _expand(tester, 'اطلاعات شغلی و سازمانی');
      expect(find.text(state.value), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('details show the shared values with Persian labels',
      (tester) async {
    tester.view.physicalSize = const Size(320, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = _Server()..row = (_row()..remove('iban'));
    final profile = await _profile(server);
    await tester.pumpWidget(_app(server, FrappePartyRepository(server),
        PartyDetailsPage(profile: profile),
        scale: 1.3));
    await tester.pumpAndSettle();
    await _expand(tester, 'اطلاعات پرسنلی مشترک');
    expect(find.text('کارورز'), findsOneWidget);
    expect(find.text('Intern'), findsNothing);
    await _expand(tester, 'اطلاعات مالی و بانکی');
    expect(find.text('دسترسی مجاز نیست'), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  group('a new person with bank data', () {
    Future<List<Object?>> create(WidgetTester tester, _Server server,
        PartyRole role, FakeLocalRecordStore local) async {
      tester.view.physicalSize = const Size(390, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final results = <Object?>[];
      server.row = _row({
        'iban': null,
        'employee': null,
        'roles': [role == PartyRole.employee ? 'Employee' : 'Customer'],
        'party_type':
            role == PartyRole.employee ? 'Individual' : 'Organization',
      });
      await tester.pumpWidget(_app(
          server,
          ServerFirstPartyRepository(FrappePartyRepository(server),
              local: local),
          Builder(
              builder: (context) => TextButton(
                  onPressed: () async => results.add(await Navigator.of(context)
                      .push<bool>(MaterialPageRoute(
                          builder: (_) => PartyFormPage(
                              company: 'دفتر',
                              initialRole: role,
                              initialKind: role == PartyRole.employee
                                  ? PartyKind.individual
                                  : PartyKind.organization)))),
                  child: const Text('باز کردن')))));
      await tester.tap(find.text('باز کردن'));
      await tester.pumpAndSettle();
      if (role == PartyRole.employee) {
        await _expand(tester, 'اطلاعات اصلی و هویتی');
        await tester.enterText(_input('نام'), 'سارا');
        await tester.enterText(_input('نام خانوادگی'), 'احمدی');
      } else {
        await _expand(tester, 'اطلاعات اصلی');
        await tester.enterText(_input('نام شرکت *'), 'شرکت نمونه');
      }
      await _expand(tester, 'اطلاعات بانکی');
      await tester.enterText(
          find.descendant(
              of: find.byType(IbanField),
              matching: find.byType(TextFormField)),
          _iban.substring(2));
      return results;
    }

    for (final role in [PartyRole.customer, PartyRole.employee]) {
      testWidgets('is created first, then gets the numbers: ${role.name}',
          (tester) async {
        final server = _Server();
        final local = FakeLocalRecordStore();
        final results = await create(tester, server, role, local);
        await _submit(tester);
        final created = server.saves.single;
        expect(created['name'], isNull);
        expect(created.keys, isNot(contains('iban')));
        final bank = server.direct.single;
        expect(bank['name'], 'ASOUD-PARTY-00016');
        expect(bank['revision'], 'rev-saved');
        expect(bank['iban'], _iban);
        expect(bank['display_name'], created['display_name']);
        expect(results, [true]);
      });
    }

    testWidgets('a timeout on the numbers keeps the form on the created row',
        (tester) async {
      final server = _Server()..directFailures.add(_timeout);
      final results = await create(
          tester, server, PartyRole.customer, FakeLocalRecordStore());
      await _submit(tester);
      expect(
          find.text(
              'پرونده شخص ذخیره شد، اما اطلاعات بانکی ذخیره نشد. اتصال را بررسی کنید و دوباره ذخیره کنید.'),
          findsOneWidget);
      expect(find.byType(PartyFormPage), findsOneWidget);
      expect(find.text(_iban.substring(2)), findsOneWidget);
      await _submit(tester);
      expect(server.saves, hasLength(1), reason: 'never created twice');
      expect(server.direct, hasLength(2));
      expect(server.direct.last['name'], 'ASOUD-PARTY-00016');
      expect(server.direct.last['iban'], _iban);
      expect(results, [true]);
    });

    testWidgets('a timeout after the numbers arrived offers a reload',
        (tester) async {
      final server = _Server()
        ..directFailures.addAll([_timeout, _staleFailure]);
      await create(
          tester, server, PartyRole.customer, FakeLocalRecordStore());
      await _submit(tester);
      server.row = {
        ...server.row,
        'iban': _iban,
        'profile_revision': 'rev-bank'
      };
      await _submit(tester);
      await tester.tap(find.text('دریافت اطلاعات تازه'));
      await tester.pumpAndSettle();
      expect(server.saves, hasLength(1));
      await _submit(tester);
      expect(server.saves.last['name'], 'ASOUD-PARTY-00016');
      expect(server.saves.last['revision'], 'rev-bank');
    });

    testWidgets('leaving after the failure still reports the new row',
        (tester) async {
      final server = _Server()..directFailures.add(_timeout);
      final results = await create(
          tester, server, PartyRole.customer, FakeLocalRecordStore());
      await _submit(tester);
      await tester.tap(find.text('انصراف'));
      await tester.pumpAndSettle();
      expect(results, [true]);
    });

    testWidgets('a queued creation says the bank data was not saved',
        (tester) async {
      final server = _Server()..failures.add(_network);
      final local = FakeLocalRecordStore();
      final results =
          await create(tester, server, PartyRole.customer, local);
      await tester.tap(find.text('ذخیره'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('اطلاعات بانکی ذخیره نشد'), findsOneWidget);
      expect(server.direct, isEmpty);
      expect(server.saves.single.keys, isNot(contains('iban')));
      expect('${local.records.values.map((row) => row.payload)}',
          isNot(contains(_iban)));
      await tester.tap(find.text('باشه'));
      await tester.pumpAndSettle();
      expect(results, [true]);
    });
  });

  test('the device keeps the revision of an offline edit and no bank number',
      () async {
    final server = _Server();
    final local = FakeLocalRecordStore();
    final repository = ServerFirstPartyRepository(
        FrappePartyRepository(server),
        local: local);
    final profile = (await repository.list(company: 'دفتر')).single;
    expect(local.records.values.single.payload.containsKey('iban'), isFalse);
    expect(profile.iban, _iban);

    server.failures.add(_network);
    final queued = await repository.save(profile);
    expect(queued.pendingSync, isTrue);
    expect(server.saves.single['revision'], 'rev-1');
    final draft = local.records.values.single;
    expect(draft.payload['profile_revision'], 'rev-1');
    expect(draft.payload.containsKey('iban'), isFalse);

    // Fresh server rows are shown while the waiting edit remains stored.
    var shown = (await repository.list(company: 'دفتر')).single;
    expect(shown.pendingSync, isFalse);
    expect(shown.iban, _iban);
    expect(local.records.values.single.status, draft.status);
    // Once it has, the waiting edit will be refused and must not hide it.
    server.row = _row({'profile_revision': 'rev-2', 'city': 'ورامین'});
    shown = (await repository.list(company: 'دفتر')).single;
    expect(shown.city, 'ورامین');
    expect(shown.revision, 'rev-2');
  });

  test('a refused replay is a failed sync, not a success', () async {
    final local = FakeLocalRecordStore();
    await local.save(
        id: 'mutation-1',
        entityType: _save,
        payload: const {
          'operation': 'asoud_method',
          '_asoud_owner': 'user',
          '_asoud_server': 'injected-client',
          'name': 'ASOUD-PARTY-00016',
          'revision': 'rev-1',
        },
        status: LocalSyncStatus.pendingSync);
    final client = _Replay();
    final report = await OfflineSyncService(client, local: local).syncNow();
    expect(client.sent!['revision'], 'rev-1');
    expect(report.synced, 0);
    expect(report.failed, 1);
    final row = local.records['mutation-1']!;
    expect(row.status, LocalSyncStatus.syncFailed);
    expect(row.lastError, _stale);
  });
}

class _Replay extends Fake implements FrappeApiClient {
  Map<String, dynamic>? sent;

  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
      userId: 'user', fullName: 'کاربر', roles: []);

  @override
  Future<dynamic> replayOfflineMutation(
      {required String mutationId,
      required String operation,
      required String target,
      required Map<String, dynamic> data}) async {
    sent = data;
    throw _staleFailure;
  }
}
