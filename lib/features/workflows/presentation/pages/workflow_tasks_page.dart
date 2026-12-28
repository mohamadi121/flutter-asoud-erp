import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../../office_setup/domain/repositories/office_repository.dart';
import '../../domain/entities/workflow_task.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../cubit/workflow_tasks_cubit.dart';
import '../cubit/workflow_instances_cubit.dart';
import 'workflow_instance_detail_page.dart';
import 'workflow_task_detail_page.dart';
import 'workflow_notifications_page.dart';

class WorkflowTasksPage extends StatefulWidget {
  const WorkflowTasksPage({super.key, this.company = ''});

  /// The active office; the list loads for it by default.
  final String company;

  @override
  State<WorkflowTasksPage> createState() => _WorkflowTasksPageState();
}

class _WorkflowTasksPageState extends State<WorkflowTasksPage> {
  static const _allOffices = '__all_offices__';
  late String _officeScope = widget.company;
  List<String> _offices = [];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _loadOffices();
    }
  }

  Future<void> _loadOffices() async {
    try {
      final offices = await context.read<OfficeRepository>().listOffices();
      if (!mounted) return;
      setState(() => _offices = offices.map((o) => o.name).toList());
    } catch (_) {
      // The selector is optional; a failure keeps the active office only.
    }
  }

  ({String? company, bool allOffices}) get _scope {
    if (_officeScope == _allOffices) return (company: null, allOffices: true);
    final office = _officeScope.isEmpty ? null : _officeScope;
    return (company: office, allOffices: false);
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope;
    return MultiBlocProvider(
      providers: [
        // The key carries the scope so switching office recreates the cubit
        // and reloads the list, counter and filters together.
        BlocProvider(
          key: ValueKey('tasks:${scope.company}:${scope.allOffices}'),
          create: (_) => WorkflowTasksCubit(
                  context.read<WorkflowTaskRepository>())
                ..load(null, scope.company, scope.allOffices),
        ),
        BlocProvider(
          key: ValueKey('instances:${scope.company}:${scope.allOffices}'),
          create: (_) =>
              WorkflowInstancesCubit(context.read<WorkflowTaskRepository>(),
                company: scope.company, allOffices: scope.allOffices)
                ..load(),
        ),
      ],
      child: _WorkflowTasksView(
        offices: _offices,
        officeScope: _officeScope,
        allOffices: _allOffices,
        onOfficeChanged: (scope) => setState(() => _officeScope = scope),
      ),
    );
  }
}

class _WorkflowTasksView extends StatefulWidget {
  const _WorkflowTasksView({
    required this.offices,
    required this.officeScope,
    required this.allOffices,
    required this.onOfficeChanged,
  });

  final List<String> offices;
  final String officeScope;
  final String allOffices;
  final ValueChanged<String> onOfficeChanged;

  @override
  State<_WorkflowTasksView> createState() => _WorkflowTasksViewState();
}

