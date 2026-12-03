import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_repository.dart';
import '../data/secretariat_registers.dart';
import '../data/secretariat_workflows.dart';
import 'edit_secretariat_page.dart';
import 'secretariat_coverage_page.dart';
import 'secretariat_members_page.dart';
import 'secretariat_registers_page.dart';
import 'secretariat_workflows_page.dart';

class SecretariatDetailsPage extends StatefulWidget {
  const SecretariatDetailsPage({
    required this.company,
    required this.id,
    required this.repository,
    this.officeIsCurrent = true,
    this.currentOffice,
    this.onUpdated,
    super.key,
  });

  final String company, id;
  final SecretariatDetailsRepository repository;
  final bool officeIsCurrent;
  final ValueListenable<String>? currentOffice;
  final VoidCallback? onUpdated;

  @override
  State<SecretariatDetailsPage> createState() => _SecretariatDetailsPageState();
}

class _SecretariatDetailsPageState extends State<SecretariatDetailsPage> {
  late Future<SecretariatDetails>? _request = _load();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  bool editing = false;
  bool membersOpen = false;
  bool coverageOpen = false;
  bool registersOpen = false;

  Future<void> _openRegisters(SecretariatDetails detail) async {
    final repository = widget.repository;
    if (registersOpen ||
        !widget.officeIsCurrent ||
        repository is! SecretariatRegistersRepository) {
      return;
    }
    final company = widget.company;
    final id = widget.id;
    final office = widget.currentOffice;
    registersOpen = true;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => SecretariatRegistersPage(
            company: company,
            secretariatId: id,
            title: detail.entry.title,
            currentOffice: office,
            repository: repository as SecretariatRegistersRepository),
      ));
    } finally {
      registersOpen = false;
    }
  }

  Future<void> _openCoverage(SecretariatDetails detail) async {
    final repository = widget.repository;
    if (coverageOpen ||
        !widget.officeIsCurrent ||
        repository is! SecretariatCoverageRepository) {
      return;
    }
    final company = widget.company;
    final id = widget.id;
    final office = widget.currentOffice;
    coverageOpen = true;
    try {
      final result = await Navigator.of(context).push<String>(MaterialPageRoute(
          builder: (_) => SecretariatCoveragePage(
              company: company,
              id: id,
              title: detail.entry.title,
              currentOffice: office,
              repository: repository as SecretariatCoverageRepository)));
      if (!mounted ||
          !widget.officeIsCurrent ||
          company != widget.company ||
          id != widget.id ||
          (office != null && office.value != company) ||
          result == null) {
        return;
      }
      setState(() {
        _request = _load();
      });
      widget.onUpdated?.call();
      if (result == 'saved') {
        messenger.currentState?.showSnackBar(const SnackBar(
            content: Text('حوزه فعالیت با موفقیت به‌روزرسانی شد')));
      }
    } finally {
      coverageOpen = false;
    }
  }

  Future<void> _openMembers(SecretariatDetails detail) async {
    final memberRepository = widget.repository;
    if (membersOpen ||
        !widget.officeIsCurrent ||
        !detail.canEdit ||
        memberRepository is! SecretariatMembershipRepository) {
      return;
    }
    membersOpen = true;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => SecretariatMembersPage(
            company: widget.company,
            id: widget.id,
            title: detail.entry.title,
            currentOffice: widget.currentOffice,
            repository: memberRepository as SecretariatMembershipRepository),
      ));
    } finally {
      membersOpen = false;
    }
  }

  Future<void> _openEdit() async {
    final editor = widget.repository;
    if (editing ||
        !widget.officeIsCurrent ||
        editor is! SecretariatEditRepository) {
      return;
    }
    final company = widget.company;
    final id = widget.id;
    final office = widget.currentOffice;
    editing = true;
    try {
      final updated = await Navigator.of(context)
          .push<SecretariatEditData>(MaterialPageRoute(
        builder: (_) {
          Widget page(bool current) => EditSecretariatPage(
              company: company,
              id: id,
              officeIsCurrent: current,
              repository: editor as SecretariatEditRepository);
          return office == null
              ? page(true)
              : ValueListenableBuilder<String>(
                  valueListenable: office,
                  builder: (_, current, child) => page(current == company));
        },
      ));
      if (!mounted ||
          !widget.officeIsCurrent ||
          widget.company != company ||
          widget.id != id ||
          (office != null && office.value != company) ||
          updated == null) {
        return;
      }
      setState(() {
        _request = _load();
      });
      widget.onUpdated?.call();
      messenger.currentState?.showSnackBar(
          const SnackBar(content: Text('تغییرات با موفقیت ذخیره شد')));
    } finally {
      editing = false;
    }
  }

  Future<SecretariatDetails>? _load() => widget.officeIsCurrent
      ? widget.repository.details(widget.company, widget.id)
      : null;

  @override
  void didUpdateWidget(covariant SecretariatDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.company != oldWidget.company ||
        widget.id != oldWidget.id ||
        widget.officeIsCurrent != oldWidget.officeIsCurrent ||
        widget.repository != oldWidget.repository) {
      _request = _load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<SecretariatDetails>(
        future: _request,
        builder: (_, snapshot) {
          final detail = snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null;
          final header = AsoudHeader(
            title: 'جزئیات دبیرخانه',
            subtitle: detail?.officeName ?? widget.company,
            action: const AsoudIconBox(
                icon: Icons.domain_outlined, color: AsoudColors.primary),
          );
          return ScaffoldMessenger(
            key: messenger,
            child: Scaffold(
              backgroundColor: AsoudColors.background,
              appBar: PreferredSize(
                preferredSize: header.preferredSize,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AsoudColors.surface,
                    border:
                        Border(bottom: BorderSide(color: AsoudColors.border)),
                  ),
                  child: header,
                ),
              ),
              body: SafeArea(
                top: false,
                child: !widget.officeIsCurrent
                    ? const ErrorState(
                        failure:
                            'دفتر جاری تغییر کرده است. به فهرست دبیرخانه‌های دفتر جدید برگردید.')
                    : snapshot.connectionState != ConnectionState.done
                        ? const Center(
                            child: CircularProgressIndicator(
                                semanticsLabel:
                                    'در حال دریافت جزئیات دبیرخانه'))
                        : detail != null
                            ? _DetailsBody(detail,
                                onEdit: () => unawaited(_openEdit()),
                                onWorkflows: widget.repository
                                        is SecretariatWorkflowsRepository
                                    ? () => Navigator.of(context)
                                            .push<void>(MaterialPageRoute(
                                          builder: (_) =>
                                              SecretariatWorkflowsPage(
                                            company: widget.company,
                                            secretariat: widget.id,
                                            title: detail.entry.title,
                                            currentOffice: widget.currentOffice,
                                            repository: widget.repository
                                                as SecretariatWorkflowsRepository,
                                          ),
                                        ))
                                    : null,
                                onRegisters: widget.repository
                                        is SecretariatRegistersRepository
                                    ? () => unawaited(_openRegisters(detail))
                                    : null,
                                onCoverage: widget.repository
                                        is SecretariatCoverageRepository
                                    ? () => unawaited(_openCoverage(detail))
                                    : null,
                                onMembers: detail.canEdit &&
                                        widget.repository
                                            is SecretariatMembershipRepository
                                    ? () => unawaited(_openMembers(detail))
                                    : null)
                            : _failure(snapshot.error),
              ),
            ),
          );
        },
      );

  Widget _failure(Object? error) {
    if (error is ApiException && error.code == 'SECRETARIAT_NOT_FOUND') {
      return const EmptyState(
        icon: Icons.domain_disabled_outlined,
        title: 'دبیرخانه پیدا نشد',
        description: 'این دبیرخانه در دفتر جاری در دسترس نیست.',
      );
    }
    final retry = failureCanRetry(error);
    return ErrorState(
      failure: retry || failureIsForbidden(error)
          ? error ?? failureMessage(null)
          : failureDetail(error),
      onRetry: retry
          ? () => setState(() {
                _request = _load();
              })
          : null,
    );
  }
}

