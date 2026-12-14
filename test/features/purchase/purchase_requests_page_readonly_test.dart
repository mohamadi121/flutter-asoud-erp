import 'package:asoud_erp/features/purchase/domain/purchase_request.dart';
import 'package:asoud_erp/features/purchase/domain/purchase_request_repository.dart';
import 'package:asoud_erp/features/purchase/presentation/pages/purchase_requests_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements PurchaseRequestRepository {
  _Repository(this.requests);

  final List<PurchaseRequestSummary> requests;

  @override
  Future<List<PurchaseRequestSummary>> list(String company) async => requests;

  @override
  Future<PurchaseRequestOptions> options(String company) async =>
      const PurchaseRequestOptions();

  @override
  Future<PurchaseRequestResult> create({
    required String company,
    required String subject,
    required DateTime scheduleDate,
    required List<PurchaseRequestLine> items,
  }) =>
      throw UnimplementedError();
}

Widget _page(List<PurchaseRequestSummary> requests) =>
    RepositoryProvider<PurchaseRequestRepository>.value(
      value: _Repository(requests),
      child: MaterialApp(
        locale: const Locale('fa'),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const PurchaseRequestsPage(company: 'شرکت نمونه'),
      ),
    );

final _items = [
  PurchaseRequestSummary(
    name: 'MAT-PRE-0001',
    status: 'در انتظار تأیید',
    scheduleDate: DateTime(2026, 12, 1),
    workflowInstance: 'WFI-0001',
  ),
  PurchaseRequestSummary(
    name: 'MAT-PRE-0002',
    status: 'در انتظار ارسال',
    scheduleDate: DateTime(2026, 12, 2),
    localOnly: true,
  ),
];

void main() {
  testWidgets('existing requests are listed and the list is read-only',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_page(_items));
    await tester.pumpAndSettle();

    expect(find.text('MAT-PRE-0001'), findsOneWidget);
    expect(find.text('MAT-PRE-0002'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('درخواست جدید'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the empty state invites no request creation', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_page(const []));
    await tester.pumpAndSettle();

    expect(find.text('هنوز درخواست خریدی ثبت نکرده‌اید.'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('درخواست جدید'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}