class _WorkflowTasksViewState extends State<_WorkflowTasksView> {
  String mode = 'inbox';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AsoudHeader(
          title: 'نیازمند اقدام من',
          subtitle: 'ASOUD ERP · کارتابل سازمانی',
          action: IconButton(
            tooltip: 'اعلان‌ها',
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFF0F6FF),
              foregroundColor: AsoudColors.primary,
            ),
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => WorkflowNotificationsPage(company: widget.officeScope),
            )),
          ),
        ),
        body: Column(children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FC),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              Expanded(
                  child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('برنامه کاری امروز',
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AsoudColors.primary)),
                  const SizedBox(height: 4),
                  const Text('اقدام‌های ارجاع‌شده و مهلت انجام آن‌ها',
                      style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
                  BlocBuilder<WorkflowTasksCubit, WorkflowTasksState>(
                    builder: (_, state) {
                      if (state.status != WorkflowTasksStatus.ready ||
                          state.filter != 'Open') {
                        return const SizedBox.shrink();
                      }
                      // The shared open-task count (same rule as the home card
                      // and the cartable), falling back to the visible list.
                      if (state.taskCount == null && state.nextCursor != null) return const SizedBox.shrink();
                      final count = state.taskCount ?? state.tasks.length;
                      return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                              '${toPersianDigits(count)} اقدام باز',
                              style: const TextStyle(
                                  fontSize: 11, color: AsoudColors.primary)));
                    },
                  ),
                ],
              )),
              const Icon(Icons.calendar_month_outlined,
                  color: AsoudColors.primary, size: 22),
            ]),
          ),
          if (widget.offices.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _OfficeSelector(
                offices: widget.offices,
                scope: widget.officeScope,
                allOffices: widget.allOffices,
                onChanged: widget.onOfficeChanged,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
            child: AsoudSegmentedControl<String>(
              value: mode,
              options: const [
                AsoudSegmentedOption(value: 'inbox', label: 'دریافتی من'),
                AsoudSegmentedOption(value: 'sent', label: 'ارسال‌شده‌های من'),
              ],
              onChanged: (value) => setState(() => mode = value),
            ),
          ),
          Expanded(
            child: mode == 'sent'
                ? const _SentInstances()
                : BlocBuilder<WorkflowTasksCubit, WorkflowTasksState>(
                    builder: (context, state) {
                      if (state.status == WorkflowTasksStatus.loading) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (state.status == WorkflowTasksStatus.failure &&
                          state.tasks.isEmpty) {
                        return ErrorState(
                          failure: state.message ?? 'دریافت کارتابل ممکن نشد.',
                          onRetry: () => context
                              .read<WorkflowTasksCubit>()
                              .load(null, state.company, state.allOffices),
                        );
                      }
                      return Column(children: [
                        if (state.offline) const AsoudOfflinePreviewBanner(),
                        _TaskFilters(
                          selected: state.filter,
                          onChanged: (filter) => context
                              .read<WorkflowTasksCubit>()
                              .load(filter, state.company, state.allOffices),
                        ),
                        Expanded(
                          child: state.tasks.isEmpty
                              ? const _EmptyTasks()
                              : RefreshIndicator(
                                  onRefresh: () => context
                                      .read<WorkflowTasksCubit>()
                                      .load(null, state.company,
                                          state.allOffices),
                                  child: _PagedScroll(
                                    hasMore: state.nextCursor != null,
                                    loading: state.loadingMore, error: state.pageError,
                                    onMore: context.read<WorkflowTasksCubit>().loadMore,
                                    child: ListView.separated(
                                    padding: const EdgeInsets.all(16),
                                    itemCount: state.tasks.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (_, index) => _TaskCard(
                                      task: state.tasks[index],
                                      saving: state.status ==
                                          WorkflowTasksStatus.saving,
                                      onTap: () async {
                                        final changed =
                                            await Navigator.of(context)
                                                .push<bool>(
                                          MaterialPageRoute<bool>(
                                            builder: (_) =>
                                                WorkflowTaskDetailPage(
                                                    task:
                                                        state.tasks[index].id),
                                          ),
                                        );
                                        if (changed == true &&
                                            context.mounted) {
                                          await context
                                              .read<WorkflowTasksCubit>()
                                              .load(null, state.company,
                                                  state.allOffices);
                                        }
                                      },
                                    ),
                                  ),
                                  ),
                                ),
                        ),
                      ]);
                    },
                  ),
          ),
        ]),
      );
}

class _PagedScroll extends StatelessWidget {
  const _PagedScroll({required this.child, required this.hasMore,
    required this.loading, required this.error, required this.onMore});
  final Widget child;
  final bool hasMore;
  final bool loading;
  final String? error;
  final Future<void> Function() onMore;

