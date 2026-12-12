import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/offline/local_record.dart';
import '../../../core/offline/offline_sync_service.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_repository.dart';
import 'create_secretariat_page.dart';
import 'secretariat_details_page.dart';

class SecretariatsPage extends StatefulWidget {
  const SecretariatsPage(
      {required this.company, required this.repository, this.syncService, super.key});
  final String? company;
  final SecretariatRepository repository;
  final OfflineSyncService? syncService;

  @override
  State<SecretariatsPage> createState() => _SecretariatsPageState();
}

class _SecretariatsPageState extends State<SecretariatsPage> {
  final search = TextEditingController();
  Timer? debounce;
  SecretariatStatus status = SecretariatStatus.all;
  SecretariatPageData? data;
  List<SecretariatEntry> items = [];
  Object? error, pageError;
  bool loading = true, paging = false;
  bool refreshing = false;
  int request = 0;
  late final officeContext = ValueNotifier(company);
  bool detailsOpen = false;
  List<LocalRecord> pending = [];
  StreamSubscription<void>? syncChanges;
  String get company => widget.company?.trim() ?? '';

  @override
  void initState() {
    super.initState();
    officeContext.value = company;
    syncChanges = widget.syncService?.changes.listen((_) {
      if (widget.syncService?.isSyncing == false) unawaited(_reloadPending(afterSync: true));
    });
    unawaited(load());
  }

