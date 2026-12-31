import 'package:flutter/material.dart';
import '../widgets/workflow_manual_start_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/auth/access_denied.dart';
import '../../../../core/auth/capabilities.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/widgets/asoud_bottom_bar.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../domain/entities/workflow_definition.dart';
import '../../data/workflow_card_repository.dart';
import '../../data/workflow_versions_repository.dart';
import '../../domain/repositories/workflow_repository.dart';
import '../../domain/repositories/workflow_notification_repository.dart';
import '../cubit/workflow_list_cubit.dart';
import '../widgets/workflow_details_dialog.dart';
import '../widgets/workflow_system_copy_dialog.dart';
import '../widgets/workflow_versions_dialog.dart';
import '../../data/repositories/frappe_workflow_repository.dart';
import 'workflow_form_page.dart';
import 'workflow_notifications_page.dart';
import 'workflow_designer_page.dart';
import '../../../dashboard/presentation/pages/dashboard_page.dart';
import '../../../reports/presentation/pages/reports_hub_page.dart';

class WorkflowListPage extends StatelessWidget {
  const WorkflowListPage({this.company, this.onCreate, this.offlinePreview = false, super.key});

  final String? company;
  final VoidCallback? onCreate;
  final bool offlinePreview;

  @override
  Widget build(BuildContext context) => BlocProvider(
        key: ValueKey(company),
        create: (_) => WorkflowListCubit(
          repository: context.read<WorkflowRepository>(),
          company: company,
        )..load(),
        child: _WorkflowCapabilityGate(company: company, onCreate: onCreate, offlinePreview: offlinePreview),
      );
}

class _WorkflowCapabilityGate extends StatelessWidget {
  const _WorkflowCapabilityGate({this.company, this.onCreate, required this.offlinePreview});
  final String? company;
  final VoidCallback? onCreate;
  final bool offlinePreview;

  @override
  Widget build(BuildContext context) => FutureBuilder<Capabilities>(
      future: capabilitiesOf(context, offlinePreview: offlinePreview),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        final capabilities = snapshot.data!;
        if (!capabilities.canReadManagerViews) {
          return const AccessDeniedScaffold();
        }
        return _WorkflowListView(
            company: company,
            onCreate: onCreate,
            canManageWorkflows: capabilities.canManageWorkflows);
      });
}

class _WorkflowListView extends StatelessWidget {
  const _WorkflowListView({
    this.company,
    this.onCreate,
    required this.canManageWorkflows,
  });
  final String? company;
  final VoidCallback? onCreate;
  final bool canManageWorkflows;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            const _Header(),
            const _SearchAndFilter(),
            const _StatusTabs(),
            BlocSelector<WorkflowListCubit, WorkflowListState, bool>(
              selector: (state) => state.offlinePreview,
              builder: (_, offline) => offline
                  ? const AsoudOfflinePreviewBanner()
                  : const SizedBox.shrink(),
            ),
            Expanded(
              child: BlocConsumer<WorkflowListCubit, WorkflowListState>(
                listener: (context, state) {
                  if (state.status == WorkflowListLoadStatus.failure &&
                      state.items.isNotEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(state.message ??
                            'دریافت دوبارهٔ فهرست ممکن نشد.')));
                  }
                },
                builder: (context, state) {
                  if (state.status == WorkflowListLoadStatus.loading &&
                      state.items.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (state.status == WorkflowListLoadStatus.failure &&
                      state.items.isEmpty) {
                    return ErrorState(
                        failure: state.message ?? 'خطای نامشخص',
                        onRetry: context.read<WorkflowListCubit>().load);
                  }
                  if (state.items.isEmpty) {
                    return const EmptyState(
                        icon: Icons.account_tree_outlined,
                        title: 'گردش‌کاری پیدا نشد',
                        description: 'شرایط جست‌وجو یا فیلتر را تغییر دهید.');
                  }
                  return RefreshIndicator(
                    onRefresh: context.read<WorkflowListCubit>().load,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notice) {
                        if (notice is ScrollUpdateNotification &&
                            notice.metrics.extentAfter < 160 &&
                            state.pageError == null) {
                          context.read<WorkflowListCubit>().loadMore();
                        }
                        return false;
                      },
                      child: ListView(
                      key: const ValueKey('workflow-list'),
                      padding: const EdgeInsets.fromLTRB(16, 9, 16, 16),
                      children: [
                        Row(children: [
                          Text('مرتب‌سازی: ${_orderLabel(state.orderBy)}',
                              style: const TextStyle(
                                  fontSize: 9, color: AsoudColors.muted)),
                          const Spacer(),
                          Text(
                              'تعداد کل: ${toPersianDigits(state.total ?? state.items.length)}',
                              style: const TextStyle(
                                  fontSize: 9, color: AsoudColors.muted)),
                        ]),
                        const SizedBox(height: 8),
                        for (final item in state.items)
                          _WorkflowCard(
                              key: ValueKey(item.id),
                              item: item,
                              canManageWorkflows: canManageWorkflows),
                        if (state.loadingMore)
                          const Center(child: CircularProgressIndicator())
                        else if (state.nextCursor != null)
                          TextButton(
                            onPressed: context.read<WorkflowListCubit>().loadMore,
                            child: Text(state.pageError == null ? 'موارد بیشتر' :
                              '${state.pageError} · تلاش دوباره'),
                          ),
                      ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          if (canManageWorkflows)
            SafeArea(top: false, bottom: false,
              child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: SizedBox(width: double.infinity, height: 52,
                  child: FilledButton.icon(
                    key: const ValueKey('workflow-create'),
                    onPressed: onCreate ?? () async {
                      final cubit = context.read<WorkflowListCubit>();
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => WorkflowFormPage(company: company)));
                      if (context.mounted && !cubit.isClosed) {
                        await cubit.load();
                      }
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('ایجاد گردش‌کار جدید'),
                  )))),
          const _WorkflowBottomNavigation(),
        ]),
      );
}

