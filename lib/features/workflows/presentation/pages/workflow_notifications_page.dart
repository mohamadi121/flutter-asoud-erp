import '../../../hr/presentation/widgets/announcement_detail.dart';
import '../../../directives/presentation/directive_pages.dart';
import '../../../secretariats/data/letter_repository.dart';
import '../../../secretariats/presentation/letter_pages.dart';
import 'dart:async';
import 'package:url_launcher/url_launcher.dart';
import '../../../calendar/calendar_page.dart';
import '../../../form_builder/form_repository.dart';
import '../../../form_builder/form_runtime/traffic_request_details.dart';
import '../../data/generic_request_repository.dart';
import 'request_flow_pages.dart';
import 'workflow_task_detail_page.dart';
import '../../../../core/network/frappe_client.dart';
import '../../data/repositories/frappe_workflow_notification_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../domain/entities/workflow_notification.dart';
import '../../domain/repositories/workflow_notification_repository.dart';
import '../cubit/workflow_notifications_cubit.dart';
import '../../../../core/utils/failure_message.dart';
import 'workflow_instance_detail_page.dart';
import '../../../hr/data/correspondence_repository.dart';
import '../../../hr/presentation/pages/correspondence_page.dart';

class WorkflowNotificationsPage extends StatelessWidget {
  const WorkflowNotificationsPage({super.key, this.repository, this.company});
  final WorkflowNotificationRepository? repository;
  final String? company;

  @override
  Widget build(BuildContext context) => BlocProvider(
        key: ValueKey((company, repository)),
        create: (_) => WorkflowNotificationsCubit(
          repository ?? (company != null && context.read<FrappeApiClient>().isAuthenticated
            ? FrappeWorkflowNotificationRepository(context.read<FrappeApiClient>(),
                company: company == '__all_offices__' ? null : company)
            : context.read<WorkflowNotificationRepository>()),
        )..load(),
        child: const _View(),
      );
}

class _View extends StatefulWidget {
  const _View();
  @override
  State<_View> createState() => _ViewState();
}

