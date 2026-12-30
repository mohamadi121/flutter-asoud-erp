import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/auth/capabilities.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/theme/asoud_tile_colors.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import 'ledger_page.dart';
import 'trial_balance_page.dart';

import '../../../hr/data/hr_management_reports_repository.dart';
import '../../../hr/presentation/pages/hr_management_reports_page.dart';

/// Only real, authorized pages are shown; HR and finance are independent.
class ReportsHubPage extends StatefulWidget {
  const ReportsHubPage({this.company, super.key});
  final String? company;

  @override
  State<ReportsHubPage> createState() => _ReportsHubPageState();
}

class _ReportsHubPageState extends State<ReportsHubPage> {
  late Future<Capabilities> _financial = _loadFinancial();
  late final FrappeApiClient? _client = context.read<FrappeApiClient?>();
  String? get _company => widget.company ??
      (_client is FrappeClient ? _client.queueOffice : null);
  HrManagementReportsRepository? _repository;
  late Future<ManagementRow> _hr = _loadHr();

  Future<Capabilities> _loadFinancial() =>
      capabilitiesOf(context, company: _company);

  Future<ManagementRow> _loadHr() async {
    final client = _client;
    final company = _company;
    if (client == null || company == null || company.isEmpty || !client.isAuthenticated) {
      _repository = null;
      return {};
    }
    final repository = HrManagementReportsRepository(client, company);
    if (!repository.isCurrent) {
      _repository = null;
      return {};
    }
    _repository = repository;
    return repository.load();
  }

  @override
  void didUpdateWidget(covariant ReportsHubPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company) {
      _financial = _loadFinancial();
      _hr = _loadHr();
    }
  }

  void _open(Widget page) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AsoudHeader(title: 'گزارش‌ها', subtitle: 'گزارش‌های دفتر'),
    body: SafeArea(
      child: _client?.isAuthenticated == false
          ? const ComingSoonState(description: 'گزارش‌ها در پیش‌نمایش آفلاین در دسترس نیستند.')
          : FutureBuilder<Capabilities>(
        future: _financial,
        builder: (context, financial) => FutureBuilder<ManagementRow>(
          future: _hr,
          builder: (context, hr) {
            final financeLoading = financial.connectionState != ConnectionState.done;
            final hrLoading = hr.connectionState != ConnectionState.done;
            final finance = !financeLoading && financial.data?.canSeeReports == true;
            final repository = _repository;
            final human = !hrLoading && repository != null && repository.isCurrent &&
                hr.hasData && hasHrReports(hr.data!);
            if (!finance && !human && (financeLoading || hrLoading)) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!finance && !human && !financial.hasError && !hr.hasError) {
              return const EmptyState(icon: Icons.lock_outline_rounded,
                title: 'دسترسی به گزارش‌ها',
                description: 'برای این حساب دسترسی به گزارش‌های دفتر تعریف نشده است.');
            }
            if (!finance && !human) {
              return ErrorState(failure: financial.error ?? hr.error!,
                onRetry: () => setState(() {
                  _financial = _loadFinancial(); _hr = _loadHr();
                }));
            }
            return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
              if (human) _ReportCard(
                title: 'گزارش‌های منابع انسانی',
                description: 'آمار پرسنل، سررسیدها و گزارش‌های عملیاتی مجاز',
                icon: Icons.people_outline_rounded, color: AsoudTileColors.base,
                onTap: () {
                  if (repository.isCurrent) {
                    _open(HrManagementReportsPage(repository: repository));
                  } else {
                    setState(() => _hr = _loadHr());
                  }
                },
              ),
              if (finance) ...[
                _ReportCard(title: 'دفتر کل',
                  description: 'گردش یک حساب با مانده افتتاحیه و اختتامیه',
                  icon: Icons.menu_book_rounded, color: AsoudTileColors.base,
                  onTap: () => _open(LedgerPage(title: 'دفتر کل', company: _company))),
                _ReportCard(title: 'تراز آزمایشی',
                  description: 'مانده بدهکار و بستانکار همه حساب‌ها در یک دوره',
                  icon: Icons.balance_rounded, color: AsoudTileColors.base,
                  onTap: () => _open(TrialBalancePage(company: _company))),
              ],
              if (financeLoading || hrLoading)
                const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
              if ((!financeLoading && financial.hasError) || (!hrLoading && hr.hasError)) TextButton(
                onPressed: () => setState(() {
                  _financial = _loadFinancial(); _hr = _loadHr();
                }), child: const Text('دریافت دوباره گزارش‌های در دسترس نیست')),
            ]);
          },
        ),
      ),
    ),
  );
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Colors.white,
        child: ListTile(
          onTap: onTap,
          leading: AsoudIconBox(icon: icon, color: color),
          title: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AsoudColors.muted)),
          trailing: const Icon(Icons.chevron_left_rounded),
        ),
      );
}
