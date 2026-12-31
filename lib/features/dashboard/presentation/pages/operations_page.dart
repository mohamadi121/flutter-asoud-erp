import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/auth/capabilities.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/offline/offline_sync_service.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../../accounting/presentation/pages/accounting_home_page.dart';
import '../../../base_setup/presentation/pages/base_accounting_setup_page.dart';
import '../../../hr/presentation/pages/hr_home_page.dart';
import '../../../secretariats/data/secretariat_repository.dart';
import '../../../secretariats/presentation/secretariat_home_page.dart';
import '../../data/operations_repository.dart';
import '../../domain/entities/erp_module.dart';

const _catalog = {
  OperationsModule.hr: ErpModule(
    title: 'منابع انسانی',
    icon: Icons.people_outline_rounded,
    color: AsoudColors.primary,
  ),
  OperationsModule.secretariat: ErpModule(
    title: 'دبیرخانه',
    icon: Icons.mail_outline_rounded,
    color: Color(0xFF087F88),
  ),
  OperationsModule.finance: ErpModule(
    title: 'مالی و حسابداری',
    icon: Icons.account_balance_wallet_outlined,
    color: AsoudColors.purple,
  ),
};

class OperationsPage extends StatefulWidget {
  const OperationsPage({
    required this.company,
    this.preview = false,
    this.financeNeedsSetup = false,
    super.key,
  });

  final String company;
  final bool preview;
  final bool financeNeedsSetup;

  @override
  State<OperationsPage> createState() => _OperationsPageState();
}

class _OperationsPageState extends State<OperationsPage> with WidgetsBindingObserver {
  final _search = TextEditingController();
  late Future<Set<OperationsModule>> _access;
  bool _opening = false;
  StreamSubscription<bool>? _scope;

  bool get _preview =>
      widget.preview &&
      context.read<FrappeApiClient?>()?.isAuthenticated != true;

  Future<Set<OperationsModule>> _load() async {
    if (_preview) {
      return {OperationsModule.hr, OperationsModule.finance};
    }
    return OperationsRepository(context.read<FrappeApiClient>())
        .available(widget.company)
        .timeout(const Duration(seconds: 8));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final client = context.read<FrappeApiClient?>();
    _scope = (client is FrappeClient ? client.accessChanges : client?.authenticationChanges)?.listen((_) {
      if (mounted) unawaited(_refresh());
    });
    _access = _load();
  }

  @override
  void didUpdateWidget(covariant OperationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company || oldWidget.preview != widget.preview) {
      _search.clear();
      _access = _load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scope?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final pending = _load();
    setState(() {
      _access = pending;
    });
    try {
      await pending;
    } catch (_) {
      // FutureBuilder distinguishes a failed access check from an empty list.
    }
  }