  @override
  void didUpdateWidget(covariant SecretariatsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company?.trim() == widget.company?.trim()) return;
    // The route is a sibling of this page. Defer notifying it until this build ends.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) officeContext.value = company;
    });
    ++request;
    debounce?.cancel();
    data = null;
    items = [];
    pending = [];
    error = pageError = null;
    paging = false;
    reset();
  }

  @override
  void dispose() {
    debounce?.cancel();
    unawaited(syncChanges?.cancel());
    search.dispose();
    officeContext.dispose();
    super.dispose();
  }

  Future<void> load({bool more = false, bool keepRows = false}) async {
    if (company.isEmpty) return;
    final start = more ? data?.nextStart : 0;
    if (start == null ||
        (more &&
            (loading || paging || refreshing || debounce?.isActive == true))) {
      return;
    }
    debounce?.cancel();
    final ticket = ++request;
    if (!more) unawaited(_reloadPending());
    final previousSize = items.length;
    setState(() {
      paging = more;
      refreshing = keepRows;
      loading = !more && !keepRows;
      error = pageError = null;
    });
    try {
      var page = await widget.repository.list(
          company: company,
          status: status,
          search: search.text.trim(),
          start: start);
      if (!mounted || request != ticket) return;
      if (more && page.offline) {
        // Do not append a cached first page to a previously loaded online list.
        unawaited(load());
        return;
      }
      final rows = [...page.items];
      while (keepRows && rows.length < previousSize && page.nextStart != null) {
        page = await widget.repository.list(
            company: company,
            status: status,
            search: search.text.trim(),
            start: page.nextStart!);
        if (!mounted || request != ticket) return;
        if (page.offline) {
          unawaited(load());
          return;
        }
        rows.addAll(page.items);
      }
      setState(() {
        data = page;
        items = [if (more) ...items, ...rows];
      });
    } catch (failure) {
      if (!mounted || request != ticket) return;
      setState(() {
        if (more && failureCanRetry(failure)) {
          pageError = failure;
        } else {
          error = failure;
          data = null;
          items = [];
        }
      });
    } finally {
      if (mounted && request == ticket) {
        setState(() => loading = paging = refreshing = false);
      }
    }
  }

  void reset() {
    search.clear();
    status = SecretariatStatus.all;
    unawaited(load());
  }

  void later(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _reloadPending({bool afterSync = false}) async {
    final repository = widget.repository;
    final office = company;
    if (repository is! SecretariatOutboxRepository || office.isEmpty) return;
    try {
      final rows = await (repository as SecretariatOutboxRepository).pendingCreates(office);
      if (!mounted || company != office) return;
      final completed = pending.isNotEmpty && rows.length < pending.length;
      setState(() => pending = rows);
      if (afterSync && completed) unawaited(load(keepRows: true));
    } catch (_) {
      // Outbox storage availability is independent of the server list.
    }
  }

  Future<void> openCreate() async {
    final creator = widget.repository;
    final office = company;
    if (creator is! SecretariatCreateRepository || office.isEmpty) return;
    final result = await Navigator.of(context).push<SecretariatCreateResult>(MaterialPageRoute(
      builder: (_) => CreateSecretariatPage(
          company: office, repository: creator as SecretariatCreateRepository,
          offline: data?.offline == true),
    ));
    if (!mounted || company != office || result == null) return;
    later(result == SecretariatCreateResult.queued
        ? 'روی دستگاه ذخیره شد؛ در انتظار ارسال به سرور است.'
        : 'دبیرخانه با موفقیت ایجاد شد.');
    await load();
  }

  Future<void> openDetails(SecretariatEntry entry) async {
    final reader = widget.repository;
    final office = company;
    if (detailsOpen ||
        office.isEmpty ||
        reader is! SecretariatDetailsRepository) {
      return;
    }
    detailsOpen = true;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => ValueListenableBuilder<String>(
          valueListenable: officeContext,
          builder: (_, current, __) => SecretariatDetailsPage(
            key: ValueKey(current),
            company: office,
            officeIsCurrent: current == office,
            currentOffice: officeContext,
            onUpdated: () {
              if (mounted && company == office) unawaited(load(keepRows: true));
            },
            id: entry.id,
            repository: reader as SecretariatDetailsRepository,
          ),
        ),
      ));
    } finally {
      detailsOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final header = AsoudHeader(
      title: 'دبیرخانه‌ها',
      subtitle:
          company.isEmpty ? 'تنظیمات سازمان' : 'تنظیمات سازمان · $company',
      action: const AsoudIconBox(
          icon: Icons.domain_outlined, color: AsoudColors.primary),
    );
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      backgroundColor: AsoudColors.background,
      appBar: PreferredSize(
          preferredSize: header.preferredSize,
          child: ColoredBox(color: AsoudColors.surface, child: header)),
      body: SafeArea(
        top: false,
        child: company.isEmpty
            ? const Center(
                child: EmptyState(
                icon: Icons.domain_outlined,
                title: 'دفتر کار انتخاب نشده است.',
                description: 'از «دفترهای من» یک دفتر کار انتخاب کنید.',
              ))
            : error != null
                ? Center(
                    child: ErrorState(
                        failure: switch (error) {
                          ApiException(kind: ApiFailureKind.validation) =>
                            failureDetail(error),
                          _ => error!,
                        },
                        onRetry: failureCanRetry(error)
                            ? () => unawaited(load())
                            : null))
                : data == null
                    ? const Center(
                        child: CircularProgressIndicator(
                            semanticsLabel: 'در حال دریافت دبیرخانه‌ها'))
                    : RefreshIndicator(
                        onRefresh: load,
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverPadding(
                                padding:
                                    const EdgeInsets.fromLTRB(14, 12, 14, 0),
                                sliver: SliverToBoxAdapter(child: controls())),
                            if (loading)
                              const SliverToBoxAdapter(
                                  child: LinearProgressIndicator(
                                      semanticsLabel: 'در حال به‌روزرسانی'))
                            else if (items.isEmpty && !data!.offline)
                              SliverToBoxAdapter(
                                  child: Padding(
                                      padding: const EdgeInsets.only(top: 24),
                                      child: EmptyState(
                                        icon: Icons.domain_outlined,
                                        title: data!.counts[
                                                    SecretariatStatus.all] ==
                                                0
                                            ? 'هنوز دبیرخانه‌ای تعریف نشده است.'
                                            : 'دبیرخانه‌ای یافت نشد.',
                                        description: data!.counts[
                                                    SecretariatStatus.all] ==
                                                0
                                            ? 'دبیرخانه‌های تعریف‌شده برای شرکت‌های مجاز اینجا نمایش داده می‌شوند.'
                                            : 'عبارت جست‌وجو یا فیلترها را تغییر دهید.',
                                        primaryActionLabel: data!.counts[
                                                    SecretariatStatus.all] ==
                                                0
                                            ? null
                                            : 'پاک‌کردن فیلترها',
                                        onPrimaryAction: reset,
                                      )))
                            else
                              SliverPadding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                sliver: SliverList.builder(
                                    itemCount: items.length,
                                    itemBuilder: (_, index) => _SecretariatCard(
                                          entry: items[index],
                                          color: _cardColors[
                                              index % _cardColors.length],
                                          onTap: () => data!.offline
                                              ? later('بازکردن جزئیات به اتصال سرور نیاز دارد.')
                                              : unawaited(openDetails(items[index])),
                                        )),
                              ),
                            if (paging)
                              const SliverToBoxAdapter(
                                  child: LinearProgressIndicator())
                            else if (!loading && pageError != null)
                              SliverToBoxAdapter(
                                  child: ErrorState(
                                      failure: pageError!,
                                      onRetry: () =>
                                          unawaited(load(more: true))))
                            else if (!loading && data!.nextStart != null)
                              SliverToBoxAdapter(
                                  child: Center(
                                      child: TextButton(
                                          onPressed: () =>
                                              unawaited(load(more: true)),
                                          child: const Text(
                                              'نمایش موارد بیشتر')))),
                            const SliverToBoxAdapter(
                                child: SizedBox(height: 16)),
                          ],
                        ),
                      ),
      ),
    ));
  }

  Widget controls() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (data!.offline) ...[
          Text(data!.cached
              ? 'آفلاین — آخرین فهرست دریافت‌شده، بدون اطلاعات پرسنلی'
              : 'فهرست سرور در دسترس نیست؛ می‌توانید ثبت جدید را برای ارسال ذخیره کنید.'),
          TextButton(onPressed: () => unawaited(load()), child: const Text('تلاش دوباره')),
        ],
        for (final row in pending)
          ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: Text(row.payload['title'] as String? ?? 'دبیرخانه جدید'),
            subtitle: Text(row.status == LocalSyncStatus.syncFailed
                ? (row.lastError ?? 'ارسال پذیرفته نشد؛ این ثبت روی دستگاه محفوظ است.')
                : 'در انتظار ارسال به سرور'),
          ),
        if (!data!.offline || data!.cached)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final value in SecretariatStatus.values) ...[
            if (value != SecretariatStatus.all) const SizedBox(width: 7),
            Expanded(
                child: _StatChip(
                    value: value,
                    count: data!.counts[value]!,
                    selected: status == value,
                    onTap: () {
                      if (status == value) return;
                      status = value;
                      unawaited(load());
                    })),
          ],
        ]),
        if (data!.canCreate && !loading) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => unawaited(openCreate()),
            icon: const Icon(Icons.add),
            label: const Text('ایجاد دبیرخانه جدید'),
            style: FilledButton.styleFrom(
                backgroundColor: AsoudColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(46)),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: search,
          maxLength: 120,
          decoration: const InputDecoration(
              hintText: 'جست‌وجو بر اساس نام یا کد...',
              counterText: '',
              prefixIcon: Icon(Icons.search),
              filled: true,
              fillColor: AsoudColors.surface,
              border: OutlineInputBorder()),
          onChanged: (_) {
            debounce?.cancel();
            debounce = Timer(
                const Duration(milliseconds: 300), () => unawaited(load()));
          },
        ),
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(children: [
              const Expanded(
                  child: Text('فهرست دبیرخانه‌ها',
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AsoudColors.text))),
              if (!loading && (!data!.offline || data!.cached))
                Text('${toPersianDigits(data!.total)} دبیرخانه',
                    style: const TextStyle(
                        fontSize: 12, color: AsoudColors.muted)),
            ])),
      ]);
}

