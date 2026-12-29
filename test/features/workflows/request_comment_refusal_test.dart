import 'dart:async';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/utils/failure_message.dart';
import 'package:asoud_erp/features/workflows/data/generic_request_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/widgets/request_comments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements GenericRequestRepository {
  @override
  Object get attachmentContext => 0;
  @override
  Stream<bool> get attachmentChanges => const Stream<bool>.empty();}

Future<void> _pump(WidgetTester tester, _Repo repo, double width) async {
  await tester.binding.setSurfaceSize(Size(width, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    theme: AsoudTheme.light,
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: Scaffold(
      body: SingleChildScrollView(
        child: RequestCommentsThread(
            repository: repo, requestName: 'REQ-1', enabled: true),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a refused add shows the shared Persian denial, not raw text',
      (tester) async {
    for (final width in [320.0, 390.0]) {
      final repo = _Repo();
      when(() => repo.comments(any())).thenAnswer((_) async => const []);
      when(() => repo.addComment(any(), any())).thenThrow(
          // The server's MASKED/NONE refusal: a permission error.
          const ApiException(
              kind: ApiFailureKind.forbidden,
              message: 'افزودن نظر به این درخواست برای شما مجاز نیست.'));
      await _pump(tester, repo, width);
      await tester.enterText(
          find.byKey(const ValueKey('request-comment-input')), 'نظر من');
      await tester.tap(find.byTooltip('ارسال نظر'));
      await tester.pumpAndSettle();
      // The refusal is routed through failureMessage: the standard denial
      // sentence, never the raw client 403 text or an ApiException.
      expect(find.text(forbiddenFailureMessage), findsOneWidget);
      expect(find.textContaining('ApiException'), findsNothing);
      // The comment was not added and the text stays for a retry.
      expect(
          tester
              .widget<TextField>(
                  find.byKey(const ValueKey('request-comment-input')))
              .controller!
              .text,
          'نظر من');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a NONE viewer sees the denied state, not an empty list',
      (tester) async {
    final repo = _Repo();
    when(() => repo.comments(any())).thenThrow(
        const ApiException(
            kind: ApiFailureKind.forbidden,
            message: 'مشاهدهٔ این درخواست برای شما مجاز نیست.'));
    await _pump(tester, repo, 390);
    // The denied state is shown (no retry, since retrying will not grant
    // access), never an empty-looking list that implies «no comments».
    expect(find.text('دسترسی محدود است'), findsOneWidget);
    expect(find.text('دریافت نظرات ممکن نشد؛ تلاش دوباره'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
