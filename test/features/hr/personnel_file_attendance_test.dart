import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/asoud_form.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Shapes copied from the server contract of `get_attendance` and of documents.
Map<String, dynamic> _attendance(String state) => {
      'state': state,
      'from_date': '2026-12-16',
      'to_date': '2026-12-23',
      'start': 0,
      'page_length': 50,
      'total': state == 'ok' ? 1 : 0,
      'overtime': {'state': 'not_configured', 'value': null},
      'summary': state == 'ok'
          ? {'present': 1, 'absent': 0, 'late_entries': 1}
          : null,
      'rows': [
        if (state == 'ok')
          {
            'date': '2026-12-20',
            'status': 'Present',
            'status_label': 'حاضر',
            'late_entry': true,
            'early_exit': false,
            'in_time': '2026-12-20 08:05:00',
            'out_time': null,
            'checkins': <dynamic>[],
          }
      ],
    };

class _People extends Fake implements PersonnelRepository {
  @override
  void dispose() {}
  @override
  bool get localDemo => false;
  @override
  Future<List<Map<String, dynamic>>> localImportCandidates() async => [];
}

class _Files extends Fake implements PersonnelFileRepository {
  _Files(this.state);
  final String state;
  final calls = <(String?, String?)>[];

  @override
  Future<PersonnelFile> file(String profileId) async => PersonnelFile.fromJson({
        'profile_id': profileId,
        'header': {'name': 'امیر', 'linked': true},
        'detail': {
          'profile': {'id': profileId, 'display_name': 'امیر'},
          'records': <dynamic>[],
          'revision': 'r1',
          'can_edit': false,
        },
        'cards': {
          'attendance': {'state': 'ok', 'absent': 1, 'late_entries': 2, 'early_exits': 0}
        },
      });

  @override
  Future<AttendancePage> attendance(String profileId,
      {String? fromDate, String? toDate, int start = 0, String? query, String dayFilter = 'all'}) async {
    calls.add((fromDate, toDate));
    return AttendancePage.fromJson(_attendance(state));
  }
}

Future<_Files> _open(WidgetTester tester, String state, double width) async {
  tester.view.physicalSize = Size(width, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final files = _Files(state);
  await tester.pumpWidget(MaterialApp(
    theme: AsoudTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!)),
    home: PersonnelDetailPage(
        id: 'PARTY-1', repository: _People(), fileRepository: files),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('غیبت و تأخیر'));
  await tester.pumpAndSettle();
  return files;
}

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('attendance shows real records and searches a range at $width',
        (tester) async {
      final files = await _open(tester, 'ok', width);
      expect(find.textContaining('حاضر'), findsWidgets);
      await tester.tap(find.textContaining('· حاضر'));
      await tester.pumpAndSettle();
      expect(find.text('ورود پردازش‌شده · ۰۸:۰۵'), findsOneWidget);
      expect(find.textContaining('خروج پردازش‌شده'), findsNothing);
      expect(find.textContaining('تأخیر در ورود'), findsWidgets);
      expect(find.text('اضافه‌کاری: راه‌اندازی نشده'), findsOneWidget);
      tester
          .widgetList<AsoudFormDateField>(find.byType(AsoudFormDateField))
          .first
          .controller
          .text = '2026-12-01';
      await tester.tap(find.text('اعمال بازه و جست‌وجو'));
      await tester.pumpAndSettle();
      expect(files.calls, [(null, null), ('2026-12-01', '2026-12-23')]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no attendance and no access read differently', (tester) async {
    await _open(tester, 'not_recorded', 390);
    expect(find.text('هنوز سابقه‌ای ثبت نشده است'), findsOneWidget);
  });

  testWidgets('refused attendance is not shown as empty', (tester) async {
    await _open(tester, 'not_permitted', 390);
    expect(find.text('دسترسی مجاز نیست'), findsOneWidget);
    expect(find.text('هنوز سابقه‌ای ثبت نشده است'), findsNothing);
  });

  test('a missing score is not zero', () {
    expect(personnelScoreLabel(null), 'امتیاز ثبت نشده');
    expect(personnelScoreLabel(0), '۰');
    expect(personnelScoreLabel(87.5), '۸۷.۵');
  });

  test('document rows carry the new keys and an older row still parses', () {
    final row = PersonnelDocument.fromJson({
      'id': 'ref:contract:C1',
      'source': 'contract',
      'source_label': 'قرارداد',
      'read_only': true,
      'download': null,
      'versions': [
        {'id': 'native:File:1', 'filename': 'one.pdf', 'replaced_by': 'Administrator'}
      ],
    });
    expect((row.readOnly, row.source, row.download), (true, 'contract', null));
    expect(row.versions.single.filename, 'one.pdf');
    final downloadable = PersonnelDocument.fromJson({
      'download': {
        'method': 'asoud_erp.api.v1.personnel.get_record',
        'args': {'name': 'x'}
      }
    });
    expect(downloadable.download!.args, {'name': 'x'});
    final old = PersonnelDocument.fromJson({'id': 'D1'});
    expect((old.readOnly, old.versions.isEmpty, old.download), (false, true, null));
  });
}
