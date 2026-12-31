import '../../data/generic_request_repository.dart';
import 'request_flow_pages.dart' show RequestDetailPage;
import 'dart:async';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/network/api_exception.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../domain/entities/workflow_task.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../widgets/workflow_activity_timeline.dart';
import '../widgets/workflow_manual_start_dialog.dart';
import '../../../directives/presentation/directive_pages.dart';
import '../../../secretariats/data/letter_repository.dart';
import '../../../secretariats/presentation/letter_pages.dart';

class WorkflowInstanceDetailPage extends StatefulWidget {
  const WorkflowInstanceDetailPage({required this.instance, super.key});
  final String instance;

  @override
  State<WorkflowInstanceDetailPage> createState() => _WorkflowInstanceDetailPageState();
}

class _WorkflowInstanceDetailPageState extends State<WorkflowInstanceDetailPage>
    with WidgetsBindingObserver {
  Future<WorkflowInstanceDetail>? _future;
  StreamSubscription<bool>? _authentication;
  int _generation = 0;
  bool _loadingOlder = false;
  String? _historyError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_future != null) return;
    WidgetsBinding.instance.addObserver(this);
    _future = context.read<WorkflowTaskRepository>().getInstance(widget.instance);
    try {
      _authentication = context.read<FrappeApiClient>().authenticationChanges.listen((_) {
        if (mounted) _reload();
      });
    } on ProviderNotFoundException { /* Repository-only preview. */ }
  }

  void _reload() {
    ++_generation;
    setState(() {
      _loadingOlder = false;
      _historyError = null;
      _future = context.read<WorkflowTaskRepository>().getInstance(widget.instance);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  @override
  void dispose() {
    ++_generation;
    WidgetsBinding.instance.removeObserver(this);
    _authentication?.cancel().ignore();
    super.dispose();
  }

  Future<void> _older(WorkflowInstanceDetail detail) async {
    final repository = context.read<WorkflowTaskRepository>();
    final cursor = detail.historyNextCursor;
    if (_loadingOlder || cursor == null || repository is! WorkflowHistoryRepository) return;
    final generation = _generation;
    setState(() { _loadingOlder = true; _historyError = null; });
    try {
      final page = await (repository as WorkflowHistoryRepository).getInstanceHistory(widget.instance, cursor);
      if (!mounted || generation != _generation) return;
      final activities = {for (final row in [...page.activities, ...detail.activities]) row.id: row}.values.toList();
      setState(() {
        _loadingOlder = false;
        _future = Future.value(WorkflowInstanceDetail(summary: page.summary,
          activities: activities, canRestart: page.canRestart, historyNextCursor: page.historyNextCursor));
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (error is ApiException && {ApiFailureKind.forbidden, ApiFailureKind.unauthenticated}.contains(error.kind)) {
        _reload();
        return;
      }
      setState(() { _loadingOlder = false; _historyError = failureMessage(error); });
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<WorkflowInstanceDetail>(
        key: ValueKey(_generation),
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _shell(const Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasError) {
            return _shell(
                Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(failureMessage(snapshot.error)),
                  TextButton(onPressed: _reload, child: const Text('تلاش دوباره')),
                ])));
          }
          final detail = snapshot.requireData;
          if (detail.summary.referenceDoctype ==
                  'ASOUD Internal Communication' &&
              detail.summary.workflowDefinition
                  .startsWith('ASOUD-DIRECTIVE-')) {
            return DirectiveDetailPage(id: detail.summary.referenceName, company: detail.summary.company);
          }
          return _shell(ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (detail.summary.localOnly) const AsoudOfflinePreviewBanner(),
              _InstanceStatusCard(item: detail.summary),
              if (detail.summary.referenceDoctype == 'ASOUD Workflow Request' &&
                  detail.summary.referenceName.isNotEmpty)
                OutlinedButton.icon(icon: const Icon(Icons.description_outlined),
                  label: const Text('درخواست اصلی، پیوست‌ها و عملیات مجاز'),
                  onPressed: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RequestDetailPage(
                      name: detail.summary.referenceName,
                      repository: GenericRequestRepository(context.read<FrappeApiClient>(), detail.summary.company),
                      tasks: context.read<WorkflowTaskRepository>())));
                    if (mounted) _reload();
                  }),
              if (detail.summary.referenceDoctype == 'ASOUD Internal Communication' &&
                  detail.summary.referenceName.isNotEmpty && !detail.summary.localOnly)
                OutlinedButton.icon(
                  icon: const Icon(Icons.mail_outline),
                  label: const Text('مشاهده نامه اصلی'),
                  onPressed: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => LetterDetailPage(
                        repository: LetterRepository(context.read<FrappeApiClient>(), detail.summary.company),
                        name: detail.summary.referenceName)));
                    if (mounted) _reload();
                  }),
              if (detail.canRestart && !detail.summary.localOnly) ...[
                const SizedBox(height: 12),
                FilledButton.icon(icon: const Icon(Icons.restart_alt), label: const Text('شروع مجدد با ثبت علت'),
                  onPressed: () async {
                    final id = await showDialog<String>(context: context, barrierDismissible: false,
                      builder: (_) => WorkflowManualStartDialog(client: context.read<FrappeApiClient>(),
                        definition: detail.summary.workflowDefinition, restarting: true,
                        company: detail.summary.company,
                        initialSubject: detail.summary.subject, referenceDoctype: detail.summary.referenceDoctype,
                        referenceName: detail.summary.referenceName));
                    if (id != null && context.mounted) {
                      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                        builder: (_) => WorkflowInstanceDetailPage(instance: id)));
                    }
                  }),
              ],
              const SizedBox(height: 16),
              const AsoudSectionTitle(title: 'تاریخچه گردش درخواست'),
              if (detail.activities.isEmpty &&
                  detail.summary.status != 'Running')
                const _EmptyTimeline()
              else
                WorkflowActivityTimeline(
                  activities: detail.activities,
                  pending: detail.summary.status == 'Running',
                  pendingLabel: 'در حال گردش',
                ),
              if (_historyError != null) Text(_historyError!),
              if (detail.historyNextCursor != null && context.read<WorkflowTaskRepository>() is WorkflowHistoryRepository)
                TextButton(onPressed: _loadingOlder ? null : () => _older(detail),
                  child: Text(_loadingOlder ? 'در حال دریافت…' : 'سوابق قدیمی‌تر')),
            ],
          ));
        },
      );

  Widget _shell(Widget body) => Scaffold(
        appBar: const AsoudHeader(
          title: 'پیگیری درخواست',
          subtitle: 'مرحله، مسئول فعلی و تاریخچه اقدامات',
        ),
        body: body,
      );
}