const _cardColors = [
  AsoudColors.primary,
  AsoudColors.cyan,
  AsoudColors.purple,
  AsoudColors.warning
];

class _StatChip extends StatelessWidget {
  const _StatChip(
      {required this.value,
      required this.count,
      required this.selected,
      required this.onTap});
  final SecretariatStatus value;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color, fill) = switch (value) {
      SecretariatStatus.all => (
          Icons.domain_outlined,
          AsoudColors.primary,
          const Color(0xFFE7F1FF)
        ),
      SecretariatStatus.active => (
          Icons.check_circle_outline,
          AsoudColors.success,
          AsoudColors.successSurface
        ),
      SecretariatStatus.inactive => (
          Icons.domain_disabled_outlined,
          AsoudColors.danger,
          AsoudColors.dangerSurface
        ),
    };
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: selected ? color : Colors.transparent,
            width: selected ? 2 : 1));
    return Semantics(
        selected: selected,
        button: true,
        child: Card(
          color: fill,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: onTap,
              child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Icon(icon, color: color, size: 18),
                      const SizedBox(width: 3),
                      Expanded(
                          child: Text(toPersianDigits(count),
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16)))
                    ]),
                    const SizedBox(height: 4),
                    Text(value.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: color,
                            fontSize: 10,
                            fontWeight: FontWeight.w700)),
                  ]))),
        ));
  }
}

