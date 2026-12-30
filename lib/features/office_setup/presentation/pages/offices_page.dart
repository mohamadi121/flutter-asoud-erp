import 'package:flutter/material.dart';
import '../../../../core/auth/capabilities.dart';
import '../../../../core/network/frappe_client.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../domain/entities/office.dart';
import '../../domain/repositories/office_repository.dart';
import '../cubit/offices_cubit.dart';
import 'office_type_page.dart';
import 'office_form_page.dart';
import 'office_details_page.dart';
import '../../../dashboard/presentation/pages/dashboard_page.dart';
import '../../../roles/presentation/access_profiles_page.dart';

class OfficesPage extends StatelessWidget {
  const OfficesPage(
      {this.initialState,
      this.showCreatedBanner = false,
      this.fallbackOffice,
      this.onSignOut,
      super.key});
  final OfficesState? initialState;
  final bool showCreatedBanner;
  final Office? fallbackOffice;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) {
          final cubit = OfficesCubit(
            repository: context.read<OfficeRepository>(),
            initialState: initialState,
          );
          if (initialState == null) {
            cubit.load(
              fallbackOffice: fallbackOffice,
              showCreatedBanner: showCreatedBanner,
            );
          }
          return cubit;
        },
        child: _OfficesView(onSignOut: onSignOut),
      );
}

class _OfficesView extends StatefulWidget {
  const _OfficesView({this.onSignOut});
  final VoidCallback? onSignOut;

  @override
  State<_OfficesView> createState() => _OfficesViewState();
}

class _OfficesViewState extends State<_OfficesView> {
  /// «ایجاد دفتر کار» is its own permission; hidden unless the server grants it.
  bool _canCreate = false, _canManageAccess = false;