typedef _InstanceStatusCard = WorkflowInstanceOverviewCard;

class WorkflowInstanceOverviewCard extends StatelessWidget {
  const WorkflowInstanceOverviewCard({required this.item, super.key});
  final WorkflowInstanceSummary item;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AsoudColors.border),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item.subject,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          _row('وضعیت', _status(item)),
          _row(
              'مرحله فعلی',
              item.currentStageTitle.isEmpty
                  ? 'پایان‌یافته'
                  : persianWorkflowStageTitle(item.currentStageTitle)),
          _row(
              'مسئول فعلی',
              item.currentAssignees.isEmpty
                  ? 'بدون مسئول باز'
                  : item.assigneeNames.isEmpty ? 'مسئول اقدام' : item.assigneeNames.map((name) => name.contains('@') ? '\u2066$name\u2069' : name).join('، ')),
          if (item.referenceName.isNotEmpty)
            _row('سند مرتبط',
                '${persianDoctypeLabel(item.referenceDoctype)} • ${item.referenceName}'),
        ]),
      );

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 2,
            child: Tooltip(
              message: label,
              child: Text(label,
                  softWrap: true,
                  style:
                      const TextStyle(fontSize: 10, color: AsoudColors.muted)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Tooltip(
              message: value,
              child: Text(value,
                  softWrap: true,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      );
}

class _EmptyTimeline extends StatelessWidget {
  const _EmptyTimeline();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(18),
        child: Text('هنوز اقدامی برای این درخواست ثبت نشده است.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
      );
}

String _status(WorkflowInstanceSummary item) {
  if (item.status == 'Failed' && item.endOutcome == 'Stopped') {
    return 'متوقف شد';
  }
  return switch (item.status) {
    'Running' => 'در حال گردش',
    'Completed' => 'تکمیل‌شده',
    'Rejected' => 'ردشده',
    'Cancelled' => 'لغوشده',
    'Failed' => 'ناموفق',
    _ => item.status,
  };
}
