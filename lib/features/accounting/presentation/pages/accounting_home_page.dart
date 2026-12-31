import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/auth/capabilities.dart';
import '../../../../core/network/frappe_client.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/theme/asoud_tile_colors.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/coming_soon_badge.dart';
import '../../../../core/widgets/states.dart';
import '../../../reports/presentation/pages/ledger_page.dart';
import '../../../reports/presentation/pages/trial_balance_page.dart';
import 'chart_setup_page.dart';
import 'detail_groups_page.dart';
import '../../../parties/presentation/pages/party_management_page.dart';

class AccountingHomePage extends StatefulWidget {
  const AccountingHomePage({this.company, super.key});
  final String? company;

  @override
  State<AccountingHomePage> createState() => _AccountingHomePageState();
}

class _AccountingHomePageState extends State<AccountingHomePage> with WidgetsBindingObserver {
  late Future<Capabilities> _access;
  StreamSubscription<bool>? _scope;
  String? get company => widget.company;

  Future<Capabilities> _load() {
    final client = context.read<FrappeApiClient?>();
    return client == null ? Future.value(Capabilities.none) : loadCapabilities(client, company: company);
  }

  void _refresh() {
    if (mounted) setState(() => _access = _load());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final client = context.read<FrappeApiClient?>();
    _scope = (client is FrappeClient ? client.accessChanges : client?.authenticationChanges)?.listen((_) => _refresh());
    _access = _load();
  }

  @override
  void didUpdateWidget(covariant AccountingHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != company) _access = _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scope?.cancel();
    super.dispose();
  }

  /// Rows whose feature is not implemented yet (bug #11). They are shown
  /// dimmed with a «به‌زودی» badge instead of an inert chevron.
  static const _comingSoon = {
    'سند حسابداری',
    'مرور حساب‌ها',
    'گزارش‌های مالی',
  };

  @override
  Widget build(BuildContext context) {
    const actions = [
      ('سند حسابداری', Icons.receipt_long_rounded, AsoudTileColors.base),
      ('سرفصل حساب‌ها', Icons.account_tree_rounded, AsoudTileColors.base),
      ('تراز آزمایشی', Icons.balance_rounded, AsoudTileColors.base),
      ('دفتر کل', Icons.menu_book_rounded, AsoudTileColors.base),
      ('مرور حساب‌ها', Icons.manage_search_rounded, AsoudTileColors.base),
      ('گزارش‌های مالی', Icons.analytics_rounded, AsoudTileColors.base),
      ('گروه تفصیلی شناور', Icons.hub_outlined, AsoudTileColors.base),
      ('مدیریت اشخاص', Icons.people_alt_outlined, AsoudTileColors.base),
    ];
    return Scaffold(
      appBar: const AsoudHeader(
          title: 'حسابداری', subtitle: 'عملیات و گزارش‌های مالی دفتر'),
      body: SafeArea(
          child: FutureBuilder<Capabilities>(
            key: ObjectKey(_access),
            future: _access,
            builder: (context, access) {
              if (access.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (access.hasError) return ErrorState(failure: access.error!, onRetry: _refresh);
              return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
            const Text('حسابداری تعهدی',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            const Text('مبتنی بر استانداردهای حسابداری ایران',
                style: TextStyle(color: AsoudColors.muted)),
            const SizedBox(height: 22),
            ...actions.map((action) {
              final comingSoon = _comingSoon.contains(action.$1);
              final report = action.$1 == 'تراز آزمایشی' || action.$1 == 'دفتر کل';
              final reportDenied = report && context.read<FrappeApiClient?>() != null &&
                  access.data?.canSeeReports != true;
              final partiesDenied = action.$1 == 'مدیریت اشخاص' &&
                  (company == null || access.data?.canReadParties != true);
              final chartDenied = action.$1 == 'سرفصل حساب‌ها' &&
                  access.data?.canReadChart != true && access.data?.canCreateChart != true;
              final groupsDenied = action.$1 == 'گروه تفصیلی شناور' &&
                  (company == null || access.data?.canReadDetailGroups != true);
              if (!comingSoon && (reportDenied || partiesDenied || chartDenied || groupsDenied)) {
                return const SizedBox.shrink();
              }
              final VoidCallback? onTap = comingSoon || reportDenied || partiesDenied || chartDenied || groupsDenied
                  ? null
                  : action.$1 == 'سرفصل حساب‌ها' && company != null
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  ChartSetupPage(company: company!, capabilities: access.data!)))
                      : action.$1 == 'تراز آزمایشی'
                      ? () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => TrialBalancePage(company: company)),
                          )
                      : action.$1 == 'دفتر کل'
                          ? () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        LedgerPage(title: 'دفتر کل', company: company)),
                              )
                          : action.$1 == 'گروه تفصیلی شناور'
                          ? () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => DetailGroupsPage(canManage: access.data!.canManageDetailGroups),
                                ),
                              )
                          : action.$1 == 'مدیریت اشخاص'
                              ? () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => PartyManagementPage(
                                        company: company,
                                      ),
                                    ),
                                  )
                              : null;
              final enabled = onTap != null;
              return Card(
                elevation: 0,
                color: Colors.white,
                child: ListTile(
                  enabled: enabled,
                  leading: AsoudIconBox(
                      icon: action.$2,
                      color: enabled ? action.$3 : AsoudTileColors.disabled),
                  title: Text(action.$1,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: enabled ? null : AsoudColors.muted)),
                  trailing: comingSoon
                      ? const ComingSoonBadge(
                          fontSize: 10,
                          padding:
                              EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        )
                      : enabled
                          ? const Icon(Icons.chevron_left_rounded)
                          : null,
                  onTap: onTap,
                ),
              );
            }),
          ]);
            })),
    );
  }
}
