import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/auth/capabilities.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../hr/data/personnel_file_repository.dart';
import '../../../workflows/presentation/widgets/home_inbox_summary.dart';
import '../../../workflows/presentation/pages/cartable_page.dart';
import '../../../calendar/calendar_page.dart';
import '../../../dashboard/presentation/pages/sync_status_indicator.dart';
import '../../../dashboard/presentation/pages/sync_queue_page.dart';
import '../../../hr/domain/personnel_file.dart';
import '../../../hr/presentation/pages/hr_home_page.dart';
import '../../../reports/presentation/pages/reports_hub_page.dart';
import '../../../request_templates/presentation/pages/request_list_pages.dart';
import '../../../workflows/presentation/pages/generic_request_page.dart';
import 'my_info_page.dart';
import '../widgets/employee_photo.dart';
import '../../../workflows/domain/entities/workflow_notification.dart';
import '../../../workflows/domain/repositories/workflow_notification_repository.dart';
import '../../../workflows/presentation/pages/workflow_notifications_page.dart';
import '../../data/demo/employee_demo_data.dart';
import '../../data/self_service_repository.dart';
import 'my_attendance_page.dart';

String _errorText(Object error) =>
    error is ApiException ? error.message : 'دریافت اطلاعات ممکن نشد.';

/// Shared personal home: profile, existing inbox and calendar.
class EmployeeHomePage extends StatefulWidget {
  const EmployeeHomePage({
    required this.company,
    this.files,
    this.selfService,
    this.onOpenTab,
    this.notifications,
    this.now,
    this.demoPreview = false,
    this.dailyWork = false,
    this.onOperations,
    this.statusBanner,
    super.key,
  });

  final String company;
  final Widget? statusBanner;
  final VoidCallback? onOperations;
  final WorkflowNotificationRepository? notifications;
  final DateTime? now;
  final PersonnelFileRepository? files;
  final SelfServiceRepository? selfService;

  /// Shows the offline-preview demo rows instead of calling the repository.
  final bool demoPreview;
  final bool dailyWork;

  /// Switches the shell tab (1 کارتابل, 2 درخواست‌ها, 3 مکاتبات).
  final ValueChanged<int>? onOpenTab;

  @override
  State<EmployeeHomePage> createState() => _EmployeeHomePageState();
}

class _EmployeeHomePageState extends State<EmployeeHomePage> {
  late final PersonnelFileRepository files = widget.files ??
      context.read<PersonnelFileRepository?>() ??
      PersonnelFileRepository(context.read<FrappeApiClient>());
  Future<EmployeeHome> _loadHome() async =>
      widget.demoPreview ? demoEmployeeHome() : await files.myHome();
  late Future<EmployeeHome> future = _loadHome();
  EmployeeHome? homeData;
  late Future<Capabilities> capabilities =
      capabilitiesOf(context, offlinePreview: widget.demoPreview);
  late final WorkflowNotificationRepository? notifications =
      widget.notifications ?? context.read<WorkflowNotificationRepository?>();
  late Future<List<WorkflowNotification>> notices =
      notifications?.getNotifications() ?? Future.value([]);
  int refreshVersion = 0;

  Future<void> _reload() async {
    final next = _loadHome();
    setState(() {
      future = next;
      homeData = null;
      notices = notifications?.getNotifications() ?? Future.value([]);
      capabilities =
          capabilitiesOf(context, offlinePreview: widget.demoPreview);
      refreshVersion++;
    });
    await next.catchError((_) => EmployeeHome.fromJson(const {}));
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _reload();
  }

  void _profile() => _push(MyInfoPage(repository: files));

  SelfServiceRepository get _selfService =>
      widget.selfService ??
      SelfServiceRepository(context.read<FrappeApiClient>());

