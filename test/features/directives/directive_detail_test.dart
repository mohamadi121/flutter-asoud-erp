import 'package:asoud_erp/features/directives/data/directive_repository.dart';
import 'package:asoud_erp/features/directives/domain/directive_models.dart';
import 'package:asoud_erp/features/directives/presentation/directive_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements DirectiveRepository {
  bool failReports = true;
  @override
  Future<DirectiveDetail> getDirective(String company, String id) async =>
      DirectiveDetail(
        id: id,
        company: company,
        number: 'D-1',
        subject: 'دستور بررسی',
        body: 'شرح دستور',
        priority: 'Medium',
        priorityLabel: 'عادی',
        status: 'در حال انجام',
        isDraft: false,
        issuer: const DirectivePerson(id: 'manager', name: 'مدیر'),
        currentUserId: 'manager',
        today: DateTime.now(),
        allowedActions: {},
        attachments: [],
        allowTransfer: false,
        allReportsApproved: false,
        transferChoices: [],
        confidential: true,
        progress: 50,
        executors: const [
          DirectiveExecutor(
              person: DirectivePerson(id: 'user', name: 'مجری'),
              status: 'در حال انجام',
              isPrimary: true,
              overdue: false,
              progress: 50)
        ],
      );

  @override
  Future<DirectivePage<DirectiveReport>> reports(String company, String id,
      {String? cursor, String? author}) async {
    if (failReports) throw StateError('report unavailable');
    return const DirectivePage(items: []);
  }

  @override
  Future<DirectivePage<DirectiveHistory>> history(String company, String id,
          {String? cursor}) async =>
      const DirectivePage(items: [
        DirectiveHistory(
            action: 'مشاهده دستور',
            actor: 'مجری',
            createdAt: '2026-12-29T10:00:00+03:30',
            description: 'رویداد مستقل',
            reference: '')
      ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'directive detail retains details and history when reports fail at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
          home: DirectiveDetailPage(
              company: 'office', id: 'directive', repository: _Repository())));
      await tester.pumpAndSettle();
      expect(find.text('دستور بررسی'), findsOneWidget);
      expect(find.text('محرمانه'), findsOneWidget);
      expect(find.textContaining('میانگین مجریان فعال'), findsOneWidget);
      expect(find.text('شروع کار'), findsNothing);
      await tester.tap(find.text('سوابق'));
      await tester.pumpAndSettle();
      expect(find.text('رویداد مستقل'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
