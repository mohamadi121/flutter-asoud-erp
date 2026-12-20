import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_repository.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_settings_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_members_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'secretariat_details_page_test.dart' as directory;

const capture = ValueKey('secretariat-members-capture');

class MembersFixture extends directory.Fixture
    implements SecretariatMembershipRepository {
  final people = <String, String>{'a': 'سارا احمدی', 'b': 'علی رضایی'};
  final membershipStatus = <String, String>{};
  Completer<Map>? pendingList;
  bool failAdd = false;

  Map<String, dynamic> person(String id) => {
        'id': id,
        'title': people[id],
        'code': 'EMP-001',
        'unit': 'منابع انسانی',
        'designation': 'کارشناس',
        'account': id == 'a' ? 'none' : 'disabled',
      };

  @override
  Future<Map> membership(String method, String company, String id,
      [Map<String, dynamic> fields = const {}]) async {
    expect(company, directory.initialOffice);
    expect(id, 'internal-a');
    final search = fields['search'] as String? ?? '';
    switch (method) {
      case 'list_members':
        if (pendingList != null) return pendingList!.future;
        final filter = fields['status'];
        final items = [
          for (final entry in membershipStatus.entries)
            if ((filter == 'all' || filter == entry.value) &&
                people[entry.key]!.contains(search))
              {
                ...person(entry.key),
                'status': entry.value,
                'modified': '2026-11-27 10:00:00',
                'reasons': <String>[
                  entry.key == 'a' ? 'none' : 'disabled',
                  if (entry.value == 'Ended') 'ended',
                ],
              },
        ];
        final active =
            membershipStatus.values.where((s) => s == 'Active').length;
        return {
          'secretariat': {
            ...row(company),
            'company_name': company,
            'primary_active': false,
            'can_manage': true,
          },
          'items': items,
          'total': items.length,
          'counts': {
            'total': membershipStatus.length,
            'active': active,
            'ended': membershipStatus.length - active,
          },
        };
      case 'list_candidates':
        return {
          'items': [
            for (final id in people.keys)
              if (!membershipStatus.containsKey(id) &&
                  people[id]!.contains(search))
                person(id),
          ],
        };
      case 'add_members':
        if (failAdd) throw 'ذخیره آزمایشی ناموفق بود.';
        final ids = (fields['employees'] as List).cast<String>();
        membershipStatus.addEntries(ids.map((id) => MapEntry(id, 'Active')));
        return {'added': ids.length};
      case 'end_membership':
      case 'reactivate_membership':
        membershipStatus[fields['member_id'] as String] =
            method == 'end_membership' ? 'Ended' : 'Active';
        return {};
      case 'get_history':
        return {
          'events': [
            {
              'event': 'created',
              'actor': 'مدیر دفتر',
              'at': '2026-11-27 10:00:00',
              'after': 'Active',
            },
          ],
        };
      default:
        throw StateError(method);
    }
  }
}

void main() {
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  Future<void> screenshot(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('ASOUD_SECRETARIAT_CAPTURE')) return;
    await tester.runAsync(() async {
      final boundary =
          tester.renderObject<RenderRepaintBoundary>(find.byKey(capture));
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('../runtime-checks/secretariat-members-$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> mount(WidgetTester tester, Widget page, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1050);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
      theme: AsoudTheme.light,
      builder: (_, child) => RepaintBoundary(
        key: capture,
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: page,
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label).last;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'membership from settings, selection, status and history at $width',
        (tester) async {
      final fixture = MembersFixture();
      await mount(
          tester,
          SecretariatSettingsPage(
            company: directory.initialOffice,
            currentOffice: ValueNotifier(directory.initialOffice),
            repository: fixture,
          ),
          width);
      await tap(tester, 'مدیریت اعضا');
      expect(find.text('هنوز عضوی ثبت نشده است.'), findsOneWidget);
      await screenshot(tester, 'empty-${width.toInt()}');
      await tap(tester, 'افزودن عضو جدید');
      await screenshot(tester, 'candidates-${width.toInt()}');
      await tap(tester, 'سارا احمدی');
      await tester.enterText(find.byType(TextField), 'علی');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tap(tester, 'علی رضایی');
      await screenshot(tester, 'selected-${width.toInt()}');
      fixture.failAdd = true;
      await tap(tester, 'افزودن ۲ عضو');
      expect(fixture.membershipStatus, isEmpty);
      expect(find.text('افزودن ۲ عضو'), findsOneWidget);
      fixture.failAdd = false;
      await tap(tester, 'افزودن ۲ عضو');
      expect(fixture.membershipStatus, {'a': 'Active', 'b': 'Active'});
      expect(find.text('سارا احمدی'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await screenshot(tester, 'list-${width.toInt()}');
      if (width == 390) {
        expect(find.textContaining('فاقد حساب کاربری'), findsOneWidget);
        await screenshot(tester, 'no-account');
        await tester
            .ensureVisible(find.textContaining('وضعیت حساب: حساب غیرفعال'));
        await screenshot(tester, 'disabled-account');
      }
      final end = find.text('پایان عضویت').first;
      await tester.ensureVisible(end);
      await tester.tap(end);
      await tester.pumpAndSettle();
      if (width == 390) await screenshot(tester, 'end-confirm');
      await tap(tester, 'تأیید');
      expect(fixture.membershipStatus['a'], 'Ended');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      if (width == 390) await screenshot(tester, 'after-end');
      await tap(tester, 'پایان‌یافته');
      expect(find.text('علی رضایی'), findsNothing);
      if (width == 390) await screenshot(tester, 'ended-filter');
      await tap(tester, 'جزئیات عضویت');
      if (width == 390) await screenshot(tester, 'details');
      await tap(tester, 'مشاهده تاریخچه عضویت');
      expect(find.text('انجام‌دهنده: مدیر دفتر'), findsOneWidget);
      if (width == 390) await screenshot(tester, 'history');
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      await tap(tester, 'فعال‌سازی مجدد');
      if (width == 390) await screenshot(tester, 'reactivate-confirm');
      await tap(tester, 'تأیید');
      expect(fixture.membershipStatus['a'], 'Active');
      await tap(tester, 'فعال');
      if (width == 390) await screenshot(tester, 'active-filter');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('late membership response disappears on office switch',
      (tester) async {
    final fixture = MembersFixture()..membershipStatus['a'] = 'Active';
    final response = await fixture.membership('list_members',
        directory.initialOffice, 'internal-a', {'status': 'all'});
    final pending = Completer<Map>();
    fixture.pendingList = pending;
    final office = ValueNotifier(directory.initialOffice);
    addTearDown(office.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1050);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
        home: SecretariatMembersPage(
            company: directory.initialOffice,
            id: 'internal-a',
            title: 'دبیرخانه مرکزی',
            repository: fixture,
            currentOffice: office)));
    office.value = directory.otherOffice;
    pending.complete(response);
    await tester.pumpAndSettle();
    expect(find.textContaining('دفتر جاری تغییر کرده'), findsOneWidget);
    expect(find.text('سارا احمدی'), findsNothing);
  });
}