class _Header extends StatefulWidget {
  const _Header();
  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  late Future<int> _unread;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    try {
      _unread = context
          .read<WorkflowNotificationRepository>()
          .getNotifications(unreadOnly: true)
          .then((items) => items.length)
          .catchError((_) => 0);
    } on ProviderNotFoundException {
      _unread = Future.value(0);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(17, 10, 17, 8),
        child: Row(children: [
          IconButton(
            tooltip: 'اعلان‌ها',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => const WorkflowNotificationsPage()),
              );
              if (mounted) setState(_refresh);
            },
            icon: FutureBuilder<int>(
              future: _unread,
              builder: (_, snapshot) => Badge(
                isLabelVisible: (snapshot.data ?? 0) > 0,
                label: Text('${snapshot.data ?? 0}'),
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
          ),
          const Expanded(
            child: Text('گردش‌کارها',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ),
          const AsoudIconBox(
            icon: Icons.hub_rounded,
            color: AsoudColors.primary,
            size: 38,
          ),
        ]),
      );
}

class _SearchAndFilter extends StatelessWidget {
  const _SearchAndFilter();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(children: [
          SizedBox(
            width: 44,
            height: 44,
            child: OutlinedButton(
              onPressed: () => _showSortSheet(context),
              style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
              child: const Icon(Icons.tune_rounded, size: 20),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              onChanged: context.read<WorkflowListCubit>().search,
              decoration: const InputDecoration(
                hintText: 'جستجو در گردش‌کارها...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
        ]),
      );

  Future<void> _showSortSheet(BuildContext context) async {
    final cubit = context.read<WorkflowListCubit>();
    final value = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(
            title: Text('مرتب‌سازی گردش‌کارها',
                style: TextStyle(fontWeight: FontWeight.w900)),
          ),
          for (final option in const [
            ('modified desc', 'آخرین ویرایش'),
            ('modified asc', 'قدیمی‌ترین ویرایش'),
            ('title asc', 'عنوان'),
            ('code asc', 'کد فرایند'),
          ])
            ListTile(
              leading: Icon(
                cubit.state.orderBy == option.$1
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: cubit.state.orderBy == option.$1
                    ? AsoudColors.primary
                    : AsoudColors.muted,
              ),
              title: Text(option.$2),
              onTap: () => Navigator.pop(context, option.$1),
            ),
        ]),
      ),
    );
    if (value != null) await cubit.setOrder(value);
  }
}

class _StatusTabs extends StatelessWidget {
  const _StatusTabs();
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<WorkflowListCubit, WorkflowListState>(
        buildWhen: (previous, current) => previous.filter != current.filter,
        builder: (context, state) => Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AsoudColors.border)),
          ),
          child: Row(children: [
            _FilterTab(label: 'همه', value: null, current: state.filter),
            _FilterTab(
                label: 'فعال',
                value: WorkflowDefinitionStatus.active,
                current: state.filter),
            _FilterTab(
                label: 'غیرفعال',
                value: WorkflowDefinitionStatus.inactive,
                current: state.filter),
            _FilterTab(
                label: 'آرشیو',
                value: WorkflowDefinitionStatus.archived,
                current: state.filter),
          ]),
        ),
      );
}

