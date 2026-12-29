import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../domain/entities/party_profile.dart';
import '../../domain/repositories/party_repository.dart';
import '../cubit/parties_cubit.dart';
import 'party_form_page.dart';
import 'party_details_page.dart';
import 'party_workbook_page.dart';
import 'party_scope_guard.dart';

class PartyManagementPage extends StatelessWidget {
  const PartyManagementPage(
      {this.company,
      this.initialRole,
      this.createWhenEmpty = false,
      super.key});
  final bool createWhenEmpty;
  final String? company;
  final PartyRole? initialRole;

  @override
  Widget build(BuildContext context) => PartyScopeGuard(child: BlocProvider(
        create: (_) =>
            PartiesCubit(context.read<PartyRepository>(), company: company)
              ..load(role: initialRole),
        child: _PartyManagementView(
            company: company,
            initialRole: initialRole,
            createWhenEmpty: createWhenEmpty),
      ));
}

class _PartyManagementView extends StatefulWidget {
  const _PartyManagementView(
      {required this.company,
      required this.initialRole,
      required this.createWhenEmpty});
  final bool createWhenEmpty;
  final String? company;
  final PartyRole? initialRole;
  @override
  State<_PartyManagementView> createState() => _PartyManagementViewState();
}

class _PartyManagementViewState extends State<_PartyManagementView> {
  PartyRole? role;
  String query = '';
  Timer? _searchTimer;
  int start = 0;
  PartyKind? kind;
  String? review;

  Future<void> _load({int offset = 0}) {
    start = offset;
    return context.read<PartiesCubit>().load(role: role, search: query.isEmpty ? null : query, start: start,
        status: disabled == null ? 'all' : disabled! ? 'inactive' : 'active',
        kind: kind, review: review);
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }
  bool? disabled;
  bool initialLoadHandled = false;

  Future<void> _details(PartyProfile profile) async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => PartyDetailsPage(profile: profile)));
    if (mounted) await _load();
  }

  @override
  void initState() {
    super.initState();
    role = widget.initialRole;
  }

  Future<void> _open([PartyProfile? profile]) async {
    final selectedRole =
        profile?.roles.firstOrNull ?? role ?? PartyRole.customer;
    final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute<bool>(
          builder: (_) => PartyFormPage(
            company: widget.company,
            profile: profile,
            initialRole: selectedRole,
            initialKind: profile?.kind ?? PartyKind.individual,
            pageTitle: profile == null ? 'ایجاد شخص' : 'ویرایش اطلاعات شخص',
          ),
        ));
    if (changed == true && mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const AsoudHeader(
            title: 'اشخاص و شرکت‌ها',
            subtitle: 'مشاهده، ایجاد و ویرایش اطلاعات اشخاص و پرسنل'),
        floatingActionButton: BlocBuilder<PartiesCubit, PartiesState>(
          builder: (context, state) => state.allowedActions['create'] == true
              ? FloatingActionButton.extended(
          onPressed: _open,
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('شخص جدید'),
        ) : const SizedBox.shrink()),
        body: SafeArea(
            child: BlocConsumer<PartiesCubit, PartiesState>(
          listener: (context, state) {
            if (state.message != null &&
                state.status == PartiesStatus.offlineSaved) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(state.message!)));
            }
            if (initialLoadHandled ||
                ![
                  PartiesStatus.success,
                  PartiesStatus.empty,
                  PartiesStatus.failure
                ].contains(state.status)) {
              return;
            }
            initialLoadHandled = true;
            if (widget.createWhenEmpty &&
                state.status == PartiesStatus.empty &&
                state.allowedActions['create'] == true && role == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _open();
              });
            }
          },
          builder: (context, state) => RefreshIndicator(
            onRefresh: () => _load(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 90),
              children: [
                if (context.read<PartyRepository>() case final PartyDirectoryRepository directory)
                  if (widget.company != null && (state.allowedActions['export'] == true || state.allowedActions['import'] == true))
                    TextButton.icon(icon: const Icon(Icons.table_view_outlined), label: const Text('ورود و خروجی اکسل'),
                      onPressed: () async {
                        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PartyWorkbookPage(
                          company: widget.company!, repository: directory,
                          canImport: state.allowedActions['import'] == true && state.allowedActions['create'] == true,
                          canExport: state.allowedActions['export'] == true,
                          filters: {'search': query, 'start': start, 'status': disabled == null ? 'all' : disabled! ? 'inactive' : 'active',
                            if (role != null) 'role': const {PartyRole.customer: 'Customer', PartyRole.supplier: 'Supplier',
                              PartyRole.employee: 'Employee', PartyRole.shareholder: 'Shareholder', PartyRole.other: 'Other'}[role],
                            if (kind != null) 'kind': kind == PartyKind.individual ? 'Individual' : 'Organization',
                            if (review != null) 'review': review},
                        )));
                        if (mounted) await _load();
                      }),
                if (context.read<PartyRepository>() case LocalPersonnelSuggestions(
                    supportsLocalSuggestions: true))
                  TextButton.icon(
                    onPressed: state.status == PartiesStatus.loading ||
                            state.status == PartiesStatus.saving
                        ? null
                        : () async {
                            final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                        title: const Text('پیشنهاد سه پرسنل'),
                                        content: const Text(
                                            'سه شخص با برچسب نمونه ایجاد می‌شود؛ اطلاعات هویتی و بانکی ساختگی وارد نمی‌شود. ادامه می‌دهید؟'),
                                        actions: [
                                          TextButton(
                                              onPressed: () => Navigator.pop(
                                                  dialogContext, false),
                                              child: const Text('انصراف')),
                                          FilledButton(
                                              onPressed: () => Navigator.pop(
                                                  dialogContext, true),
                                              child: const Text(
                                                  'ایجاد پیشنهادها')),
                                        ]));
                            if (confirmed == true && context.mounted) {
                              await context
                                  .read<PartiesCubit>()
                                  .suggestPersonnel(role: role);
                            }
                          },
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('پیشنهاد ۳ پرسنل نمونه')),
                TextField(
                  decoration: const InputDecoration(
                      hintText: 'جست‌وجوی نام، کد یا شماره تماس',
                      prefixIcon: Icon(Icons.search)),
                  onChanged: (value) {
                    query = value.trim();
                    _searchTimer?.cancel();
                    _searchTimer = Timer(const Duration(milliseconds: 350), () {
                      if (mounted) _load();
                    });
                  },
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  _filter('همه', null),
                  _filter('مشتریان', PartyRole.customer),
                  _filter('تأمین‌کنندگان', PartyRole.supplier),
                  _filter('پرسنل', PartyRole.employee),
                  _filter('سهام‌داران', PartyRole.shareholder),
                  _filter('سایر', PartyRole.other),
                ]),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final entry in <PartyKind?, String>{
                    null: 'همه انواع', PartyKind.individual: 'حقیقی', PartyKind.organization: 'حقوقی',
                  }.entries)
                    ChoiceChip(label: Text(entry.value), selected: kind == entry.key,
                        onSelected: (_) { setState(() => kind = entry.key); _load(); }),
                ]),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final entry in <String?, String>{
                    null: 'همه پرونده‌ها', 'identity': 'نیازمند بررسی هویت',
                    'missing_code': 'بدون کد تفصیلی', 'incomplete': 'فاقد شناسه هویتی',
                  }.entries)
                    ChoiceChip(label: Text(entry.value), selected: review == entry.key,
                        onSelected: (_) { setState(() => review = entry.key); _load(); }),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 6, children: [
                  for (final entry in <bool?, String>{
                    null: 'همه وضعیت‌ها',
                    false: 'فعال',
                    true: 'غیرفعال'
                  }.entries)
                    ChoiceChip(
                        label: Text(entry.value),
                        selected: disabled == entry.key,
                        onSelected: (_) {
                          setState(() => disabled = entry.key);
                          _load();
                        }),
                ]),
                if (state.status == PartiesStatus.loading)
                  const LinearProgressIndicator(),
                if (state.status == PartiesStatus.offlineSaved)
                  const _OfflineNotice(),
                if (state.status == PartiesStatus.failure) ...[
                  ErrorState(
                      failure: state.message ?? 'دریافت اطلاعات انجام نشد.',
                      onRetry: () =>
                          _load()),
                ],
                if (state.items.isEmpty &&
                    [PartiesStatus.success, PartiesStatus.empty]
                        .contains(state.status))
                  const EmptyState(
                      icon: Icons.people_outline_rounded,
                      title: 'شخصی برای نمایش نیست',
                      description: 'با ثبت شخص جدید، فهرست اینجا کامل می‌شود.'),
                ...state.items.map((item) =>
                    _PartyCard(profile: item, onTap: () => _details(item))),
                if (state.status == PartiesStatus.success || state.status == PartiesStatus.empty)
                  Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(toPersianDigits('${state.total}')),
                      TextButton(onPressed: start > 0 ? () => _load(offset: (start - 30).clamp(0, start).toInt()) : null,
                          child: const Icon(Icons.chevron_right)),
                      TextButton(onPressed: state.nextStart == null ? null : () => _load(offset: state.nextStart!),
                          child: const Icon(Icons.chevron_left)),
                    ]),
              ],
            ),
          ),
        )),
      );

  Widget _filter(String label, PartyRole? value) => ChoiceChip(
        label: Text(label),
        selected: role == value,
        onSelected: (_) {
          setState(() => role = value);
          _load();
        },
      );
}

