import 'package:asoud_erp/features/reports/domain/entities/ledger_report.dart';
import 'package:asoud_erp/features/reports/domain/entities/trial_balance.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/features/reports/data/repositories/frappe_reports_repository.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

void main() {
  test('ledger uses shared authenticated session and preserves full totals', () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    when(() => client.callAsoudMethod('asoud_erp.api.v1.report.general_ledger',
        data: any(named: 'data'))).thenAnswer((_) async => {
      'opening_balance': '25.50', 'entries': [], 'total_debit': '100.25',
      'total_credit': 30, 'closing_balance': '95.75',
      'total_rows': 5001, 'truncated': true, 'currency': 'USD',
    });
    final result = await FrappeReportsRepository(client).getLedger(
        company: 'Office A', fromDate: DateTime(2026, 1, 1),
        toDate: DateTime(2026, 1, 2), account: 'Cash');
    expect(result.closingBalance, 95.75);
    expect(result.totalRows, 5001);
    expect(result.truncated, isTrue);
    expect(result.currency, 'USD');
    verify(() => client.callAsoudMethod('asoud_erp.api.v1.report.general_ledger',
        data: {'company': 'Office A', 'from_date': '2026-01-01',
          'to_date': '2026-01-02', 'account': 'Cash'})).called(1);
  });

  test('unauthenticated reports never call the server', () async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(false);
    await expectLater(FrappeReportsRepository(client).getLedger(
        company: 'Office A', fromDate: DateTime(2026, 1, 1),
        toDate: DateTime(2026, 1, 2), account: 'Cash'), throwsA(isA<ApiException>()));
    verifyNever(() => client.callAsoudMethod(any(), data: any(named: 'data')));
  });

  test('trial balance detects equal period turnover', () {
    const totals = TrialBalanceRow(
      account: 'جمع کل',
      openingDebit: 100,
      openingCredit: 100,
      periodDebit: 500,
      periodCredit: 500,
      closingDebit: 600,
      closingCredit: 600,
    );
    expect(const TrialBalanceReport(rows: [], totals: totals).periodIsBalanced, isTrue);
  });

  test('ledger report preserves server closing balance', () {
    final report = LedgerReport(
      openingBalance: 100,
      entries: [
        LedgerEntry(
          date: DateTime(2026, 7, 16),
          account: 'Cash',
          voucherType: 'Journal Entry',
          voucherNo: 'JV-1',
          description: 'دریافت',
          debit: 50,
          credit: 0,
          balance: 150,
        ),
      ],
      totalDebit: 50,
      totalCredit: 0,
      closingBalance: 150,
    );
    expect(report.closingBalance, 150);
  });
}
