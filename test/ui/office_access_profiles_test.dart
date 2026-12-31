import 'dart:async';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/auth/personnel_representation.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/roles/data/access_management_repository.dart';
import 'package:asoud_erp/features/roles/presentation/access_profiles_page.dart';
import 'package:asoud_erp/features/roles/presentation/office_users_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const catalog = <AccessMap>[
  {
    'module': 'مالی',
    'group': 'ثبت حسابداری',
    'doctype': 'Journal Entry',
    'title': 'سند حسابداری',
    'actions': ['read', 'create', 'write', 'delete'],
    'details': []
  },
  {
    'module': 'مالی',
    'group': 'ثبت حسابداری',
    'doctype': 'Account',
    'title': 'کدینگ',
    'actions': ['read'],
    'details': []
  },
];

const actionGrant = 'form.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.submit';
const actionGroups = <AccessMap>[
  {
    'key': 'oversight',
    'title': 'کنترل و نظارت',
    'permissions': [
      {
        'action_keys': [actionGrant],
        'title': 'تعیین تکلیف وظایف بلاتکلیف',
        'status': 'عملیات فعال در همین دفتر',
        'grantable': true,
        'editable': true,
      },
    ],
  },
];

class DelayedOfficeProfiles extends Repo {
  final old = Completer<dynamic>();

  @override
  Future<dynamic> call(String method, Map<String, dynamic> args) {
    if (method == 'list_profiles' && args['company'] == 'دفتر قبلی') {
      return old.future;
    }
    return super.call(method, args);
  }
}

class Client extends Fake implements FrappeApiClient {}

class Repo extends AccessManagementRepository {
  Repo() : super(Client());
  final writes = <Map<String, dynamic>>[];
  List<AccessMap> people = [];
  bool deleted = false;
  bool pending = false;
  bool canManageState = false;
  bool disabled = false;
  bool specialized = false;
  bool administrator = false;
  bool stalePreview = false;
  bool accountAccessRevoked = false;
  bool noGrantDelta = false;
  bool legacy = false;
  List<AccessMap> departments = [];
  final reads = <Map<String, dynamic>>[];
  AccessMap? layout, protectedTarget;
  static const activation = {
    'method': 'manual_code',
    'code': 'H2K5D6F8G9',
    'login': 'sara@example.com',
    'expires_in_hours': 72
  };
  @override
  Future<dynamic> call(String method, Map<String, dynamic> args) async {
    if (method == 'get_profile') {
      reads.add({'endpoint': method, ...args});
      return {
        'name': args['name'], 'modified': 'stamp', 'history': <Map>[], 'history_next': null,
        if (args['preview'] == 1) 'preview': {
          'confirmation': 'reviewed-impact', 'added_count': 0, 'removed_count': 0,
          'affected_users': <Map>[], 'affected_count': 0, 'snapshot_count': 0,
          'effective_grants': args['grants'], 'effective_actions': args['action_permissions'],
          'scope_notice': 'تابع دفتر و قواعد رکورد',
        },
      };
    }
    if (method == 'get_system_administration') {
      throw const ApiException(kind: ApiFailureKind.forbidden, message: 'denied');
    }
    if (method == 'list_accounts') {
      reads.add({'endpoint': method, ...args});
      final rows = people.where((p) =>
        (args['department'] == null || p['department'] == args['department']) &&
        (args['profile'] == null || p['profile'] == args['profile']) &&
        ((args['status'] ?? '') == '' || p['account_status'] == args['status']));
      return rows.skip(args['start'] as int? ?? 0)
          .take(args['page_length'] as int? ?? 50).toList();
    }
    if (method == 'list_profiles') {
      return {
        'departments': departments,
        'can_edit_actions': specialized,
        if (administrator) 'admin_profile': {
          'name': '__site_admin__', 'title': 'مدیر کل سیستم',
          'description': 'دسترسی همه دفاتر', 'site_admin': true,
          'protected': true, 'enabled': true, 'readonly': true, 'user_count': 1,
          'grants': {
            'Journal Entry': ['read', 'create', 'write', 'delete'],
            'Account': ['read'],
          },
          'action_permissions': [actionGrant],
          'effective_grants': {
            'Journal Entry': ['read', 'create', 'write', 'delete'],
            'Account': ['read'],
          },
          'effective_actions': [actionGrant],
          'access_consistent': true,
          'catalog': catalog,
          'secretariat_permissions': actionGroups,
        },
        'catalog': catalog,
        if (specialized) 'secretariat_permissions': actionGroups,
        if (layout != null) 'catalog_layout': layout,
        'profiles': [
          if (!deleted)
            {
              'name': 'PROFILE',
              'title': 'حسابدار',
              'description': '',
              'company': 'دفتر الف',
              'readonly': false,
              'enabled': true,
              'user_count': 0,
              'modified': 'stamp',
              if (specialized) 'action_permissions': [actionGrant],
              'grants': {
                if (noGrantDelta) 'Account': ['read'] else 'Journal Entry': ['read', 'create']
              }
            },
        ],
        'examples': [
          if (deleted) {'title': 'حسابدار', 'grants': {'Journal Entry': ['read', 'create']}}
        ]
      };
    }
    if (method == 'get_account') {
      reads.add({'endpoint': method, ...args});
      if (protectedTarget != null) return protectedTarget;
      if (accountAccessRevoked) {
        throw const ApiException(kind: ApiFailureKind.forbidden, message: 'denied');
      }
      return {
        'employee': 'EMP',
        'title': 'سارا احمدی',
        'designation': 'کارشناس اداری',
        'personnel_code': 'P-105',
        'mobile': mobile,
        'email': email,
        'company': 'دفتر الف',
        'user': 'sara@example.com',
        'legacy': legacy,
        if (legacy) ...{
          'can_adopt': true,
          'adoption_token': 'review-v1',
          'adoption_notice': 'تخصیص خالی',
        },
        'profile': null,
        'token': legacy ? null : stalePreview && args['profile_operation'] != null ? 'old' : 'stamp',
        if (args['profile_operation'] != null) ...{
          'proposed_grants': {
            'Account': ['read'],
            if (!noGrantDelta) 'Journal Entry': ['read', 'create'],
          },
          'proposed_actions': specialized ? [actionGrant] : <String>[],
          'profile_revision': 'stamp', 'proposed_profile': 'PROFILE',
        },
        'catalog': catalog,
        'activation_pending': pending,
        if (canManageState) 'can_manage_state': true,
        if (canManageState) 'account_status': disabled ? 'disabled' : 'active',
        if (specialized) 'secretariat_permissions': actionGroups,
        if (specialized) 'action_permissions': <String>[],
        'grants': {
          'Account': ['read']
        }
      };
    }
    writes.add({'endpoint': method, ...args});
    if (method == 'change_account_state') {
      disabled = args['action'] == 'disable';
      return {'changed': true};
    }
    if (method == 'save_catalog_layout') {
      return layout = {
        'modules': args['modules'],
        'version': 'saved',
        'editable': true
      };
    }
    if (method == 'delete_profile') deleted = true;
    if (method == 'invite_account') {
      final channels = args['channels'] as List;
      return {
        if (channels.contains('manual'))
          ...activation
        else
          'method': 'channels',
        'delivery_outcomes': {
          for (final channel in channels)
            channel: channel == 'manual' ? 'issued' : 'failed',
        },
      };
    }
    return {};
  }