class _PartyCard extends StatelessWidget {
  const _PartyCard({required this.profile, required this.onTap});
  final PartyProfile profile;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 9),
        child: ListTile(
          onTap: onTap,
          leading: AsoudIconBox(
            icon: profile.roles.contains(PartyRole.employee)
                ? Icons.badge_outlined
                : profile.kind == PartyKind.organization
                    ? Icons.apartment_rounded
                    : Icons.person_outline_rounded,
            color: profile.roles.contains(PartyRole.employee)
                ? AsoudColors.warning
                : AsoudColors.primary,
          ),
          title: Text(profile.displayName,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text([
            if (profile.roles.isNotEmpty)
              profile.roles.map(_roleTitle).join('، '),
            if (profile.mobile?.isNotEmpty == true)
              toPersianDigits(profile.mobile!),
            if (profile.kind == PartyKind.individual)
              profile.codeReviewRequired
                  ? 'کد جامع نیازمند بررسی است'
                  : 'کد شخص: ${toPersianDigits(profile.sharedPersonCode ?? 'ثبت نشده')}',
            if (profile.kind == PartyKind.individual)
              'هویت: ${profile.identityStatus.label}',
          ].join(' • ')),
          trailing: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(profile.disabled ? 'غیرفعال' : 'فعال',
                style: TextStyle(
                    color: profile.disabled
                        ? AsoudColors.muted
                        : AsoudColors.success)),
            const Icon(Icons.chevron_left),
          ]),
        ),
      );
}

String _roleTitle(PartyRole role) => switch (role) {
      PartyRole.customer => 'مشتری',
      PartyRole.supplier => 'تأمین‌کننده',
      PartyRole.employee => 'پرسنل',
      PartyRole.shareholder => 'سهام‌دار',
      PartyRole.other => 'سایر',
    };

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Text('اطلاعات روی گوشی ذخیره شده و در انتظار همگام‌سازی است.',
            style: TextStyle(fontSize: 9, color: AsoudColors.warning)),
      );
}