  void _operations(EmployeeHome? home) {
    if (widget.onOperations != null) {
      widget.onOperations!();
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: const AsoudHeader(title: 'عملیات'),
        body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(16), children: [
          if (home != null)
            _DateCard(home: home, now: widget.now ?? DateTime.now()),
          const SizedBox(height: 12),
          _QuickActions(actions: [
            _Action(
                'درخواست‌ها', Icons.description_outlined, AsoudColors.primary,
                badge: home?.counts.openRequests ?? 0, onTap: () {
              if (widget.onOpenTab != null) {
                Navigator.pop(context);
                widget.onOpenTab!(2);
              } else {
                _push(GenericRequestsPage(company: widget.company));
              }
            }),
            _Action('حضور و غیاب', Icons.schedule_rounded, AsoudColors.success,
                onTap: () => _push(MyAttendancePage(repository: _selfService))),
            _Action('گزارش کار', Icons.fact_check_outlined, AsoudColors.warning,
                onTap: () => _push(WorkReportsPage(company: widget.company))),
            _Action('مکاتبات', Icons.mail_outline_rounded, AsoudColors.purple,
                onTap: () {
              if (widget.onOpenTab != null) {
                Navigator.pop(context);
                widget.onOpenTab!(3);
              } else {
                _push(HrCommunicationsPage(company: widget.company));
              }
            }),
            _Action('پرونده من', Icons.badge_outlined, AsoudColors.cyan,
                onTap: () => _push(MyInfoPage(repository: files))),
            _Action('مدارک', Icons.folder_outlined, AsoudColors.danger,
                onTap: () =>
                    _push(MyInfoPage(repository: files, showDocuments: true))),
            _Action('مرخصی', Icons.beach_access_outlined, AsoudColors.success,
                onTap: () =>
                    _push(LeaveRequestsListPage(company: widget.company))),
            _Action('درخواست خرید', Icons.shopping_cart_outlined,
                AsoudColors.primary,
                onTap: () =>
                    _push(PurchaseRequestsListPage(company: widget.company))),
            _Action('تأمین کالا / خدمات', Icons.inventory_2_outlined,
                AsoudColors.cyan,
                onTap: () =>
                    _push(SupplyRequestsListPage(company: widget.company))),
          ]),
        ])),
      ),
    ))
        .then((_) {
      if (mounted) _reload();
    });
  }

  @override
  Widget build(BuildContext context) => widget.dailyWork
      ? _dailyWork()
      : Directionality(
          textDirection: TextDirection.rtl,
          child: ColoredBox(
              color: const Color(0xFFF6F8FC),
              child: SafeArea(
                  child: Column(children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    child: FutureBuilder<List<WorkflowNotification>>(
                        future: notices,
                        builder: (context, alerts) =>
                            FutureBuilder<EmployeeHome>(
                              future: future,
                              builder: (context, home) => _TopBar(
                                  company: widget.company,
                                  now: widget.now ?? DateTime.now(),
                                  unread: notifications != null
                                      ? alerts.data
                                              ?.where((n) => !n.isRead)
                                              .length ??
                                          0
                                      : home.data?.counts.unreadNotifications ??
                                          0,
                                  onProfile: _profile,
                                  onNotifications: () =>
                                      _push(const WorkflowNotificationsPage())),
                            ))),
                Expanded(
                    child: RefreshIndicator(
                        onRefresh: _reload,
                        child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            children: [
                              if (syncServiceOf(context) case final service?)
                                SyncStatusIndicator(
                                    service: service,
                                    hideWhenClear: true,
                                    onOpen: () =>
                                        openSyncQueue(context, service)),
                              if (widget.statusBanner != null) ...[
                                widget.statusBanner!,
                                const SizedBox(height: 10)
                              ],
                              FutureBuilder<EmployeeHome>(
                                  future: future,
                                  builder: (context, snapshot) {
                                    if (snapshot.hasData) {
                                      homeData = snapshot.data;
                                      return _Greeting(
                                          home: snapshot.data!,
                                          onTap: _profile);
                                    }
                                    return Card(
                                        margin: EdgeInsets.zero,
                                        color: Colors.white,
                                        child: ListTile(
                                            leading: const Icon(
                                                Icons.person_outline),
                                            title: const Text('پرونده من'),
                                            onTap: _profile,
                                            subtitle: Text(snapshot.hasError
                                                ? _errorText(snapshot.error!)
                                                : 'دریافت اطلاعات پرونده…'),
                                            trailing: snapshot.hasError
                                                ? IconButton(
                                                    tooltip: 'تلاش دوباره',
                                                    onPressed: _reload,
                                                    icon: const Icon(
                                                        Icons.refresh))
                                                : const SizedBox(
                                                    width: 20,
                                                    height: 20,
                                                    child:
                                                        CircularProgressIndicator(
                                                            strokeWidth: 2))));
                                  }),
                              if (widget.demoPreview)
                                const Text(
                                    'پیش‌نمایش آفلاین · اطلاعات شخصی نمونه است',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF2878DE))),
                              const SizedBox(height: 10),
                              HomeInboxSummary(
                                  key: ValueKey(
                                      'inbox:${widget.company}:$refreshVersion'),
                                  company: widget.company,
                                  now: widget.now),
                              const SizedBox(height: 10),
                              AsoudCalendar(
                                  key: ValueKey(
                                      'calendar:${widget.company}:$refreshVersion'),
                                  company: widget.company,
                                  compact: true,
                                  now: widget.now),
                              const SizedBox(height: 14),
                              const Text('دسترسی سریع',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 10),
                              FutureBuilder<Capabilities>(
                                  future: capabilities,
                                  builder: (context, access) {
                                    final actions = <(
                                      String,
                                      IconData,
                                      Color,
                                      VoidCallback
                                    )>[
                                      (
                                        'عملیات',
                                        Icons.apps_rounded,
                                        AsoudColors.primary,
                                        () => _operations(homeData)
                                      ),
                                      if (access.data?.canSeeAccounting == true)
                                        (
                                          'گزارش‌ها',
                                          Icons.bar_chart_rounded,
                                          AsoudColors.purple,
                                          () => _push(const ReportsHubPage())
                                        ),
                                      (
                                        'کارتابل',
                                        Icons.assignment_ind_outlined,
                                        AsoudColors.warning,
                                        () => _push(CartablePage(
                                            company: widget.company))
                                      ),
                                      (
                                        'پرونده من',
                                        Icons.badge_outlined,
                                        AsoudColors.cyan,
                                        _profile
                                      ),
                                    ];
                                    return GridView.count(
                                        crossAxisCount: 4,
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        mainAxisExtent: 84,
                                        mainAxisSpacing: 8,
                                        crossAxisSpacing: 8,
                                        children: [
                                          for (final action in actions)
                                            Card(
                                                margin: EdgeInsets.zero,
                                                color: const Color(0xFFF5F8FD),
                                                child: InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14),
                                                    onTap: action.$4,
                                                    child: Column(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                          AsoudIconBox(
                                                              icon: action.$2,
                                                              color: action.$3,
                                                              size: 34),
                                                          const SizedBox(
                                                              height: 6),
                                                          Text(action.$1,
                                                              textAlign:
                                                                  TextAlign
                                                                      .center,
                                                              style: const TextStyle(
                                                                  fontSize: 11,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700))
                                                        ]))),
                                        ]);
                                  }),
                            ]))),
              ]))),
        );

  Widget _dailyWork() => Directionality(
        textDirection: TextDirection.rtl,
        child: ColoredBox(
          color: const Color(0xFFF6F8FC),
          child: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: _reload,
              child: FutureBuilder<EmployeeHome>(
                future: future,
                builder: (context, profile) =>
                    FutureBuilder<List<WorkflowNotification>>(
                  future: notices,
                  builder: (context, alertSnapshot) {
                    final home = profile.data;
                    final alerts =
                        alertSnapshot.data ?? const <WorkflowNotification>[];
                    final unread = notifications == null
                        ? home?.counts.unreadNotifications ?? 0
                        : alerts.where((notice) => !notice.isRead).length;
                    void openAlerts() =>
                        _push(const WorkflowNotificationsPage());
                    void openAnnouncements() => _push(AnnouncementsPage(
                          repository: files,
                          demoItems:
                              widget.demoPreview ? demoAnnouncements() : null,
                        ));
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: IconButton(
                            tooltip: 'اعلان‌های من',
                            onPressed: openAlerts,
                            icon: Badge(
                              isLabelVisible: unread > 0,
                              label: Text(toPersianDigits(unread)),
                              child: const Icon(
                                  Icons.notifications_none_rounded,
                                  color: AsoudColors.primary),
                            ),
                          ),
                        ),
                        if (home != null) ...[
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                    child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        home.firstName.isEmpty
                                            ? 'سلام'
                                            : '👋 سلام ${home.firstName}',
                                        style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900)),
                                    const Text('روز خوبی داشته باشید',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: AsoudColors.muted)),
                                  ],
                                )),
                                Flexible(
                                    child: InkWell(
                                  key: const ValueKey('daily-work-my-profile'),
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _profile,
                                  child: Row(children: [
                                    Expanded(
                                        child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(home.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800)),
                                        if (home.designation.isNotEmpty)
                                          Text(home.designation,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 10,
                                                  color: AsoudColors.muted)),
                                        if (home.departmentName.isNotEmpty)
                                          Text(home.departmentName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 10,
                                                  color: AsoudColors.muted)),
                                        const Text('پروندهٔ من',
                                            style: TextStyle(
                                                fontSize: 10,
                                                color: AsoudColors.primary)),
                                      ],
                                    )),
                                    EmployeePhoto(
                                        name: home.name,
                                        recordId: home.photoRecord),
                                  ]),
                                )),
                              ]),
                          const SizedBox(height: 10),
                          _DateCard(
                              home: home,
                              now: widget.now ?? DateTime.now(),
                              compact: true),
                        ] else if (profile.hasError)
                          TextButton.icon(
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh),
                            label: Text(_errorText(profile.error!)),
                          )
                        else
                          const LinearProgressIndicator(),
                        if (widget.demoPreview)
                          const Text(
                              'پیش‌نمایش آفلاین · اطلاعات شخصی نمونه است'),
                        const SizedBox(height: 12),
                        _QuickActions(compact: true, actions: [
                          _Action('درخواست‌ها', Icons.calendar_month_outlined,
                              AsoudColors.purple,
                              badge: home?.counts.openRequests ?? 0, onTap: () {
                            if (widget.onOpenTab case final open?) {
                              open(2);
                            } else {
                              _push(
                                  GenericRequestsPage(company: widget.company));
                            }
                          }),
                          _Action('حضور و غیاب', Icons.schedule_rounded,
                              AsoudColors.primary,
                              onTap: () => _push(
                                  MyAttendancePage(repository: _selfService))),
                          _Action('گزارش کار', Icons.description_outlined,
                              AsoudColors.success,
                              onTap: () => _push(
                                  WorkReportsPage(company: widget.company))),
                          _Action('مکاتبات', Icons.mail_outline_rounded,
                              AsoudColors.success,
                              onTap: () => _push(HrCommunicationsPage(
                                  company: widget.company))),
                          _Action('اطلاعات من', Icons.person_outline,
                              AsoudColors.danger,
                              onTap: _profile),
                          _Action('مدارک', Icons.folder_outlined,
                              AsoudColors.warning,
                              onTap: () => _push(MyInfoPage(
                                  repository: files, showDocuments: true))),
                        ]),
                        const SizedBox(height: 12),
                        Row(children: [
                          const Expanded(
                              child: Text('اعلان‌ها',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w900))),
                          TextButton(
                              onPressed:
                                  alerts.isNotEmpty || notifications != null
                                      ? openAlerts
                                      : openAnnouncements,
                              child: const Text('مشاهدهٔ همه')),
                        ]),
                        if (alerts.isNotEmpty)
                          for (final notice in alerts.take(3))
                            Card(
                                color: Colors.white,
                                elevation: 0,
                                child: ListTile(
                                  dense: true,
                                  onTap: openAlerts,
                                  leading: AsoudIconBox(
                                    icon: notice.isRead
                                        ? Icons.notifications_none
                                        : Icons.notifications_active_outlined,
                                    color: AsoudColors.primary,
                                    size: 32,
                                  ),
                                  trailing: Icon(Icons.circle,
                                      size: 7,
                                      color: notice.isRead
                                          ? AsoudColors.muted
                                          : AsoudColors.primary),
                                  title: Text(notice.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: notice.message.isEmpty
                                      ? null
                                      : Text(notice.message,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis),
                                ))
                        else if (home != null && home.announcements.isNotEmpty)
                          for (final announcement in home.announcements.take(3))
                            InkWell(
                                onTap: openAnnouncements,
                                child: AnnouncementCard(
                                    announcement: announcement))
                        else if (alertSnapshot.hasError)
                          const Text('دریافت اعلان‌ها ممکن نشد.')
                        else if (alertSnapshot.connectionState ==
                                ConnectionState.done &&
                            home != null)
                          const Text('اعلانی برای نمایش نیست.'),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
}