class _SecretariatCard extends StatelessWidget {
  const _SecretariatCard(
      {required this.entry, required this.color, required this.onTap});
  final SecretariatEntry entry;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state =
        entry.active ? SecretariatStatus.active : SecretariatStatus.inactive;
    final statusColor =
        entry.active ? AsoudColors.success : AsoudColors.danger;
    final coverage = entry.entireCompany
        ? 'پوشش کل دفتر کار'
        : entry.units.isEmpty
            ? 'حوزه انتخابی در دسترس نیست'
            : entry.units.length <= 2
                ? entry.units.join('، ')
                : '${entry.units.take(2).join('، ')} و ${toPersianDigits(entry.units.length - 2)} مورد دیگر';
    return Card(
      color: AsoudColors.surface,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AsoudColors.border)),
      child: InkWell(
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Row(children: [
                  AsoudIconBox(
                      icon: Icons.domain_outlined, color: color, size: 40),
                  const SizedBox(width: 9),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(entry.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: AsoudColors.text,
                                fontWeight: FontWeight.w800)),
                        Text(toPersianDigits(entry.code),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontSize: 11, color: AsoudColors.muted)),
                      ])),
                  const SizedBox(width: 7),
                  Icon(Icons.circle, color: statusColor, size: 7),
                  const SizedBox(width: 4),
                  Text(state.label,
                      style: TextStyle(
                          color: statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_left_rounded, color: AsoudColors.muted, size: 18),
                ]),
                const Divider(color: AsoudColors.border, height: 20),
                _info(Icons.account_tree_outlined, 'حوزه فعالیت', coverage),
                _info(Icons.person_outline, 'مسئول اصلی',
                    entry.primaryContact ?? 'تعیین نشده'),
                _info(Icons.groups_outlined, 'تعداد اعضای فعال',
                    entry.memberCount == null ? 'در دسترس نیست' : toPersianDigits(entry.memberCount!)),
              ]))),
    );
  }

  Widget _info(IconData icon, String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 6),
        Text(title,
            style: const TextStyle(color: AsoudColors.muted, fontSize: 11)),
        const SizedBox(width: 8),
        Expanded(
            child: Text(value,
                textAlign: TextAlign.end,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AsoudColors.text, fontSize: 12))),
      ]));
}
