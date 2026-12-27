import 'dart:async';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const summary = {
  'actual_minutes': 600,
  'required_minutes': 480,
  'excess_minutes': 120,
  'approved_minutes': 90,
  'unapproved_minutes': 30,
  'deficit_minutes': 0,
  'review_days': 1,
  'unprocessed_days': 1,
  'partial': true
};

class Photos extends Fake implements PersonnelRepository {
  String? requested;
  bool fail = false;
  @override
  Future<Map<String, dynamic>> record(String id) async {
    requested = id;
    if (fail) throw StateError('image unavailable');
    return {
      'file':
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgaPj/HwAEggJ/59habAAAAABJRU5ErkJggg=='
    };
  }
}

class Files extends Fake implements PersonnelFileRepository {
  String? photo;
  bool fail = false;
  String? opened;
  (String?, String?)? range;
  Completer<Map<String, dynamic>>? pending;
  Map<String, dynamic> response(String company) => {
        'state': 'ok',
        'company': company,
        'total': 1,
        'work_summary': summary,
        'departments': [
          {'name': 'dept', 'department_name': 'منابع انسانی'}
        ],
        'rows': [
          {
            'id': 'EMP-1',
            'display_name': company == 'A' ? 'علی احمدی' : 'رضا اکبری',
            'effective_personnel_number': '0017',
            'department': 'منابع انسانی',
            'photo_record': photo,
            'work_summary': summary
          }
        ]
      };
  @override
  Future<Map<String, dynamic>> attendanceDirectory(
    String company, {
    required String fromDate,
    required String toDate,
    int start = 0,
    String query = '',
    String? department,
    bool reviewOnly = false,
  }) async {
    if (fail) throw StateError('network failed');
    if (company == 'A' && pending != null) return pending!.future;
    return response(company);
  }

  @override
  Future<AttendancePage> attendance(String profileId,
      {String? fromDate, String? toDate, int start = 0, String? query, String dayFilter = 'all'}) async {
    opened = profileId;
    range = (fromDate, toDate);
    return AttendancePage.fromJson({
      'state': 'ok',
      'from_date': fromDate,
      'to_date': toDate,
      'company': 'A',
      'can_request': false,
      'work_summary': summary,
      'rows': [],
      'total': 0
    });
  }
}

Widget app(Files files, Photos photos, {String company = 'A'}) => MaterialApp(
    theme: AsoudTheme.light,
    home: PersonnelAttendanceManagementPage(
        company: company, repository: files, photoRepository: photos));

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'monthly RTL report opens existing dossier attendance at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final files = Files(), photos = Photos();
      await tester.pumpWidget(app(files, photos));
      await tester.pumpAndSettle();
      expect(find.text('علی احمدی'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      expect(find.textContaining('جمع ناقص'), findsOneWidget);
      await tester.tap(find.text('علی احمدی'));
      await tester.pumpAndSettle();
      expect(files.opened, 'EMP-1');
      expect(files.range!.$1, isNotNull);
      expect(files.range!.$2, isNotNull);
      expect(find.text('حضور و غیاب و کارکرد'), findsOneWidget);
      expect(find.textContaining('ثبت درخواست به نام این پرسنل مجاز نیست'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('new office wins over a late previous office response',
      (tester) async {
    final files = Files()..pending = Completer(), photos = Photos();
    await tester.pumpWidget(app(files, photos));
    await tester.pump();
    await tester.pumpWidget(app(files, photos, company: 'B'));
    await tester.pumpAndSettle();
    files.pending!.complete(files.response('A'));
    await tester.pumpAndSettle();
    expect(find.text('رضا اکبری'), findsOneWidget);
    expect(find.text('علی احمدی'), findsNothing);
  });

  testWidgets('network failure shows retry without zero totals',
      (tester) async {
    final files = Files()..fail = true, photos = Photos();
    await tester.pumpWidget(app(files, photos));
    await tester.pumpAndSettle();
    expect(find.text('تلاش دوباره'), findsOneWidget);
    expect(find.text('۰:۰۰'), findsNothing);
    files.fail = false;
    await tester.tap(find.text('تلاش دوباره'));
    await tester.pumpAndSettle();
    expect(find.text('علی احمدی'), findsOneWidget);
  });

  testWidgets('private portrait failure uses the person icon', (tester) async {
    final files = Files()..photo = 'native:File:portrait',
        photos = Photos()..fail = true;
    await tester.pumpWidget(app(files, photos));
    await tester.pumpAndSettle();
    expect(photos.requested, 'native:File:portrait');
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    expect(find.text('عا'), findsNothing);
  });

  testWidgets('real portrait is circular and refresh follows a changed reference', (tester) async {
    final files = Files()..photo = 'native:File:first', photos = Photos();
    await tester.pumpWidget(app(files, photos));
    await tester.pumpAndSettle();
    expect(photos.requested, 'native:File:first');
    expect(find.byType(Image), findsOneWidget);
    expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.cover);
    expect(find.ancestor(of: find.byType(Image), matching: find.byType(ClipOval)), findsOneWidget);
    files.photo = 'native:File:replacement';
    await tester.tap(find.byTooltip('جست‌وجو'));
    await tester.pumpAndSettle();
    expect(photos.requested, 'native:File:replacement');
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