  @override
  void initState() {
    super.initState();
    capabilitiesOf(context).then((caps) {
      if (mounted) setState(() { _canCreate = caps.canCreateOffice; _canManageAccess = caps.canManageRoles; });
    });
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<OfficesCubit, OfficesState>(
        listenWhen: (before, after) => before.message != after.message,
        listener: (context, state) {
          if (state.message != null) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(state.message!)));
          }
        },
        builder: (context, state) => Scaffold(
          appBar: AsoudHeader(
            title: 'دفترهای من',
            subtitle: 'مدیریت و انتخاب دفترهای کاری',
            action: PopupMenuButton<String>(
              tooltip: 'منوی بیشتر',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) {
                if (action == 'create') {
                  _create(context);
                } else if (action == 'administration') {
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AccessProfilesPage(company: '')));
                } else if (action == 'refresh') {
                  context.read<OfficesCubit>().retry();
                } else if (action == 'sign-out') {
                  widget.onSignOut?.call();
                }
              },
              itemBuilder: (_) => [
                if (_canManageAccess)
                  const PopupMenuItem(value: 'administration', child: Text('مالک سیستم و مدیران کل')),
                if (_canCreate)
                  const PopupMenuItem(
                    value: 'create',
                    child: Text('ایجاد دفتر کار جدید'),
                  ),
                const PopupMenuItem(
                  value: 'refresh',
                  child: Text('به‌روزرسانی فهرست'),
                ),
                if (widget.onSignOut != null)
                  const PopupMenuItem(value: 'sign-out', child: Text('خروج از حساب')),
              ],
            ),
          ),
          body: SafeArea(child: _body(context, state)),
        ),
      );

  Widget _body(BuildContext context, OfficesState state) {
    if (state.status == OfficesStatus.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.status == OfficesStatus.error) {
      return ErrorState(
          failure: state.message ?? 'خطای ناشناخته',
          onRetry: context.read<OfficesCubit>().retry);
    }
    if (state.status == OfficesStatus.empty || state.offices.isEmpty) {
      return EmptyState(
        icon: Icons.business_outlined,
        title: 'هنوز دفتری ندارید',
        description: _canCreate
            ? 'برای شروع، اولین دفتر کاری خود را ایجاد کنید.'
            : 'هنوز دسترسی به دفتر کاری برای شما تعیین نشده است.',
        primaryActionLabel: _canCreate ? 'ایجاد دفتر کار جدید' : null,
        onPrimaryAction: _canCreate ? () => _create(context) : null,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (state.offlinePreview) ...[
          const _OfflineBanner(),
          const SizedBox(height: 16),
        ],
        if (state.showCreatedBanner && !state.offlinePreview) ...[
          _SuccessBanner(
              onClose: context.read<OfficesCubit>().dismissCreatedBanner),
          const SizedBox(height: 16),
        ],
        if (state.defaultOffice case final office?) ...[
          const AsoudSectionTitle(title: 'دفتر پیش‌فرض'),
          _OfficeCard(
            office: office,
            parentName: _parentName(state, office),
            isActive: true,
            onSelect: null,
            onMenu: () => _showActions(context, office),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: state.changingDefault ? null : () => _enter(context, office),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('ورود به دفتر کار'),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_canCreate) ...[
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AsoudColors.primary, width: 1.4),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => _create(context),
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: const Text('ایجاد دفتر کار جدید'),
            ),
          ),
          const SizedBox(height: 22),
        ],
        const AsoudSectionTitle(title: 'دفترهای موجود'),
        SizedBox(
          height: 42,
          child: TextField(
            key: const ValueKey('office-search'),
            onChanged: context.read<OfficesCubit>().search,
            decoration: const InputDecoration(
              hintText: 'جست‌وجو در دفترها...',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (state.filteredOffices.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              state.query.trim().isNotEmpty
                  ? 'دفتری با این عبارت پیدا نشد.'
                  : 'دفتر دیگری ثبت نشده است.',
              textAlign: TextAlign.center,
            ),
          )
        else
          ..._hierarchy(state.filteredOffices).map((row) {
            final (office, depth) = row;
            return Padding(
                padding: EdgeInsetsDirectional.only(bottom: 10, start: 12.0 * depth),
                child: _OfficeCard(
                  office: office,
                  parentName: _parentName(state, office),
                  isActive: false,
                  onSelect: state.changingDefault
                      ? null
                      : () =>
                          context.read<OfficesCubit>().selectDefault(office),
                  onMenu: () => _showActions(context, office),
                ),
              );
          }),
      ],
    );
  }

  List<(Office, int)> _hierarchy(List<Office> offices) {
    final visible = {for (final office in offices) office.companyId: office};
    final children = <String?, List<Office>>{};
    for (final office in offices) {
      final parent = visible[office.parentCompany];
      final parentId = parent?.isGroup == true && parent!.companyId != office.companyId
          ? parent.companyId
          : null;
      (children[parentId] ??= []).add(office);
    }
    final visited = <String>{};
    final rows = <(Office, int)>[];
    void add(Office office, int depth) {
      if (!visited.add(office.companyId)) return;
      rows.add((office, depth));
      for (final child in children[office.companyId] ?? const <Office>[]) {
        add(child, depth < 2 ? depth + 1 : depth);
      }
    }

    for (final office in children[null] ?? const <Office>[]) {
      add(office, 0);
    }
    for (final office in offices) {
      add(office, 0);
    }
    return rows;
  }

  String? _parentName(OfficesState state, Office office) {
    for (final candidate in state.offices) {
      if (candidate.companyId == office.parentCompany) return candidate.name;
    }
    return null;
  }

  Future<void> _enter(BuildContext context, Office office) async {
    final cubit = context.read<OfficesCubit>();
    if (!await cubit.selectDefault(office, announce: false) || !context.mounted) return;
    final client = context.read<FrappeApiClient?>();
    if (!cubit.state.offlinePreview && client is FrappeClient) {
      try {
        await client.rememberEnteredOffice(office.companyId);
      } catch (_) {
        // Storage failure must not prevent entry to a validated office.
      }
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DashboardPage(
      office: office, officeName: office.companyId, offlinePreview: cubit.state.offlinePreview,
    )));
  }

  Future<void> _create(BuildContext context) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OfficeTypePage(
      allowOfflinePreview: false,
      onCreated: (ctx, office) {
        Navigator.of(ctx).pop();
        if (context.mounted) {
          context.read<OfficesCubit>().load(
            fallbackOffice: office, showCreatedBanner: true,
          );
        }
      },
    )));
  }

  Future<void> _showActions(BuildContext context, Office office) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('عملیات دفتر',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              _OfficeAction(
                icon: Icons.visibility_outlined,
                title: 'مشاهده اطلاعات دفتر',
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final active =
                      context.read<OfficesCubit>().state.defaultOffice?.companyId ==
                          office.companyId;
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) =>
                        OfficeDetailsPage(office: office, isActive: active,
                            parentName: _parentName(context.read<OfficesCubit>().state, office)),
                  ));
                  if (context.mounted) context.read<OfficesCubit>().retry();
                },
              ),
              _OfficeAction(
                icon: Icons.edit_outlined,
                title: 'ویرایش اطلاعات دفتر',
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => OfficeFormPage(
                      officeType: office.type,
                      office: office,
                    ),
                  ));
                  if (context.mounted) context.read<OfficesCubit>().retry();
                },
              ),
              _OfficeAction(
                icon: Icons.check_circle_outline_rounded,
                title: 'انتخاب به‌عنوان دفتر فعال',
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.read<OfficesCubit>().selectDefault(office);
                },
              ),
            ]),
          ),
        ),
      );
}

class _SuccessBanner extends StatelessWidget {
  const _SuccessBanner({required this.onClose});
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF8F0),
          border: Border.all(color: AsoudColors.success.withValues(alpha: .3)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          const Icon(Icons.check_circle_outline_rounded,
              color: AsoudColors.success),
          const SizedBox(width: 8),
          const Expanded(child: Text('دفتر کار با موفقیت ایجاد شد')),
          IconButton(
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded)),
        ]),
      );
}