  String mobile = '09120000000';
  String email = '';
}

Widget app(Widget child) => MaterialApp(
    theme: AsoudTheme.light,
    builder: (_, c) =>
        Directionality(textDirection: TextDirection.rtl, child: c!),
    home: child);

Future<void> expandMatrix(WidgetTester tester) async {
  if (find.widgetWithText(TextField, 'جست‌وجوی بخش، صفحه، سند یا مجوز').evaluate().isNotEmpty) {
    await selectFocusedResource(tester, 'سند حسابداری');
    return;
  }
  for (final label in ['مالی', 'ثبت حسابداری']) {
    final entry = find.text(label);
    await Scrollable.ensureVisible(tester.element(entry), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(entry.hitTestable());
    await tester.pumpAndSettle();
  }
}

Future<void> selectFocusedResource(WidgetTester tester, String title) async {
  final search = find.widgetWithText(TextField, 'جست‌وجوی بخش، صفحه، سند یا مجوز');
  await tester.ensureVisible(search);
  await tester.enterText(search, title);
  await tester.pumpAndSettle();
  final result = find.widgetWithText(ListTile, title).last;
  await tester.ensureVisible(result);
  await tester.tap(result);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('site admin shows checked locked grants and no edit or deletion', (tester) async {
    final repo = Repo()
      ..administrator = true
      ..specialized = true;
    await tester.pumpWidget(app(AccessProfilesPage(company: 'دفتر الف', repository: repo)));
    await tester.pumpAndSettle();
    final admin = find.text('مدیر کل سیستم');
    expect(admin, findsOneWidget);
    expect(find.byTooltip('گزینه‌های پروفایل'), findsOneWidget);
    await tester.tap(admin);
    await tester.pumpAndSettle();
    await expandMatrix(tester);
    final delete = tester.widget<Checkbox>(
      find.byKey(const ValueKey('grant:Journal Entry:delete')));
    expect(delete.value, isTrue);
    expect(delete.onChanged, isNull);
    await selectFocusedResource(tester, 'کنترل و نظارت');
    final group = find.textContaining('عملیات تخصصی ·');
    await tester.ensureVisible(group);
    final action = tester.widget<CheckboxListTile>(find.byKey(const ValueKey('focused-action:$actionGrant')));
    expect(action.value, isTrue);
    expect(action.onChanged, isNull);
    expect(find.text('بررسی و ذخیره'), findsNothing);
    expect(repo.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('target administrator shows measured gaps without actor grant fallback', (tester) async {
    final repo = Repo()
      ..administrator = true
      ..protectedTarget = {
      'title': 'مدیر دوم', 'user': 'second@example.com', 'company': 'دفتر الف',
      'site_admin': true, 'protected': true, 'readonly': true,
      'catalog': catalog, 'access_consistent': false,
      // A stale descriptive grants field must never imply real authority.
      'grants': {'Journal Entry': ['read', 'create', 'write', 'delete']},
      'effective_grants': {'Journal Entry': ['read']},
      'effective_actions': <String>[],
      'permission_gaps': [{'doctype': 'Journal Entry', 'level': 0, 'actions': ['create']}],
    };
    await tester.pumpWidget(app(OfficeAccountDetails(company: 'دفتر الف',
        employee: '', user: 'second@example.com', repository: repo, reviewAccess: true)));
    await tester.pumpAndSettle();
    expect(repo.reads.singleWhere((row) => row['endpoint'] == 'get_account')['user'], 'second@example.com');
    expect(repo.reads.singleWhere((row) => row['endpoint'] == 'get_account').containsKey('employee'), isFalse);
    expect(find.textContaining('فقط مجوزهای مؤثر تیک دارند'), findsOneWidget);
    await expandMatrix(tester);
    final create = tester.widget<Checkbox>(find.byKey(const ValueKey('grant:Journal Entry:create')));
    expect(create.value, isFalse);
    expect(create.onChanged, isNull);
    final read = tester.widget<Checkbox>(find.byKey(const ValueKey('grant:Journal Entry:read')));
    expect(read.value, isTrue);
    expect(read.onChanged, isNull);
    expect(find.text('ذخیره دسترسی‌ها'), findsNothing);
    expect(repo.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('native report selection does not silently grant document read', (tester) async {
    final grants = <String, List<String>>{};
    await tester.pumpWidget(app(StatefulBuilder(builder: (_, update) => Scaffold(
      body: ListView(children: [
        AccessPermissionMatrix(catalog: const [{
          'module': 'مالی', 'doctype': 'GL Entry', 'title': 'دفتر کل',
          'actions': ['read', 'report'], 'details': [],
        }], grants: grants, onChanged: () => update(() {})),
      ]),
    ))));
    await tester.tap(find.text('مالی'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('grant:GL Entry:report')));
    await tester.pumpAndSettle();
    expect(grants['GL Entry'], unorderedEquals(['report']));
    await tester.tap(find.byKey(const ValueKey('grant:GL Entry:read')));
    await tester.pumpAndSettle();
    expect(grants['GL Entry'], unorderedEquals(['read', 'report']));
    await tester.tap(find.byKey(const ValueKey('grant:GL Entry:read')));
    await tester.pumpAndSettle();
    expect(grants['GL Entry'], unorderedEquals(['report']));
  });

  testWidgets('linked legacy access is adopted only after an explicit review', (tester) async {
    final repo = Repo()..legacy = true;
    await tester.pumpWidget(app(OfficeAccountDetails(
        company: 'دفتر الف', employee: 'EMP', repository: repo, reviewAccess: true)));
    await tester.pumpAndSettle();
    expect(find.text('ذخیره دسترسی‌ها'), findsNothing);
    await tester.tap(find.text('بررسی و تکمیل دسترسی این دفتر'));
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    await tester.tap(find.text('تأیید اتصال به دفتر'));
    await tester.pumpAndSettle();
    expect(repo.writes.single, {
      'endpoint': 'create_account', 'company': 'دفتر الف',
      'employee': 'EMP', 'adoption_token': 'review-v1',
    });
  });

  for (final stale in [true, false]) {
    testWidgets('a profile-only change needs a current preview and approval (stale $stale)', (tester) async {
      final repo = Repo()
        ..stalePreview = stale
        ..noGrantDelta = true;
      await tester.pumpWidget(app(OfficeAccountDetails(
          company: 'دفتر الف', employee: 'EMP', repository: repo, reviewAccess: true)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حسابدار').last);
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'ذخیره دسترسی‌ها');
      final scroll = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
      await tester.scrollUntilVisible(save, 140, scrollable: scroll);
      await tester.pumpAndSettle();
      expect(repo.writes, isEmpty);
      if (stale) {
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        expect(find.textContaining('نسخه حساب تغییر کرده'), findsOneWidget);
        repo.accountAccessRevoked = true;
        final refresh = find.widgetWithText(TextButton, 'تازه‌سازی حساب');
        await tester.scrollUntilVisible(refresh, -140, scrollable: scroll);
        await tester.tap(refresh);
        await tester.pumpAndSettle();
        expect(find.text('سارا احمدی'), findsNothing);
        expect(save, findsNothing);
        expect(find.text('تلاش دوباره'), findsOneWidget);
        expect(repo.writes, isEmpty);
        return;
      }
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.textContaining('فهرست مجوزها ثابت می‌ماند.'), findsOneWidget);
      expect(repo.writes, isEmpty);
      await tester.tap(find.text('تأیید تغییرات'));
      await tester.pumpAndSettle();
      expect(repo.writes.single['profile_operation'], 'apply');
      expect(repo.writes.single['profile_revision'], 'stamp');
    });
  }

  testWidgets(
      'profile deletion confirms then offers the existing accountant example',
      (tester) async {
    final repo = Repo();
    await tester.pumpWidget(
        app(AccessProfilesPage(company: 'دفتر الف', repository: repo)));
    await tester.pumpAndSettle();
    expect(find.text('شروع با الگوی حسابدار'), findsNothing);
    await tester.tap(find.byTooltip('گزینه‌های پروفایل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف پروفایل'));
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();
    expect(repo.writes.single, {
      'endpoint': 'delete_profile',
      'company': 'دفتر الف',
      'name': 'PROFILE',
      'modified': 'stamp',
    });
    expect(find.text('حسابدار'), findsNothing);
    await tester.tap(find.text('الگوهای آماده'));
    await tester.pumpAndSettle();
    expect(find.text('استفاده از الگوی حسابدار'), findsOneWidget);
  });

  testWidgets('manual invitation displays the single-use code and copies it',
      (tester) async {
    final repo = Repo();
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(app(OfficeAccountCreate(
      company: 'دفتر الف',
      repository: repo,
      initialEmployee: 'EMP',
      people: const [
        {
          'name': 'EMP',
          'employee_name': 'سارا احمدی',
          'contact_methods': ['email']
        },
      ],
    )));
    repo.mobile = '';
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sara_ahmadi');
    await tester.pumpAndSettle();
    final manual = find.text('تحویل دستی کد یک‌بارمصرف');
    await tester.scrollUntilVisible(manual, 260,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(manual.hitTestable(), findsOneWidget);
    await tester.tap(manual);
    await tester.pumpAndSettle();
    final generate = find.widgetWithText(OutlinedButton, 'تولید');
    await tester.scrollUntilVisible(generate, 220,
        scrollable: find.byType(Scrollable).first);
    await Scrollable.ensureVisible(tester.element(generate), alignment: .5);
    await tester.pumpAndSettle();
    expect(generate.hitTestable(), findsOneWidget);
    await tester.tap(generate.hitTestable());
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    expect(find.text('ایجاد حساب و تولید کد'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'ایجاد حساب'));
    await tester.pumpAndSettle();
    expect(repo.writes.first, {
      'endpoint': 'create_account',
      'employee': 'EMP',
      'company': 'دفتر الف',
      'username': 'sara_ahmadi',
      'channels': ['manual'],
    });
    expect(repo.writes.last['endpoint'], 'invite_account');
    expect(find.text('کد دعوت یک‌بارمصرف'), findsOneWidget);
    expect(find.text('H2K5D6F8G9'), findsOneWidget);
    await tester.tap(find.byTooltip('کپی کد'));
    await tester.pumpAndSettle();
    expect(copied, 'H2K5D6F8G9');
    await tester.tap(find.text('بستن'));
    await tester.pumpAndSettle();
    expect(find.text('H2K5D6F8G9'), findsNothing);
  });

  testWidgets('only pending accounts offer a new manual invitation',
      (tester) async {
    final repo = Repo()..pending = true;
    Widget screen(Key key) => app(OfficeAccountDetails(
        key: key, company: 'دفتر الف', employee: 'EMP', repository: repo));
    await tester.pumpWidget(screen(const ValueKey('pending')));
    await tester.pumpAndSettle();
    expect(find.text('در انتظار فعال‌سازی'), findsOneWidget);
    await tester.tap(find.text('صدور مجدد کد دعوت دستی'));
    await tester.pumpAndSettle();
    expect(repo.writes.single['endpoint'], 'invite_account');
    expect(repo.writes.single['channels'], ['manual']);
    await tester.tap(find.text('بستن'));
    await tester.pumpAndSettle();
    repo.pending = false;
    await tester.pumpWidget(screen(const ValueKey('active')));
    await tester.pumpAndSettle();
    expect(find.text('در انتظار فعال‌سازی'), findsNothing);
    expect(find.text('صدور مجدد کد دعوت دستی'), findsNothing);
    expect(find.text('تحویل دعوت‌نامه و فعال‌سازی'), findsNothing);
  });

  testWidgets(
      'applying profile previews merged rights without saving automatically',
      (tester) async {
    final repo = Repo();
    await tester.pumpWidget(app(OfficeAccountDetails(
        company: 'دفتر الف', employee: 'EMP', repository: repo)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دسترسی‌ها'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حسابدار').last);
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    final accessScroll = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
    expect(find.text('اعمال الگوی ذخیره‌شده'), findsNothing);
    final save = find.text('ذخیره دسترسی‌ها');
    await tester.scrollUntilVisible(save, 160, scrollable: accessScroll);
    await Scrollable.ensureVisible(tester.element(save), alignment: .45);
    await tester.pumpAndSettle();
    await tester.tap(save.hitTestable());
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    expect(find.text('بازبینی تغییر مجوزها'), findsOneWidget);
    await tester.tap(find.text('تأیید تغییرات'));
    await tester.pumpAndSettle();
    expect(repo.writes.single['profile'], 'PROFILE');
    expect(repo.writes.single['profile_operation'], 'apply');
    expect(repo.writes.single['grants'], {
      'Account': ['read'],
      'Journal Entry': ['read', 'create']
    });
    expect(tester.takeException(), isNull);
  });

}

void registerAccountStateTests() {
  testWidgets('account state requires a reason and refreshes from the server',
      (tester) async {
    final repo = Repo()..canManageState = true;
    await tester.pumpWidget(app(OfficeAccountDetails(
      company: 'دفتر الف',
      employee: 'EMP',
      repository: repo,
    )));
    await tester.pumpAndSettle();
    final disable = find.widgetWithText(OutlinedButton, 'غیرفعال‌سازی حساب');
    await tester.ensureVisible(disable);
    await tester.tap(disable);
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'تأیید');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'پایان دسترسی');
    await tester.pump();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(repo.writes.single['action'], 'disable');
    expect(repo.writes.single['reason'], 'پایان دسترسی');
    expect(find.text('فعال‌سازی مجدد حساب'), findsOneWidget);
  });
}

void registerRepresentationTests() {
  testWidgets('representation requires a server-approved row and a reason',
      (tester) async {
    final repo = Repo()
      ..people = [
        {
          'name': 'EMP-1',
          'employee_name': 'صبا تستی',
          'user_id': 'saba@example.com',
          'account_status': 'active',
          'can_represent': true
        },
        {
          'name': 'EMP-2',
          'employee_name': 'بدون نشست',
          'account_status': 'no_account',
          'can_represent': false
        },
      ];
    (String, String, String)? selected;
    await tester.pumpWidget(app(RepositoryProvider.value(
      value:
          PersonnelRepresentationLauncher((_, office, employee, reason) async {
        selected = (office, employee, reason);
      }),
      child: OfficeUsersPage(company: 'دفتر الف', repository: repo),
    )));
    await tester.pumpAndSettle();
    expect(find.byTooltip('گزینه‌های بدون نشست'), findsNothing);
    await tester.tap(find.byTooltip('گزینه‌های صبا تستی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ورود به نمایندگی از پرسنل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ورود و اقدام به نمایندگی'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    await tester.enterText(
        find.byType(TextFormField), 'پیگیری درخواست کارتابل');
    await tester.tap(find.text('ورود و اقدام به نمایندگی'));
    await tester.pumpAndSettle();
    expect(selected, ('دفتر الف', 'EMP-1', 'پیگیری درخواست کارتابل'));
  });
}

void registerCatalogTreeTests() {
  testWidgets('shared catalog adds edits and removes rows at three levels',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = Repo()
      ..layout = {'modules': [], 'version': 'initial', 'editable': true};
    Future<void> tap(Finder target) async {
      if (target.evaluate().isNotEmpty) {
        await Scrollable.ensureVisible(tester.element(target), alignment: .45);
        await tester.pumpAndSettle();
      }
      await tester.tap(target.hitTestable());
      await tester.pumpAndSettle();
    }

    Future<void> name(String value) async {
      final input = find.widgetWithText(TextFormField, 'نام ردیف');
      await tester.enterText(input, value);
      await tap(find.text('تأیید'));
    }

    await tester.pumpWidget(
        app(AccessProfilesPage(company: 'دفتر الف', repository: repo)));
    await tester.pumpAndSettle();
    await tap(find.byTooltip('مدیریت کاتالوگ مشترک'));
    await tap(find.text('افزودن ماژول'));
    await name('مکاتبات');
    await tap(find.text('مکاتبات'));
    await tap(find.text('افزودن سند'));
    await name('نامه');
    await tap(find.text('نامه'));
    await tap(find.text('افزودن جزئیات سند'));
    await name('پیوست');
    await tap(find.byTooltip('گزینه‌های پیوست'));
    await tap(find.text('ویرایش نام'));
    await name('پیوست نامه');
    await tap(find.byTooltip('گزینه‌های پیوست نامه'));
    await tap(find.text('حذف ردیف'));
    await tap(find.text('حذف'));
    await tap(find.text('افزودن جزئیات سند'));
    await name('تاریخ نامه');
    expect(repo.writes, isEmpty);
    await tap(find.text('ذخیره کاتالوگ'));
    expect(repo.writes.single['endpoint'], 'save_catalog_layout');
    expect(repo.writes.single['version'], 'initial');
    final savedModule = (repo.layout!['modules'] as List).single as Map;
    final savedDocument = (savedModule['children'] as List).single as Map;
    expect((savedDocument['children'] as List).single['title'], 'تاریخ نامه');
    await tap(find.text('پروفایل جدید'));
    expect(find.byTooltip('مدیریت کاتالوگ مشترک'), findsNothing);
    await selectFocusedResource(tester, 'نامه');
    expect(find.byType(Checkbox), findsNothing); // Display-only rows grant no capability.
    expect(tester.takeException(), isNull);
  });
}

void registerOfficeSummaryTests() {
  testWidgets('actual units, including empty units, filter before pagination',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = Repo()
      ..departments = [
        {'name': 'dept1', 'title': 'پژوهش', 'count': 1},
        {'name': 'dept2', 'title': 'حقوقی', 'count': 0},
      ]
      ..people = [
        for (var index = 0; index < 50; index++)
          {'name': 'user$index', 'employee_name': 'کارمند', 'department': 'sales'},
        {'name': 'last', 'employee_name': 'شخص صفحه دوم', 'department': 'dept1'},
      ];
    await tester.pumpWidget(
        app(OfficeUsersPage(company: 'دفتر الف', repository: repo)));
    await tester.pumpAndSettle();
    final tiles = ['', 'dept1', 'dept2']
        .map((group) => find.byKey(ValueKey('office-group:$group')));
    final sizes = tiles.map(tester.getSize).toSet();
    expect(sizes, hasLength(1));
    expect(find.text('۰ نفر'), findsWidgets);
    await tester.tap(find.text('پژوهش'));
    await tester.pumpAndSettle();
    expect(repo.reads.last['department'], 'dept1');
    expect(repo.reads.last['start'], 0);
    expect(find.text('شخص صفحه دوم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void registerProfileFilterTests() {
  testWidgets('profile filter applies and clears in the bottom sheet',
      (tester) async {
    final repo = Repo()
      ..people = [
        {
          'name': 'EMP1',
          'employee_name': 'سارا احمدی',
          'department': 'مالی',
          'account_status': 'active',
          'profile': 'PROFILE',
          'user_id': 'sara@example.com'
        },
        {
          'name': 'EMP2',
          'employee_name': 'علی احمدی',
          'department': 'مالی',
          'account_status': 'no_account',
          'profile': null
        },
      ];
    await tester.pumpWidget(
        app(OfficeUsersPage(company: 'دفتر الف', repository: repo)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فیلتر'));
    await tester.pumpAndSettle();
    expect(find.text('فیلتر پرسنل'), findsOneWidget);
    await tester.tap(find.text('همه پروفایل‌ها'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حسابدار').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعمال فیلتر'));
    await tester.pumpAndSettle();
    expect(find.text('سارا احمدی'), findsOneWidget);
    expect(find.text('علی احمدی'), findsNothing);
    await tester.tap(find.text('فیلتر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('پاک‌کردن فیلتر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعمال فیلتر'));
    await tester.pumpAndSettle();
    expect(find.text('علی احمدی'), findsOneWidget);
    expect(repo.writes, isEmpty);
  });
}

void registerProfileFieldTests() {
  for (final width in [320.0, 390.0, 430.0]) {
  testWidgets(
        'matrix supported unchecked differs from dash and collapse preserves grants $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final grants = <String, List<String>>{
        'Journal Entry': ['read']
      };
      await tester.pumpWidget(app(StatefulBuilder(
          builder: (_, update) => Scaffold(
                  body: ListView(children: [
                AccessPermissionMatrix(
                    catalog: catalog,
                    grants: grants,
                    onChanged: () => update(() {})),
              ])))));
      await expandMatrix(tester);
      expect(find.byKey(const ValueKey('grant:Journal Entry:delete')),
          findsOneWidget);
      expect(
          tester
              .widget<Checkbox>(
                  find.byKey(const ValueKey('grant:Journal Entry:delete')))
              .value,
          false);
      expect(find.byKey(const ValueKey('grant:Account:create')), findsNothing);
      expect(find.text('—'), findsNWidgets(3));
      await tester.tap(find.byKey(const ValueKey('grant:Journal Entry:write')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ثبت حسابداری'));
      await tester.pumpAndSettle();
      expect(grants['Journal Entry'], containsAll(['read', 'write']));
      expect(grants['Account'], isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'create account uses masked HR contacts and independent channels $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = Repo()
        ..specialized = width == 390
        ..email = 'sara@example.com';
      await tester.pumpWidget(app(OfficeAccountCreate(
          company: 'دفتر الف',
          repository: repo,
          people: const [
            {
              'name': 'EMP',
              'employee_name': 'سارا احمدی',
              'user_id': null,
              'contact_methods': ['mobile']
            },
          ])));
      expect(find.text('پروفایل دسترسی'), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سارا احمدی').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'sara_ahmadi');
      if (width == 390) {
        final profile = find.byType(DropdownButtonFormField<String>);
        await tester.ensureVisible(profile);
        await tester.tap(profile);
        await tester.pumpAndSettle();
        await tester.tap(find.text('حسابدار').last);
        await tester.pumpAndSettle();
        expect(find.text('برداشتن پروفایل و ویرایش اختصاصی'),
            findsOneWidget);
        expect(repo.writes, isEmpty);
      }
      await tester.scrollUntilVisible(find.text('۰۹۱ *** ۰۰۰۰'), 220,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('۰۹۱ *** ۰۰۰۰'), findsOneWidget);
      expect(find.text('s***@example.com'), findsOneWidget);
      for (final label in [
        'ارسال پیامک',
        'ارسال ایمیل',
        'تحویل دستی کد یک‌بارمصرف'
      ]) {
        final tile = find.widgetWithText(CheckboxListTile, label);
        await Scrollable.ensureVisible(tester.element(tile), alignment: .5);
        await tester.pumpAndSettle();
        expect(tile.hitTestable(), findsOneWidget);
        await tester.tap(tile.hitTestable());
        await tester.pumpAndSettle();
      }
      await tester.tap(find.widgetWithText(FilledButton, 'بررسی و ایجاد حساب'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'ایجاد حساب'));
      await tester.pumpAndSettle();
      expect(repo.writes.first, {
        'endpoint': 'create_account',
        'username': 'sara_ahmadi',
        'channels': ['mobile', 'email', 'manual'],
        'employee': 'EMP',
        'company': 'دفتر الف',
        if (width == 390) ...{
          'profile': 'PROFILE',
          'profile_revision': 'stamp',
          'action_permissions': [actionGrant],
          'grants': {
            'Journal Entry': ['read', 'create']
          },
        },
      });
      expect(repo.writes.last['channels'], ['mobile', 'email', 'manual']);
      expect(find.textContaining('ارسال ناموفق'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('profile name required save explicit and editor restores values',
      (tester) async {
    final repo = Repo();
    await tester.pumpWidget(
        app(AccessProfilesPage(company: 'دفتر الف', repository: repo)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('پروفایل جدید'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'بررسی و ذخیره')).onPressed, isNull);
    expect(repo.writes, isEmpty);
    await tester.enterText(find.byType(TextFormField).first, 'جدید');
    await tester.tap(find.text('بررسی و ذخیره'));
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    await tester.tap(find.text('تأیید تغییرات'));
    await tester.pumpAndSettle();
    expect(repo.writes.single['title'], 'جدید');
    await tester.tap(find.text('حسابدار'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'حسابدار');
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(repo.writes.length, 1);
    expect(tester.takeException(), isNull);
  });
}

void registerOfficeSwitchTests() {
  testWidgets('late profile list cannot replace the new office',
      (tester) async {
    final repo = DelayedOfficeProfiles();
    var office = 'دفتر قبلی';
    late StateSetter switchOffice;
    await tester.pumpWidget(app(StatefulBuilder(builder: (context, setState) {
      switchOffice = setState;
      return AccessProfilesPage(company: office, repository: repo);
    })));
    await tester.pump();
    switchOffice(() => office = 'دفتر الف');
    await tester.pumpAndSettle();
    expect(find.text('حسابدار'), findsWidgets);
    repo.old.complete({
      'profiles': [
        {'name': 'OLD', 'title': 'پروفایل دفتر قبلی'}
      ],
    });
    await tester.pumpAndSettle();
    expect(find.text('پروفایل دفتر قبلی'), findsNothing);
    expect(find.text('حسابدار'), findsWidgets);
  });
}

void registerExplicitTemplateTests() {
  testWidgets('profile action change saves the template, not an account',
      (tester) async {
    final repo = Repo()..specialized = true;
    await tester.pumpWidget(
        app(AccessProfilesPage(company: 'دفتر الف', repository: repo)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حسابدار').first);
    await tester.pumpAndSettle();
    await selectFocusedResource(tester, 'کنترل و نظارت');
    await tester.ensureVisible(find.textContaining('عملیات تخصصی ·'));
    final check = find.byKey(const ValueKey('focused-action:$actionGrant'));
    await tester.ensureVisible(check);
    expect(tester.widget<CheckboxListTile>(check).value, isTrue);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    await tester.tap(find.text('بررسی و ذخیره'));
    await tester.pumpAndSettle();
    expect(find.text('تأیید تغییر الگوی مجوز'), findsOneWidget);
    expect(find.textContaining('حذف: تعیین تکلیف'), findsOneWidget);
    await tester.tap(find.text('تأیید'));
    await tester.pumpAndSettle();
    expect(repo.writes.single['endpoint'], 'save_profile');
    expect(repo.writes.single['action_permissions'], isEmpty);
    expect(repo.writes.single['modified'], 'stamp');
    expect(tester.takeException(), isNull);
  });
}

void registerNativeActionTests() {
  testWidgets('native HR submission is an independent matrix control', (tester) async {
    final grants = <String, List<String>>{'Attendance': ['read']};
    await tester.pumpWidget(app(StatefulBuilder(
        builder: (_, update) => Scaffold(body: ListView(children: [
          AccessPermissionMatrix(
            catalog: const [{
              'module': 'منابع انسانی', 'doctype': 'Attendance', 'title': 'حضور و غیاب',
              'actions': ['read', 'create', 'write', 'submit', 'cancel'], 'details': [],
            }], grants: grants, onChanged: () => update(() {})),
        ])))));
    await tester.tap(find.text('منابع انسانی'));
    await tester.pumpAndSettle();
    const create = ValueKey('grant:Attendance:create');
    const submit = ValueKey('grant:Attendance:submit');
    await tester.tap(find.byKey(create));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(find.byKey(submit)).selected, isFalse);
    await tester.tap(find.byKey(submit));
    await tester.pumpAndSettle();
    expect(grants['Attendance'], unorderedEquals(['read', 'create', 'submit']));
    expect(find.byKey(const ValueKey('grant:Attendance:delete')), findsNothing);
  });
}

void registerTemplatePreviewTests() {
  for (final width in [320.0, 390.0, 430.0]) {
  testWidgets('specialized account copy waits for confirmation at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 840);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repo()..specialized = true;
      await tester.pumpWidget(app(OfficeAccountDetails(
        company: 'دفتر الف',
        employee: 'EMP',
        repository: repo,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('دسترسی‌ها'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حسابدار').last);
      await tester.pumpAndSettle();
      final accessScroll = find
          .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
          .last;
      await tester.scrollUntilVisible(find.text('کنترل و نظارت'), 160,
          scrollable: accessScroll);
      await Scrollable.ensureVisible(tester.element(find.text('کنترل و نظارت')), alignment: .45);
      await tester.pumpAndSettle();
      await tester.tap(find.text('کنترل و نظارت').hitTestable());
      await tester.pumpAndSettle();
      final check = find.byKey(const ValueKey(actionGrant));
      expect(tester.widget<CheckboxListTile>(check).onChanged, isNull);
      expect(tester.widget<CheckboxListTile>(check).value, isTrue);
      expect(repo.writes, isEmpty);
      final save = find.text('ذخیره دسترسی‌ها');
      await tester.scrollUntilVisible(save, 160, scrollable: accessScroll);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.writes, isEmpty);
      expect(find.text('تأیید تغییر دسترسی حساب'), findsOneWidget);
      for (final name in ['سند حسابداری', 'تعیین تکلیف']) {
        expect(find.descendant(of: find.byType(AlertDialog),
            matching: find.textContaining(name)), findsOneWidget);
      }
      await tester.tap(find.text('ادامه ویرایش'));
      await tester.pumpAndSettle();
      expect(repo.writes, isEmpty);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأیید'));
      await tester.pumpAndSettle();
      expect(repo.writes.single['profile_revision'], 'stamp');
      expect(repo.writes.single['action_permissions'], [actionGrant]);
      expect(repo.writes.single['action_request_key'], isA<String>());
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'accountant example is an unsaved editable preview not an assignment',
      (tester) async {
    final repo = Repo();
    await tester.pumpWidget(app(AccessProfileEditor(
        company: 'دفتر الف',
        repository: repo,
        catalog: catalog,
        example: const {
          'title': 'حسابدار',
          'description': 'بدون حذف',
          'grants': {
            'Journal Entry': ['read', 'create', 'write'],
            'Account': ['read']
          }
        })));
    expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'حسابدار');
    await expandMatrix(tester);
    expect(
        tester
            .widget<Checkbox>(
                find.byKey(const ValueKey('grant:Journal Entry:delete')))
            .value,
        false);
    expect(repo.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