  void _nearEnd(ScrollMetrics metrics) {
    if (hasMore && !loading && error == null && metrics.extentAfter < 200) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onMore().ignore());
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Expanded(child: NotificationListener<ScrollMetricsNotification>(
      onNotification: (event) { _nearEnd(event.metrics); return false; },
      child: NotificationListener<ScrollNotification>(
        onNotification: (event) { _nearEnd(event.metrics); return false; },
        child: child))),
    if (loading) const LinearProgressIndicator(),
    if (error != null) Padding(padding: const EdgeInsets.all(8),
      child: Column(children: [Text(error!, textAlign: TextAlign.center),
        TextButton.icon(onPressed: onMore, icon: const Icon(Icons.refresh),
          label: const Text('تلاش دوباره'))])),
  ]);
}

class _SentInstances extends StatelessWidget {
  const _SentInstances();

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<WorkflowInstancesCubit, WorkflowInstancesState>(
        builder: (context, state) {
          if (state.status == WorkflowInstancesStatus.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.status == WorkflowInstancesStatus.failure) {
            return ErrorState(
              failure: state.message ?? 'دریافت درخواست‌ها ممکن نشد.',
              onRetry: context.read<WorkflowInstancesCubit>().load,
            );
          }
          if (state.instances.isEmpty) {
            return const EmptyState(
                icon: Icons.outbox_outlined,
                title: 'درخواستی ارسال نکرده‌اید',
                description:
                    'پس از ارسال درخواست، وضعیت آن اینجا نمایش داده می‌شود.');
          }
          return Column(children: [
            if (state.offline) const AsoudOfflinePreviewBanner(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: context.read<WorkflowInstancesCubit>().load,
                child: _PagedScroll(
                  hasMore: state.nextCursor != null,
                  loading: state.loadingMore, error: state.pageError,
                  onMore: context.read<WorkflowInstancesCubit>().loadMore,
                  child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: state.instances.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 9),
                  itemBuilder: (_, index) =>
                      _InstanceCard(item: state.instances[index]),
                ),
                ),
              ),
            ),
          ]);
        },
      );
}

typedef _InstanceCard = WorkflowInstanceSummaryCard;

class WorkflowInstanceSummaryCard extends StatelessWidget {
  const WorkflowInstanceSummaryCard({required this.item, super.key});
  final WorkflowInstanceSummary item;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WorkflowInstanceDetailPage(instance: item.id),
          )),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const AsoudIconBox(
                  icon: Icons.outbox_outlined,
                  color: AsoudColors.primary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(item.subject,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
                Text(_instanceStatus(item.status),
                    style: const TextStyle(
                        fontSize: 9,
                        color: AsoudColors.primary,
                        fontWeight: FontWeight.w800)),
              ]),
              const Divider(height: 20),
              Text(
                  'مرحله فعلی: ${item.currentStageTitle.isEmpty ? 'پایان‌یافته' : persianWorkflowStageTitle(item.currentStageTitle)}',
                  style: const TextStyle(fontSize: 10)),
              Tooltip(
                message:
                    'مسئول فعلی: ${item.currentAssignees.isEmpty ? 'بدون مسئول باز' : item.currentAssignees.map((a) => a.contains('@') ? '${String.fromCharCode(0x2066)}$a${String.fromCharCode(0x2069)}' : persianRoleLabel(a)).join('، ')}',
                child: Text(
                  'مسئول فعلی: ${item.currentAssignees.isEmpty ? 'بدون مسئول باز' : item.currentAssignees.map((a) => a.contains('@') ? '${String.fromCharCode(0x2066)}$a${String.fromCharCode(0x2069)}' : persianRoleLabel(a)).join('، ')}',
                  softWrap: true,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9, color: AsoudColors.muted),
                ),
              ),
            ]),
          ),
        ),
      );
}

String _instanceStatus(String value) => persianWorkflowStatus(value);