  Future<void> _open(OperationsModule id) async {
    if (_opening) return;
    _opening = true;
    final requestedCompany = widget.company;
    try {
      final access = await _load();
      if (!mounted || requestedCompany != widget.company) return;
      setState(() {
        _access = Future.value(access);
      });
      if (!access.contains(id)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('دسترسی به این ماژول تغییر کرده است.')),
        );
        return;
      }
      final company = widget.company;
      final setupAllowed = id == OperationsModule.finance && widget.financeNeedsSetup &&
          (_preview || (await loadCapabilities(context.read<FrappeApiClient>(), company: company)).canManageOfficeStructure);
      if (!mounted || requestedCompany != widget.company) return;
      final page = switch (id) {
        OperationsModule.hr => HrHomePage(company: company, offlinePreview: _preview),
        OperationsModule.secretariat => SecretariatHomePage(
            company: company,
            repository:
                ServerSecretariatRepository(context.read<FrappeApiClient>()),
            syncService: context.read<OfflineSyncService?>(),
          ),
        OperationsModule.finance when setupAllowed =>
          BaseAccountingSetupPage(
              officeName: company, offlinePreview: _preview),
        OperationsModule.finance => AccountingHomePage(company: company),
      };
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => page));
      if (mounted) await _refresh();
    } catch (error, stack) {
      if (mounted) {
        final failure = Future<Set<OperationsModule>>.error(error, stack);
        failure.ignore();
        setState(() {
          _access = failure;
        });
      }
    } finally {
      _opening = false;
    }
  }

  static String _normalize(String text) => text
      .trim()
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll(RegExp(r'[\s\u200c]+'), ' ');

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          bottom: false,
          child: Material(
            color: AsoudColors.background,
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
                children: [
                  const Row(
                    children: [
                      Chip(label: Text('مرکز عملیات')),
                      Spacer(),
                      Flexible(
                        child: Text('آسود ERP',
                            style: TextStyle(
                                color: AsoudColors.primary,
                                fontSize: 20,
                                fontWeight: FontWeight.w900)),
                      ),
                      SizedBox(width: 8),
                      AsoudIconBox(
                          icon: Icons.layers_outlined,
                          color: AsoudColors.primary,
                          size: 38),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Row(
                    children: [
                      AsoudIconBox(
                          icon: Icons.grid_view_rounded,
                          color: AsoudColors.primary,
                          size: 48),
                      SizedBox(width: 10),
                      Expanded(
                          child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('عملیات',
                              style: TextStyle(
                                  color: AsoudColors.text,
                                  fontSize: 23,
                                  fontWeight: FontWeight.w900)),
                          Text('دسترسی به ماژول‌های سازمانی آسود',
                              style: TextStyle(
                                  color: AsoudColors.muted, fontSize: 12)),
                        ],
                      )),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_preview) ...[
                    const Text('پیش‌نمایش آفلاین',
                        style: TextStyle(color: AsoudColors.muted)),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'جست‌وجوی نام ماژول...',
                      suffixIcon: _search.text.isEmpty
                          ? const Icon(Icons.search)
                          : IconButton(
                              tooltip: 'پاک کردن جست‌وجو',
                              onPressed: () => setState(_search.clear),
                              icon: const Icon(Icons.close),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(color: AsoudColors.border),
                  FutureBuilder<Set<OperationsModule>>(
                    key: ObjectKey(_access),
                    future: _access,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.hasError) {
                        return ErrorState(
                            failure: snapshot.error!, onRetry: _refresh);
                      }
                      final allowed =
                          snapshot.data ?? const <OperationsModule>{};
                      final query = _normalize(_search.text);
                      final results = _catalog.entries
                          .where((item) =>
                              allowed.contains(item.key) &&
                              _normalize(item.value.title).contains(query))
                          .toList();
                      return Column(
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                                query.isEmpty
                                    ? 'تمام ماژول‌ها'
                                    : 'نتایج جست‌وجو',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900)),
                            trailing: Text(
                                '${toPersianDigits(results.length)} ماژول'),
                          ),
                          if (results.isEmpty)
                            EmptyState(
                              icon: Icons.grid_view_outlined,
                              title: query.isEmpty
                                  ? 'ماژول مجازی در دسترس نیست'
                                  : 'ماژولی پیدا نشد',
                              description: query.isEmpty
                                  ? 'برای این حساب در دفتر جاری ماژولی در دسترس نیست.'
                                  : 'نام دیگری را جست‌وجو کنید.',
                            )
                          else
                            LayoutBuilder(builder: (context, constraints) {
                              final width = constraints.maxWidth;
                              final scale =
                                  MediaQuery.textScalerOf(context).scale(12) /
                                      12;
                              return GridView.count(
                                crossAxisCount: width < 255
                                    ? 2
                                    : width < 560
                                        ? 3
                                        : (width / 138).floor().clamp(4, 8),
                                mainAxisExtent:
                                    100.0 + (scale - 1).clamp(0.0, 2.0) * 28,
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                shrinkWrap: true,
                                primary: false,
                                physics: const NeverScrollableScrollPhysics(),
                                children: [
                                  for (final item in results)
                                    _ModuleTile(
                                        module: item.value,
                                        onTap: () => _open(item.key)),
                                ],
                              );
                            }),
                          const SizedBox(height: 16),
                          const Text('نمایش ماژول‌ها براساس سطح دسترسی کاربر',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: AsoudColors.muted, fontSize: 12)),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.module, required this.onTap});

  final ErpModule module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: AsoudColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AsoudColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AsoudIconBox(icon: module.icon, color: module.color, size: 42),
                const SizedBox(height: 6),
                Flexible(
                  child: Text(module.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AsoudColors.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      )),
                ),
              ],
            ),
          ),
        ),
      );
}