class _TopBar extends StatelessWidget {
  const _TopBar(
      {required this.company,
      required this.now,
      required this.unread,
      required this.onNotifications,
      required this.onProfile});
  final int unread;
  final String company;
  final DateTime now;
  final VoidCallback onNotifications, onProfile;
  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text('دفتر کار فعال',
                    style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
                Text(company,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
              ])),
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Column(children: [
                Text('آسود',
                    style: TextStyle(
                        fontSize: 18,
                        color: Color(0xFF2878DE),
                        fontWeight: FontWeight.w800)),
                Text('ERP',
                    style: TextStyle(fontSize: 10, color: Color(0xFF2878DE))),
              ])),
          IconButton(
              tooltip: 'اعلان‌ها',
              onPressed: onNotifications,
              icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text(toPersianDigits(unread)),
                  child: const Icon(Icons.notifications_none_rounded))),
          IconButton(
              tooltip: 'پرونده من',
              onPressed: onProfile,
              icon: const Icon(Icons.account_circle_outlined)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          const Expanded(
              child: Text('خانه من',
                  style: TextStyle(
                      fontSize: 22,
                      color: Color(0xFF172B50),
                      fontWeight: FontWeight.w800))),
          Flexible(
              child: Text(formatJalaliLong(now),
                  textAlign: TextAlign.end,
                  style:
                      const TextStyle(fontSize: 12, color: AsoudColors.muted))),
        ]),
      ]);
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.home, required this.onTap});
  final EmployeeHome home;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      child: ListTile(
          onTap: onTap,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          leading: EmployeePhoto(name: home.name, recordId: home.photoRecord),
          title: Text(home.name,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          subtitle: Text(
              [home.designation, home.departmentName]
                  .where((v) => v.isNotEmpty)
                  .join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
          trailing: const Icon(Icons.chevron_left_rounded)));
}