class _FilterTab extends StatelessWidget {
  const _FilterTab(
      {required this.label, required this.value, required this.current});
  final String label;
  final WorkflowDefinitionStatus? value, current;
  @override
  Widget build(BuildContext context) {
    final selected = value == current;
    return Expanded(
      child: InkWell(
        onTap: () => context.read<WorkflowListCubit>().setFilter(value),
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? AsoudColors.primary : Colors.transparent,
                width: 2.5,
              ),
            ),
          ),
          child: Text(label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                color: selected ? AsoudColors.primary : AsoudColors.muted,
              )),
        ),
      ),
    );
  }
}

class _WorkflowCard extends StatefulWidget {
  const _WorkflowCard(
      {required this.item, required this.canManageWorkflows, super.key});
  final WorkflowDefinition item;
  final bool canManageWorkflows;

  @override
  State<_WorkflowCard> createState() => _WorkflowCardState();
}

class _WorkflowCardState extends State<_WorkflowCard> {
  WorkflowDefinition get item => widget.item;
  bool _busy = false;

  Future<void> _operate(String action) async {
    if (_busy) return;
    final cubit = context.read<WorkflowListCubit>();
    final id = item.id;
    final oldStatus = item.status;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      if (action == 'delete') {
        if (!item.canDelete ||
            item.isSystemTemplate ||
            item.templateKey?.isNotEmpty == true ||
            item.code.startsWith('SYS-')) {
          return;
        }
        final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
                  title: const Text('حذف گردش‌کار'),
                  content: Text(
                      '«${item.title}» حذف شود؟ این کار برگشت‌پذیر نیست. اگر سابقه یا وابستگی داشته باشد، حذف انجام نمی‌شود.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('انصراف')),
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('حذف')),
                  ],
                ));
        if (confirmed != true || !mounted) return;
      }
      if (!mounted) return;
      final repository = context.read<WorkflowCardRepository>();
      final title = item.title;
      WorkflowDefinition? updated;
      if (action == 'delete') {
        await repository.delete(id);
      } else {
        updated = await repository.setStatus(
            id,
            oldStatus == WorkflowDefinitionStatus.active
                ? WorkflowDefinitionStatus.inactive
                : WorkflowDefinitionStatus.active);
      }
      if (!cubit.isClosed && messenger.mounted) {
        messenger.showSnackBar(SnackBar(
            content: Text(action == 'delete'
                ? 'گردش‌کار «$title» حذف شد.'
                : 'وضعیت گردش‌کار ذخیره شد.')));
      }
      if (!cubit.isClosed) {
        cubit.recordMutation(id, updated: updated);
        await cubit.load(
            authoritativeRepository: repository.authoritativeListing);
      }
    } catch (error) {
      if (!cubit.isClosed && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(failureDetail(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visual = _workflowVisual(item.iconKey, item.status, item.isLocked);
    final selectedColor =
        RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(item.colorHex ?? '')
            ? Color(int.parse('ff${item.colorHex!.substring(1)}', radix: 16))
            : visual.$2;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _showDetails(context),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            AsoudIconBox(
                icon: visual.$1,
                color: item.isLocked ? visual.$2 : selectedColor,
                size: 43),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w900)),
                    if (!item.code.startsWith('SYS-')) ...[
                      const SizedBox(height: 4),
                      AsoudIdChip(item.code),
                    ],
                    const SizedBox(height: 5),
                    Text(_subtitle(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8.5,
                          color: item.isLocked
                              ? AsoudColors.warning
                              : AsoudColors.muted,
                        )),
                  ]),
            ),
            const SizedBox(width: 7),
            _StatusBadge(item: item),
            if (widget.canManageWorkflows || item.canStartManual)
              PopupMenuButton<String>(
                enabled: !_busy,
                tooltip: 'عملیات فرایند',
                itemBuilder: (_) => [
                  const PopupMenuItem(
                      value: 'details', child: Text('مشاهده جزئیات')),
                  if (item.canStartManual)
                    const PopupMenuItem(
                        value: 'start-manual', child: Text('شروع دستی')),
                  if (widget.canManageWorkflows)
                    const PopupMenuItem(
                        value: 'design',
                        child: Text('طراحی مراحل و فرم درخواست')),
                  if (widget.canManageWorkflows && !item.isSystemTemplate &&
                      !context.read<WorkflowListCubit>().state.offlinePreview)
                    const PopupMenuItem(
                        value: 'versions', child: Text('مدیریت نسخه‌ها')),
                  if (widget.canManageWorkflows && item.isSystemTemplate)
                    const PopupMenuItem(
                        value: 'copy-system', child: Text('ایجاد کپی مستقل')),
                  if (widget.canManageWorkflows && !item.isVersionDraft &&
                      item.status != WorkflowDefinitionStatus.archived)
                    PopupMenuItem(
                      value: 'activate',
                      child: Text(item.status == WorkflowDefinitionStatus.active
                          ? 'غیرفعال‌سازی'
                          : 'فعال‌سازی'),
                    ),
                  if (widget.canManageWorkflows &&
                      item.canDelete &&
                      item.publishedVersion == 0 &&
                      !item.isSystemTemplate &&
                      item.templateKey?.isNotEmpty != true &&
                      !item.code.startsWith('SYS-'))
                    const PopupMenuItem(value: 'delete', child: Text('حذف')),
                ],
                onSelected: (value) {
                  if (value == 'start-manual') {
                    showDialog<String>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => WorkflowManualStartDialog(
                                definition: item.id,
                                company: item.company,
                                client: context.read<FrappeApiClient>()))
                        .then((instance) {
                      if (instance != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text(
                                'گردش کار آغاز شد؛ در فهرست اجراها قابل پیگیری است.')));
                      }
                    }).ignore();
                  } else if (value == 'details') {
                    _showDetails(context);
                  } else if (value == 'design') {
                    _openDesigner(item.id).ignore();
                  } else if (value == 'copy-system') {
                    _copySystem(context).ignore();
                  } else if (value == 'versions') {
                    _openVersions(context).ignore();
                  } else if (value == 'activate' || value == 'delete') {
                    _operate(value).ignore();
                  }
                },
              ),
          ]),
        ),
      ),
    );
  }

  String _subtitle(WorkflowDefinition item) {
    if (item.isLocked) {
      return item.pendingReason ?? 'پیش‌نیازهای این فرایند کامل نشده است';
    }
    final date = item.modified == null
        ? 'ثبت نشده'
        : toPersianDigits(JalaliDate.fromDateTime(item.modified!).format());
    final version = item.publishedVersion > 0
        ? 'نسخهٔ ${toPersianDigits(item.publishedVersion)} • ' : '';
    return '$version${toPersianDigits(item.stepsCount)} مرحله • آخرین ویرایش: $date';
  }

  Future<void> _openDesigner(String id) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WorkflowDesignerPage(definition: id),
    ));
    if (!mounted) return;
    final cubit = context.read<WorkflowListCubit>();
    if (!cubit.isClosed) await cubit.load();
  }

  Future<void> _openVersions(BuildContext context) async {
    final client = context.read<FrappeApiClient>();
    final cubit = context.read<WorkflowListCubit>();
    final id = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => WorkflowVersionsDialog(
        workflow: item,
        repository: WorkflowVersionsRepository(client),
        sourceModified: () async =>
          (await FrappeWorkflowRepository(client).getDesign(item.id))
              .workflow.modifiedRaw,
      ),
    );
    if (!mounted || !context.mounted) return;
    if (id != null) {
      await _openDesigner(id);
    } else if (!cubit.isClosed) {
      await cubit.load();
    }
  }

  Future<void> _showDetails(BuildContext context) async {
    WorkflowRepository repository = context.read<WorkflowRepository>();
    try {
      final client = context.read<FrappeApiClient>();
      if (client.isAuthenticated) repository = FrappeWorkflowRepository(client);
    } on ProviderNotFoundException {
      // Injected repositories also serve local previews and widget tests.
    }
    final openStages = await showDialog<bool>(
        context: context,
        builder: (_) =>
            WorkflowDetailsDialog(load: () => repository.getDesign(item.id)));
    if (openStages == true && context.mounted) {
      await _openDesigner(item.id);
    }
  }

  Future<void> _copySystem(BuildContext context) async {
    final cubit = context.read<WorkflowListCubit>();
    final created = await showDialog<WorkflowDefinition>(
        context: context,
        barrierDismissible: false,
        builder: (_) => WorkflowSystemCopyDialog(
            source: item, client: context.read<FrappeApiClient>()));
    if (created == null || !context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WorkflowDesignerPage(definition: created.id)));
    if (!cubit.isClosed) await cubit.load();
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.item});
  final WorkflowDefinition item;
  @override
  Widget build(BuildContext context) {
    final isDraft =
        item.status == WorkflowDefinitionStatus.inactive && item.isLocked;
    final (label, color, surface) = isDraft
        ? ('پیش‌نویس', AsoudColors.warning, AsoudColors.warningSurface)
        : item.isLocked
            ? ('نیازمند تکمیل', AsoudColors.warning, AsoudColors.warningSurface)
            : switch (item.status) {
                WorkflowDefinitionStatus.active => (
                    'فعال',
                    AsoudColors.success,
                    AsoudColors.successSurface
                  ),
                WorkflowDefinitionStatus.inactive => (
                    'غیرفعال',
                    AsoudColors.muted,
                    AsoudColors.border
                  ),
                WorkflowDefinitionStatus.archived => (
                    'آرشیو',
                    AsoudColors.purple,
                    Color(0xFFF1E8FD)
                  ),
              };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration:
          BoxDecoration(color: surface, borderRadius: BorderRadius.circular(8)),
      child: Text(label,
          style: TextStyle(
              fontSize: 8, color: color, fontWeight: FontWeight.w900)),
    );
  }
}