class _OfficeAction extends StatelessWidget {
  const _OfficeAction({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        minTileHeight: 48,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: AsoudIconBox(icon: icon, color: AsoudColors.primary, size: 36),
        title: Text(title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        trailing: const Icon(Icons.chevron_left_rounded, size: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        onTap: onTap,
      );
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7E6),
          border: Border.all(color: AsoudColors.warning.withValues(alpha: .35)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(children: [
          Icon(Icons.cloud_off_rounded, color: AsoudColors.warning),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'حالت آفلاین؛ این دفتر روی گوشی ذخیره شده و هنوز با ASOUD ERP همگام نشده است.',
              style: TextStyle(fontSize: 10),
            ),
          ),
        ]),
      );
}

class _OfficeCard extends StatelessWidget {
  const _OfficeCard({
    required this.office,
    required this.onMenu,
    required this.isActive,
    required this.onSelect,
    this.parentName,
  });
  final Office office;
  final String? parentName;
  final VoidCallback onMenu;
  final bool isActive;
  final VoidCallback? onSelect;
  @override
  Widget build(BuildContext context) => Material(
        key: ValueKey('office-card-${office.companyId}'),
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: AsoudColors.border),
          borderRadius: BorderRadius.circular(15),
        ),
        child: InkWell(
            onTap: onSelect,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 148),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AsoudIconBox(
                          icon: office.isGroup ? Icons.account_tree_outlined : office.type == OfficeType.legal
                              ? Icons.apartment_rounded
                              : Icons.person_rounded,
                          color: office.type == OfficeType.legal
                              ? AsoudColors.primary
                              : AsoudColors.success,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(office.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900)),
                              const SizedBox(height: 5),
                              Text(
                                office.type == OfficeType.legal
                                    ? 'حقوقی • ${office.city?.isNotEmpty == true ? office.city : 'تهران'}، ایران'
                                    : 'حقیقی • ${office.city?.isNotEmpty == true ? office.city : 'تهران'}، ایران',
                                style: const TextStyle(
                                    color: AsoudColors.muted, fontSize: 10),
                              ),
                              if (parentName case final parent?)
                                Text('زیرمجموعهٔ $parent', style: const TextStyle(
                                    color: AsoudColors.muted, fontSize: 10)),
                              const SizedBox(height: 12),
                              Wrap(spacing: 6, runSpacing: 6, children: [
                                if (office.isGroup)
                                  const _Badge(label: 'گروه شرکت‌ها', color: AsoudColors.primary)
                                else if (office.branches.isNotEmpty)
                                  _Badge(label: '${toPersianDigits(office.branches.length.toString())} شعبه',
                                      color: AsoudColors.primary),
                                _Badge(
                                    label: office.type == OfficeType.legal
                                        ? 'حقوقی'
                                        : 'حقیقی',
                                    color: AsoudColors.primary),
                                const _Badge(
                                    label: 'فعال', color: AsoudColors.success),
                                _Badge(
                                  label:
                                      'سال مالی ${office.fiscalYear?.isNotEmpty == true ? office.fiscalYear : _persianFiscalYear(office.fiscalYearStart)}',
                                  color: AsoudColors.warning,
                                ),
                              ]),
                              const SizedBox(height: 11),
                              const Divider(
                                  height: 1, color: AsoudColors.border),
                              const SizedBox(height: 9),
                              Text(
                                'آخرین همگام‌سازی: ${_syncLabel(office.lastSyncedAt)}',
                                style: const TextStyle(
                                  color: AsoudColors.muted,
                                  fontSize: 9,
                                ),
                              ),
                            ])),
                        IconButton(
                            key: ValueKey('office-menu-${office.companyId}'),
                            onPressed: onMenu,
                            icon: const Icon(Icons.more_vert_rounded)),
                      ]),
                ),
              ),
              if (isActive) ...[
                Container(
                  height: 1,
                  color: AsoudColors.success.withValues(alpha: .22),
                ),
                Container(
                  key: ValueKey('office-active-footer-${office.companyId}'),
                  width: double.infinity,
                  height: 38,
                  alignment: Alignment.center,
                  color: const Color(0xFFEAF8F0),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_rounded,
                          size: 15, color: AsoudColors.success),
                      SizedBox(width: 5),
                      Text('دفتر فعال',
                          style: TextStyle(
                              color: AsoudColors.success,
                              fontSize: 10,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ] else
                Container(
                  width: double.infinity,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: AsoudColors.border)),
                  ),
                  child: const Text('برای انتخاب به‌عنوان دفتر فعال لمس کنید',
                      style: TextStyle(
                          color: AsoudColors.primary,
                          fontSize: 10,
                          fontWeight: FontWeight.w700)),
                ),
            ])),
      );

  static String _persianFiscalYear(DateTime date) {
    final year = date.year > 1700 ? date.year - 621 : date.year;
    const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return year
        .toString()
        .split('')
        .map((value) => digits[int.parse(value)])
        .join();
  }

  static String _syncLabel(DateTime? value) {
    if (value == null) return 'زمان ثبت نشده';
    return formatJalaliDateTime(value);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
          color: color.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 9, fontWeight: FontWeight.w700)));
}