/// A compact office selector shown when the user may access more than one
/// office. The active office is the default; «همه دفاتر مجاز» covers all.
class _OfficeSelector extends StatelessWidget {
  const _OfficeSelector({
    required this.offices,
    required this.scope,
    required this.allOffices,
    required this.onChanged,
  });

  final List<String> offices;
  final String scope;
  final String allOffices;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = [
      for (final office in offices) (office, office),
      (allOffices, 'همه دفاتر مجاز'),
    ];
    final current = options.any((o) => o.$1 == scope)
        ? scope
        : (options.first.$1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AsoudColors.border),
      ),
      child: Row(children: [
        const Icon(Icons.business_outlined,
            size: 18, color: AsoudColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              key: ValueKey('tasks-office:$scope'),
              value: current,
              isExpanded: true,
              isDense: true,
              icon: const Icon(Icons.expand_more, size: 18),
              items: [
                for (final option in options)
                  DropdownMenuItem(
                      value: option.$1,
                      child: Text(option.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12))),
              ],
              onChanged: (value) {
                if (value != null) onChanged(value);
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class _TaskFilters extends StatelessWidget {
  const _TaskFilters({required this.selected, required this.onChanged});

  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const filters = <(String, String)>[
      ('Open', 'در انتظار من'),
      ('Completed', 'انجام‌شده'),
      ('Rejected', 'ردشده'),
      ('Cancelled', 'لغوشده'),
    ];
    return SizedBox(
      height: 52,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 7),
        itemBuilder: (_, index) {
          final item = filters[index];
          final active = selected == item.$1;
          return ChoiceChip(
            selected: active,
            label: Text(item.$2),
            avatar: active ? const Icon(Icons.check_rounded, size: 16) : null,
            onSelected: (_) => onChanged(item.$1),
          );
        },
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard(
      {required this.task, required this.saving, required this.onTap});
  final WorkflowTask task;
  final bool saving;
  final VoidCallback onTap;

  bool get overdue =>
      task.status == 'Open' &&
      task.dueOn != null &&
      task.dueOn!.isBefore(DateTime.now());

  @override
  Widget build(BuildContext context) => InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: saving ? null : onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AsoudColors.border),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AsoudColors.primary.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.assignment_ind_outlined,
                  color: AsoudColors.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(persianWorkflowStageTitle(task.title),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  Tooltip(
                    message: task.instance,
                    child: Text(
                      task.subject.isNotEmpty
                          ? task.subject
                          : task.instance,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AsoudColors.muted, fontSize: 11)),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 12),
          if (persianWorkflowTaskOutcome(task.action).isNotEmpty)
            Text(persianWorkflowTaskOutcome(task.action), style: const TextStyle(color: AsoudColors.warning, fontSize: 11)),
          if (task.dueOn != null) ...[
            Row(children: [
              Icon(
                  overdue
                      ? Icons.warning_amber_rounded
                      : Icons.schedule_rounded,
                  size: 17,
                  color: overdue ? AsoudColors.danger : AsoudColors.warning),
              const SizedBox(width: 5),
              Text(
                overdue ? 'مهلت انجام گذشته است' : 'دارای مهلت انجام',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: overdue ? AsoudColors.danger : AsoudColors.warning,
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  formatJalaliDateTimeIso(
                      task.dueOn!.toLocal().toIso8601String()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9, color: AsoudColors.muted),
                ),
              ),
            ]),
            const SizedBox(height: 10),
          ],
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Text(task.status == 'Open' ? 'بررسی درخواست' : 'مشاهده جزئیات',
                style: TextStyle(
                    color: AsoudColors.primary, fontWeight: FontWeight.w700)),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_left_rounded, color: AsoudColors.primary),
          ]),
        ]),
      ));
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks();
  @override
  Widget build(BuildContext context) => const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.task_alt_rounded, size: 54, color: AsoudColors.success),
          SizedBox(height: 12),
          Text('کاری با این وضعیت در کارتابل شما نیست.',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}