class _WorkflowBottomNavigation extends StatelessWidget {
  const _WorkflowBottomNavigation();
  @override
  Widget build(BuildContext context) => AsoudBottomBar(
        selectedIndex: 2,
        onSelected: (index) {
          if (index == 2) return;
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => const WorkflowNotificationsPage()),
            );
            return;
          }
          if (index == 0 || index == 4) {
            final navigator = Navigator.of(context);
            if (context.read<FrappeApiClient>().isAuthenticated) {
              navigator.popUntil((route) => route.isFirst);
            } else {
              navigator.push(
                MaterialPageRoute<void>(
                    builder: (_) =>
                        const DashboardLandingPage(offlinePreview: true)),
              );
            }
            return;
          }
          // Without a client in the tree (preview and unit tests) there is no session.
          var signedIn = false;
          try {
            signedIn = context.read<FrappeApiClient>().isAuthenticated;
          } catch (_) {}
          Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => signedIn
                    ? const ReportsHubPage()
                    : const WorkflowComingSoonPage()),
          );
        },
        items: const [
          AsoudBottomBarItem(icon: Icons.home_outlined, label: 'داشبورد'),
          AsoudBottomBarItem(
              icon: Icons.notifications_none_rounded, label: 'اعلان‌ها'),
          AsoudBottomBarItem(
              icon: Icons.hub_outlined,
              selectedIcon: Icons.hub_rounded,
              label: 'گردش‌کار'),
          AsoudBottomBarItem(
              icon: Icons.pie_chart_outline_rounded, label: 'گزارش‌ها'),
          AsoudBottomBarItem(icon: Icons.grid_view_rounded, label: 'بیشتر'),
        ],
      );
}