class _DateCard extends StatelessWidget {
  const _DateCard(
      {required this.home, required this.now, this.compact = false});
  final EmployeeHome home;
  final DateTime now;
  final bool compact;

  String get status {
    if (home.adminIdentity && home.employee.isEmpty) {
      return 'حساب مدیر کل سیستم';
    }
    final checkin = home.lastCheckin;
    final date = DateTime.tryParse(checkin?.time ?? '');
    if (date == null ||
        date.year != now.year ||
        date.month != now.month ||
        date.day != now.day) {
      return 'امروز هنوز ورودی ثبت نشده';
    }
    final time = toPersianDigits(
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}');
    return '${checkin!.logType == 'OUT' ? 'خروج' : 'ورود'} امروز: $time';
  }

  @override
  Widget build(BuildContext context) => Container(
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 16, vertical: compact ? 8 : 12),
      decoration: BoxDecoration(
          color: AsoudColors.primary.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        if (compact) ...[
          const AsoudIconBox(
              icon: Icons.calendar_month_outlined,
              color: AsoudColors.primary,
              size: 34),
          const SizedBox(width: 8),
        ],
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(formatJalaliLong(now),
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(status, style: const TextStyle(fontSize: 12)),
        ])),
        if (!compact)
          const AsoudIconBox(
              icon: Icons.calendar_month_outlined,
              color: AsoudColors.primary,
              size: 40)
      ]));
}