class _ViewState extends State<_View> with WidgetsBindingObserver {
  Timer? _timer;
  StreamSubscription<bool>? _session;
  bool _connected = false;
  bool? _authenticated;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => _refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_connected) return;
    _connected = true;
    try {
      final client = context.read<FrappeApiClient>();
      _authenticated = client.isAuthenticated;
      _session = client.authenticationChanges.listen((authenticated) {
        _authenticated = authenticated;
        if (!mounted) return;
        context.read<WorkflowNotificationsCubit>().invalidate();
        if (authenticated) _refresh();
      });
    } on ProviderNotFoundException { /* Repository-only demo and widget tests. */ }
  }

  void _refresh() {
    if (!mounted || _authenticated == false || ModalRoute.of(context)?.isCurrent != true ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden) {
      return;
    }
    final cubit = context.read<WorkflowNotificationsCubit>();
    if (cubit.canRefresh) unawaited(cubit.load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _session?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const AsoudHeader(
          title: 'اعلان‌ها',
          subtitle: 'رویدادها و کارهای جدید دفتر',
        ),
        body:
            BlocBuilder<WorkflowNotificationsCubit, WorkflowNotificationsState>(
                builder: (context, state) {
          if (state.status == WorkflowNotificationsStatus.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.status == WorkflowNotificationsStatus.failure) {
            return ErrorState(
                failure: state.message ?? 'دریافت اعلان‌ها ممکن نشد.',
                onRetry: context.read<WorkflowNotificationsCubit>().load);
          }
          return RefreshIndicator(
            onRefresh: context.read<WorkflowNotificationsCubit>().load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                if (state.offline) const AsoudOfflinePreviewBanner(),
                AsoudSegmentedControl<bool>(
                  value: state.unreadOnly,
                  options: const [
                    AsoudSegmentedOption(value: false, label: 'همه'),
                    AsoudSegmentedOption(value: true, label: 'خوانده‌نشده'),
                  ],
                  onChanged: (value) => context
                      .read<WorkflowNotificationsCubit>()
                      .load(unreadOnly: value),
                ),
                const SizedBox(height: 12),
                Text('خوانده‌نشده: ${toPersianDigits(state.unreadCount)}'),
                if (state.message != null) Text(state.message!),
                TextButton(onPressed: state.busy || state.unreadCount == 0 ? null
                  : context.read<WorkflowNotificationsCubit>().markAllRead,
                  child: const Text('خوانده‌شده کردن همهٔ اعلان‌های مجاز')),
                if (state.items.isEmpty)
                  const _Empty()
                else
                  for (final item in state.items) _NotificationCard(item: item),
                if (state.nextCursor != null) TextButton(
                  onPressed: state.busy ? null : context.read<WorkflowNotificationsCubit>().loadMore,
                  child: Text(state.busy ? 'در حال دریافت…' : 'اعلان‌های بیشتر')),
              ],
            ),
          );
        }),
      );
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item});
  final WorkflowNotification item;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 9),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            final read = await context.read<WorkflowNotificationsCubit>().markRead(item);
            if (!read) return;
            if (context.mounted && item.instance.isNotEmpty) {
              await openNotificationTarget(context, item);
              if (context.mounted) await context.read<WorkflowNotificationsCubit>().load();
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AsoudIconBox(
                icon: item.isRead
                    ? Icons.notifications_none_rounded
                    : Icons.notifications_active_rounded,
                color: item.isRead ? AsoudColors.muted : AsoudColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(persianNotificationTitle(item.title),
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w900)),
                      ),
                      if (!item.isRead)
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: AsoudColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ]),
                    if (item.message.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(item.message,
                          style: const TextStyle(
                              fontSize: 10, color: AsoudColors.muted)),
                    ],
                    const SizedBox(height: 7),
                    Text(switch (item.documentType) {
                      'ASOUD Workflow Instance' => 'گردش کار',
                      'ASOUD Workflow Task' => 'وظیفه',
                      'ASOUD Workflow Request' => 'درخواست',
                      'ASOUD Form Entry' => 'فرم',
                      'ASOUD Internal Communication' => item.target['kind'] == 'Directive' ? 'دستور' : 'مکاتبه',
                      'Event' => 'یادآور تقویم',
                      'Note' => 'اطلاعیه',
                      _ => 'سند',
                    }, style: const TextStyle(fontSize: 10, color: AsoudColors.muted)),
                    Text(
                      formatDateTimeJalali(item.createdAt),
                      style: const TextStyle(
                          fontSize: 9, color: AsoudColors.muted),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(top: 90),
        child: Column(children: [
          AsoudIconBox(
              icon: Icons.notifications_off_outlined,
              color: AsoudColors.warning,
              size: 52),
          SizedBox(height: 12),
          Text('اعلانی برای نمایش وجود ندارد.',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
}

Future<void> openNotificationTarget(BuildContext context, WorkflowNotification item) async {
  final routeType = '${item.target['route_type'] ?? item.documentType}';
  final routeName = '${item.target['route_name'] ?? item.instance}';
  if (routeType == 'ASOUD Workflow Instance') {
    await Navigator.push<void>(context, MaterialPageRoute(
      builder: (_) => WorkflowInstanceDetailPage(instance: routeName)));
    return;
  }
  final client = context.read<FrappeApiClient>();
  if (item.documentType == 'Note') {
    await showAnnouncementDetail(context, client, item.instance);
    return;
  }
  if (item.documentType == 'ASOUD Internal Communication' && item.target['kind'] == 'Directive') {
    await Navigator.push<void>(context, MaterialPageRoute(
      builder: (_) => DirectiveDetailPage(id: item.instance, company: item.company)));
    return;
  }
  if (item.documentType == 'ASOUD Internal Communication' && item.target['kind'] == 'Formal Letter') {
    await Navigator.push<void>(context, MaterialPageRoute(
      builder: (_) => LetterDetailPage(repository: LetterRepository(client, item.company), name: item.instance)));
    return;
  }
  if (item.documentType == 'ASOUD Internal Communication') {
    try {
      await openCorrespondenceDetail(context, CorrespondenceRepository(client, item.company), item.instance);
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failureMessage(error))));
    }
    return;
  }
  final Widget? page = switch (item.documentType) {
    'ASOUD Workflow Instance' => WorkflowInstanceDetailPage(instance: item.instance),
    'ASOUD Workflow Task' => WorkflowTaskDetailPage(task: item.instance),
    'ASOUD Workflow Request' => RequestDetailPage(name: item.instance,
      repository: GenericRequestRepository(client, item.company)),
    'ASOUD Form Entry' => TrafficRequestDetailsPage(
      repository: FormRepository(client, item.company), entry: item.instance,
      genericTitle: 'جزئیات درخواست'),
    'Event' => AsoudCalendar(company: item.company,
        initialDate: DateTime.tryParse('${item.target['date'] ?? ''}'),
        focusReminderId: item.target['calendar_id']?.toString()),
    _ => null,
  };
  if (page != null) {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));
    return;
  }
  // Native Desk remains the existing authorized detail for standard documents.
  if (client is FrappeClient && client.isAuthenticated && item.instance.isNotEmpty) {
    final route = item.documentType.toLowerCase().replaceAll(' ', '-');
    final uri = Uri.parse(client.serverIdentity).resolve(
      '/app/${Uri.encodeComponent(route)}/${Uri.encodeComponent(item.instance)}');
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('باز کردن مقصد اعلان ممکن نشد.')));
  }
}
