import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../../domain/entities/ledger_report.dart';
import '../../domain/entities/trial_balance.dart';
import '../../domain/repositories/reports_repository.dart';

class FrappeReportsRepository implements ReportsRepository {
  const FrappeReportsRepository(this._client);
  final FrappeApiClient? _client;

  Future<dynamic> _call(String method, Map<String, dynamic> data) async {
    final client = _client;
    if (client == null || !client.isAuthenticated) {
      throw const ApiException(kind: ApiFailureKind.unauthenticated,
          message: 'برای دریافت گزارش وارد حساب کاربری شوید.');
    }
    return client.callAsoudMethod(method, data: data);
  }

  @override
  Future<TrialBalanceReport> getTrialBalance(
      {required String company,
      required DateTime fromDate,
      required DateTime toDate,
      String? account}) async {
    final raw = await _call(
      'asoud_erp.api.v1.report.trial_balance',
      {
        'company': company,
        'from_date': _date(fromDate),
        'to_date': _date(toDate),
        if (account?.isNotEmpty ?? false) 'account': account
      },
    );
    final response = _map(raw);
    final rows = ((response['rows'] as List?) ?? const [])
        .map((value) => _trialRow(Map<String, dynamic>.from(value as Map)))
        .toList();
    final totals = _trialRow(
        Map<String, dynamic>.from(response['totals'] as Map),
        account: 'جمع کل');
    return TrialBalanceReport(rows: rows, totals: totals,
        currency: response['currency']?.toString());
  }

  @override
  Future<LedgerReport> getLedger(
      {required String company,
      required DateTime fromDate,
      required DateTime toDate,
      required String account,
      String? partyType,
      String? party}) async {
    final raw = await _call(
      'asoud_erp.api.v1.report.general_ledger',
      {
        'company': company,
        'from_date': _date(fromDate),
        'to_date': _date(toDate),
        'account': account,
        if (partyType?.isNotEmpty ?? false) 'party_type': partyType,
        if (party?.isNotEmpty ?? false) 'party': party,
      },
    );
    final response = _map(raw);
    final entries = ((response['entries'] as List?) ?? const []).map((value) {
      final row = Map<String, dynamic>.from(value as Map);
      return LedgerEntry(
        date: _parseDate(row['posting_date']),
        account: row['account']?.toString() ?? '',
        voucherType: row['voucher_type']?.toString() ?? '',
        voucherNo: row['voucher_no']?.toString() ?? '',
        description: row['remarks']?.toString() ?? '',
        party: row['party']?.toString() ?? '',
        debit: _number(row['debit']),
        credit: _number(row['credit']),
        balance: _number(row['balance']),
      );
    }).toList();
    // An older server at its row cap cannot guarantee the totals are complete.
    if (response['truncated'] == null && entries.length >= 5000) {
      throw const ApiException.protocol();
    }
    return LedgerReport(
      openingBalance: _number(response['opening_balance']),
      entries: entries,
      totalDebit: _number(response['total_debit']),
      totalCredit: _number(response['total_credit']),
      closingBalance: _number(response['closing_balance']),
      currency: response['currency']?.toString(),
      truncated: response['truncated'] == true,
      totalRows: response['total_rows'] == null ? null : _number(response['total_rows']).toInt(),
    );
  }

  static Map<String, dynamic> _map(Object? value) =>
      Map<String, dynamic>.from(value! as Map);
  static double _number(Object? value) {
    final parsed = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
    if (parsed == null || !parsed.isFinite) throw const ApiException.protocol();
    return parsed;
  }

  static DateTime _parseDate(Object? value) {
    final raw = value?.toString() ?? '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null || _date(parsed) != raw) throw const ApiException.protocol();
    return parsed;
  }
  static String _date(DateTime value) =>
      value.toIso8601String().split('T').first;
  static TrialBalanceRow _trialRow(Map<String, dynamic> row,
          {String? account}) =>
      TrialBalanceRow(
        account: account ?? row['account']?.toString() ?? '',
        openingDebit: _number(row['opening_debit']),
        openingCredit: _number(row['opening_credit']),
        periodDebit: _number(row['period_debit']),
        periodCredit: _number(row['period_credit']),
        closingDebit: _number(row['closing_debit']),
        closingCredit: _number(row['closing_credit']),
      );
}