class WorkflowComingSoonPage extends StatelessWidget {
  const WorkflowComingSoonPage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        appBar: AsoudHeader(title: 'گزارش‌ها'),
        body: ComingSoonState(
            description:
                'گزارش‌های این بخش در نسخه‌های بعدی در دسترس خواهد بود.'),
      );
}

(IconData, Color) _workflowVisual(
    String? key, WorkflowDefinitionStatus status, bool locked) {
  if (locked) return (Icons.lock_clock_outlined, AsoudColors.warning);
  return switch (key) {
    'purchase' => (Icons.shopping_cart_outlined, AsoudColors.primary),
    'leave' => (Icons.description_outlined, AsoudColors.purple),
    'hiring' => (Icons.person_add_alt_1_outlined, AsoudColors.warning),
    'expense' => (Icons.account_balance_wallet_outlined, AsoudColors.success),
    'support' => (Icons.support_agent_rounded, const Color(0xFFEF476F)),
    _ => (
        Icons.hub_outlined,
        status == WorkflowDefinitionStatus.active
            ? AsoudColors.success
            : AsoudColors.muted
      ),
  };
}

String _orderLabel(String value) => switch (value) {
      'modified asc' => 'قدیمی‌ترین',
      'title asc' => 'عنوان',
      'code asc' => 'کد',
      _ => 'جدیدترین',
    };