class _DetailsBody extends StatelessWidget {
  const _DetailsBody(this.detail,
      {required this.onEdit,
      this.onMembers,
      this.onCoverage,
      this.onRegisters,
      this.onWorkflows});
  final SecretariatDetails detail;
  final VoidCallback onEdit;
  final VoidCallback? onMembers;
  final VoidCallback? onCoverage;
  final VoidCallback? onRegisters;
  final VoidCallback? onWorkflows;

  @override
  Widget build(BuildContext context) {
    final entry = detail.entry;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        _card(Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const AsoudIconBox(
                  icon: Icons.domain_outlined, color: AsoudColors.primary),
              const SizedBox(width: 8),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(entry.title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    Text(entry.code,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            fontSize: 12, color: AsoudColors.muted)),
                  ])),
              const SizedBox(width: 8),
              _pill(
                  entry.active ? 'فعال' : 'غیرفعال',
                  entry.active
                      ? AsoudColors.successSurface
                      : const Color(0xFFEFF1F4),
                  entry.active ? AsoudColors.success : AsoudColors.muted),
            ]),
            const Divider(height: 23, color: AsoudColors.border),
            _info(
                Icons.account_tree_outlined,
                AsoudColors.cyan,
                'حوزه فعالیت',
                entry.entireCompany
                    ? 'کل دفتر کار'
                    : '${toPersianDigits(entry.units.length)} واحد سازمانی'),
            if (!entry.entireCompany &&
                (entry.units.isNotEmpty || detail.branches.isNotEmpty))
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 36, top: 6),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final unit in entry.units) _unit(unit),
                  for (final branch in detail.branches) _unit('شعبهٔ $branch'),
                ]),
              ),
            const SizedBox(height: 10),
            _info(Icons.person_outline, AsoudColors.purple, 'مسئول اصلی',
                entry.primaryContact ?? 'تعیین نشده'),
            const SizedBox(height: 10),
            _info(Icons.apartment_outlined, AsoudColors.primary, 'دفتر کار',
                detail.officeName),
            if (detail.canEdit) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onEdit,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AsoudColors.primary,
                  backgroundColor: AsoudColors.primary.withValues(alpha: .06),
                  side: BorderSide(
                      color: AsoudColors.primary.withValues(alpha: .25)),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('ویرایش مشخصات'),
              ),
            ],
          ]),
        )),
        const SizedBox(height: 14),
        const AsoudSectionTitle(title: 'مدیریت دبیرخانه'),
        _management(
            context,
            'اعضا و مسئولان',
            'تعیین اعضا و کاربران مجاز دبیرخانه',
            Icons.people_outline,
            AsoudColors.purple,
            onTap: onMembers,
            enabled: detail.canEdit),
        _management(context, 'حوزه فعالیت', 'مدیریت واحدهای سازمانی تحت پوشش',
            Icons.account_tree_outlined, AsoudColors.cyan,
            onTap: onCoverage, enabled: onCoverage != null),
        _management(
            context,
            'دفاتر ثبت و شماره‌گذاری',
            'مدیریت دفاتر ثبت و شماره رسمی مکاتبات',
            Icons.menu_book_outlined,
            AsoudColors.warning,
            onTap: onRegisters,
            enabled: onRegisters != null),
        _management(
            context,
            'تنظیمات گردش کار',
            'ارتباط با گردش کار موجود آسود',
            Icons.alt_route_outlined,
            AsoudColors.primary,
            onTap: onWorkflows,
            enabled: onWorkflows != null),
      ],
    );
  }

  Widget _unit(String label) =>
      _pill(label, const Color(0xFFE4F6F3), const Color(0xFF146F69));

  Widget _pill(String label, Color background, Color foreground) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
            color: background, borderRadius: BorderRadius.circular(8)),
        child: Text(label, style: TextStyle(color: foreground, fontSize: 12)),
      );

  Widget _info(IconData icon, Color color, String label, String value) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AsoudIconBox(icon: icon, color: color, size: 29),
          const SizedBox(width: 7),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(label,
                    style: const TextStyle(
                        color: AsoudColors.muted, fontSize: 11)),
                Text(value,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ])),
        ],
      );

  Widget _management(BuildContext context, String title, String subtitle,
          IconData icon, Color color,
          {VoidCallback? onTap, bool enabled = true}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _card(ListTile(
          onTap: enabled ? (onTap ?? () => _later(context, title)) : null,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          leading: AsoudIconBox(icon: icon, color: color, size: 36),
          title: Text(title,
              style: const TextStyle(
                  color: AsoudColors.text, fontWeight: FontWeight.w800)),
          subtitle: Text(subtitle,
              style: const TextStyle(color: AsoudColors.muted, fontSize: 12)),
          trailing: const Icon(Icons.chevron_left, size: 18),
        )),
      );

  Widget _card(Widget child) => Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: AsoudColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: const BorderSide(color: AsoudColors.border)),
        child: child,
      );

  void _later(BuildContext context, String section) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
            SnackBar(content: Text('«$section» در مرحله بعد تکمیل می‌شود.')));
}