class _Action {
  const _Action(this.label, this.icon, this.color,
      {required this.onTap, this.badge = 0});
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final int badge;
  String get subtitle => const {
        'درخواست‌ها': 'ثبت و پیگیری درخواست',
        'مرخصی': 'روزانه و ساعتی',
        'درخواست خرید': 'خرید کالا',
        'تأمین کالا / خدمات': 'تأمین از انبار یا خرید',
        'حضور و غیاب': 'ثبت ورود و خروج',
        'گزارش کار': 'ثبت گزارش روزانه',
        'مکاتبات': 'دریافت و ارسال نامه',
        'اطلاعات من': 'مشاهده پرونده',
        'پرونده من': 'مشاهده پرونده',
        'مدارک': 'مشاهده مدارک'
      }[label]!;
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.actions, this.compact = false});
  final List<_Action> actions;
  final bool compact;
  @override
  Widget build(BuildContext context) => GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: compact ? 91 : 112,
          children: [
            for (final action in actions)
              Material(
                  color: action.color.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                      onTap: action.onTap,
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Badge(
                                isLabelVisible: action.badge > 0,
                                label: Text(toPersianDigits(action.badge)),
                                child: AsoudIconBox(
                                    icon: action.icon,
                                    color: action.color,
                                    size: 38)),
                            const SizedBox(height: 6),
                            Text(action.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700)),
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(action.subtitle,
                                        maxLines: 1,
                                        style: const TextStyle(fontSize: 10)))),
                          ]))),
          ]);
}

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({required this.announcement, super.key});
  final Announcement announcement;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const AsoudIconBox(
                icon: Icons.campaign_outlined,
                color: AsoudColors.warning,
                size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(announcement.title,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800)),
                    if (announcement.summary.isNotEmpty)
                      Text(announcement.summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11,
                              color: AsoudColors.muted,
                              height: 1.6)),
                    const SizedBox(height: 2),
                    Text(formatJalaliIso(announcement.date),
                        style: const TextStyle(
                            fontSize: 10, color: AsoudColors.muted)),
                  ]),
            ),
          ]),
        ),
      );
}

/// «اطلاعیه‌ها»: every public, unexpired announcement.
class AnnouncementsPage extends StatefulWidget {
  const AnnouncementsPage(
      {required this.repository, this.demoItems, super.key});
  final PersonnelFileRepository repository;

  /// Preview rows; when set, the repository is not called.
  final List<Announcement>? demoItems;

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {
  late Future<List<Announcement>> future = widget.demoItems != null
      ? Future.value(widget.demoItems)
      : widget.repository.announcements();

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: const AsoudHeader(title: 'اطلاعیه‌ها'),
          body: FutureBuilder<List<Announcement>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                      onPressed: () => setState(() {
                            future = widget.demoItems != null
                                ? Future.value(widget.demoItems)
                                : widget.repository.announcements();
                          }),
                      child:
                          Text('${_errorText(snapshot.error!)} تلاش دوباره')),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.data!.isEmpty) {
                return const Center(
                    child: Text('اطلاعیه‌ای وجود ندارد.',
                        style: TextStyle(color: AsoudColors.muted)));
              }
              return ListView(padding: const EdgeInsets.all(16), children: [
                for (final item in snapshot.data!)
                  AnnouncementCard(announcement: item),
              ]);
            },
          ),
        ),
      );
}
