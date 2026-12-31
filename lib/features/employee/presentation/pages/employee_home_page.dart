import 'dart:async';
import '../../../hr/presentation/widgets/announcement_detail.dart';
import '../../../hr/presentation/widgets/announcement_editor.dart';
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
import '../../../workflows/data/repositories/frappe_workflow_notification_repository.dart';
import '../../data/demo/employee_demo_data.dart';
import '../../data/self_service_repository.dart';
import 'my_attendance_page.dart';

part 'daily_work_view.dart';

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
  Timer? _notificationTimer;
  StreamSubscription<bool>? _session;
  bool _sessionInvalid = false, _refreshing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _session ??= (files.client is FrappeClient ? (files.client as FrappeClient).accessChanges
        : files.client.authenticationChanges).listen((authenticated) {
      if (!mounted) return;
      setState(() { _sessionInvalid = !authenticated; homeData = null; });
      if (authenticated) _reload();
    });
    _notificationTimer ??= Timer.periodic(const Duration(seconds: 45), (_) {
      if (mounted && !_sessionInvalid && !_refreshing && !widget.demoPreview &&
          ModalRoute.of(context)?.isCurrent == true && TickerMode.of(context) &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _reload();
    });
  }

  @override
  void dispose() { _notificationTimer?.cancel(); _session?.cancel(); super.dispose(); }
  late final PersonnelFileRepository files = widget.files ??
      context.read<PersonnelFileRepository?>() ??
      PersonnelFileRepository(context.read<FrappeApiClient>());
  Future<EmployeeHome> _loadHome() async => widget.demoPreview
      ? demoEmployeeHome()
      : widget.dailyWork
          ? await files.myDailyWork(widget.company)
          : await files.myHome();
  late Future<EmployeeHome> future = _loadHome();
  EmployeeHome? homeData;
  late Future<Capabilities> capabilities =
      capabilitiesOf(context, offlinePreview: widget.demoPreview);
  int refreshVersion = 0;

  @override
  void didUpdateWidget(covariant EmployeeHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.company != oldWidget.company ||
            widget.dailyWork != oldWidget.dailyWork ||
            widget.demoPreview != oldWidget.demoPreview) {
      future = _loadHome();
      homeData = null;
    }
  }

  Future<void> _reload() async {
    if (!mounted || _sessionInvalid) return;
    _refreshing = true;
    final next = _loadHome();
    setState(() {
      future = next;
      homeData = null;
      capabilities =
          capabilitiesOf(context, offlinePreview: widget.demoPreview);
      refreshVersion++;
    });
    await next.catchError((_) => EmployeeHome.fromJson(const {}));
    _refreshing = false;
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
                _push(GenericRequestsPage(company: widget.company, personalWorkspace: true));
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
  Widget build(BuildContext context) => _sessionInvalid
      ? const Center(child: Text('نشست تغییر کرده است؛ دوباره وارد شوید.')) : widget.dailyWork
      ? _dailyWork()
      : Directionality(
          textDirection: TextDirection.rtl,
          child: ColoredBox(
              color: const Color(0xFFF6F8FC),
              child: SafeArea(
                  child: Column(children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    child: FutureBuilder<EmployeeHome>(
                              future: future,
                              builder: (context, home) => _TopBar(
                                  company: widget.company,
                                  now: widget.now ?? DateTime.now(),
                                  unread: home.connectionState == ConnectionState.done && !home.hasError
                                      ? home.data?.counts.unreadNotifications : null,
                                  onProfile: _profile,
                                  onNotifications: () =>
                                      _push(WorkflowNotificationsPage(company: widget.company))),
                            )),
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
                                      if (access.data?.canSeeReports == true)
                                        (
                                          'گزارش‌ها',
                                          Icons.bar_chart_rounded,
                                          AsoudColors.purple,
                                          () => _push(ReportsHubPage(company: widget.company))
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

  Widget _dailyWork() => _DailyWorkView(
        company: widget.company,
        data: future,
        refresh: _reload,
        files: files,
        attendance: () => MyAttendancePage(repository: _selfService),
        open: _push,
        preview: widget.demoPreview,
        now: widget.now,
      );
}

class _TopBar extends StatelessWidget {
  const _TopBar(
      {required this.company,
      required this.now,
      required this.unread,
      required this.onNotifications,
      required this.onProfile});
  final int? unread;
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
                  isLabelVisible: unread == null || unread! > 0,
                  label: Text(unread == null ? '—' : toPersianDigits(unread!)),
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
  const _DateCard({required this.home, required this.now});
  final EmployeeHome home;
  final DateTime now;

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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
          color: AsoudColors.primary.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(formatJalaliLong(now),
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(status, style: const TextStyle(fontSize: 12)),
        ])),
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
  final VoidCallback? onTap;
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
                                    child: Text(action.onTap == null
                                        ? 'در دسترس نیست'
                                        : action.subtitle,
                                        maxLines: 1,
                                        style: const TextStyle(fontSize: 10)))),
                          ]))),
          ]);
}

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({required this.announcement, this.onTap, super.key});
  final Announcement announcement;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: InkWell(onTap: onTap, child: Padding(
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
                    if (announcement.important) const Text('مهم', style: TextStyle(color: AsoudColors.warning)),
                    if (announcement.isRead) const Text('مطالعه شده', style: TextStyle(color: AsoudColors.muted, fontSize: 10)),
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
        )),
      );
}

/// «اطلاعیه‌ها»: every public, unexpired announcement.
class AnnouncementsPage extends StatefulWidget {
  const AnnouncementsPage(
      {required this.repository, this.demoItems, super.key});
  final PersonnelFileRepository repository;

  /// Preview rows are used only without an authenticated session.
  final List<Announcement>? demoItems;

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {
  int _page = 0;
  bool _managing = false;
  Map<String, dynamic> _management = const {};
  bool get _demo => widget.demoItems != null && !widget.repository.client.isAuthenticated;
  Future<List<Announcement>> _load() async {
    if (_demo) return widget.demoItems!;
    if (!widget.repository.client.isAuthenticated) return widget.repository.announcements();
    final management = await widget.repository.announcementManagement(start: _page * 50);
    if (!mounted) return [];
    _management = management;
    if (_managing) return ((management['items'] as List?) ?? const []).whereType<Map>()
      .map((row) => Announcement.fromJson(Map<String, dynamic>.from(row))).toList();
    return _page == 0 ? widget.repository.announcements() : widget.repository.announcementPage(_page * 50);
  }

  Future<void> _edit([String? name]) async {
    await showAnnouncementEditor(context, widget.repository, _management, name: name);
    if (mounted) setState(() { future = _load(); });
  }
  late Future<List<Announcement>> future = _load();
  StreamSubscription<bool>? _session;
  String? _sessionError;

  @override
  void initState() {
    super.initState();
    _session = (widget.repository.client is FrappeClient
        ? (widget.repository.client as FrappeClient).accessChanges
        : widget.repository.client.authenticationChanges).listen((authenticated) {
      if (!mounted) return;
      setState(() {
        _sessionError = authenticated ? null : 'نشست تغییر کرده است؛ دوباره وارد شوید.';
        _management = const {};
        if (authenticated) {
          _page = 0;
          future = _load();
        }
      });
    });
  }

  @override
  void dispose() {
    _session?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: const AsoudHeader(title: 'اطلاعیه‌ها'),
          body: FutureBuilder<List<Announcement>>(
            future: future,
            builder: (context, snapshot) {
              if (_sessionError != null) return Center(child: Text(_sessionError!));
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                      onPressed: () => setState(() {
                            future = _load();
                          }),
                      child:
                          Text('${_errorText(snapshot.error!)} تلاش دوباره')),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.data!.isEmpty && _page == 0 && _management['can_create'] != true && _management['can_write'] != true) {
                return const Center(
                    child: Text('اطلاعیه‌ای وجود ندارد.',
                        style: TextStyle(color: AsoudColors.muted)));
              }
              return ListView(padding: const EdgeInsets.all(16), children: [
                if (!_demo && _management['can_create'] == true)
                  TextButton.icon(onPressed: _edit, icon: const Icon(Icons.add), label: const Text('ایجاد اطلاعیه')),
                if (!_demo && _management['can_write'] == true)
                  SwitchListTile(title: const Text('مدیریت و پیش‌نویس‌ها'), value: _managing,
                    onChanged: (value) => setState(() { _managing = value; _page = 0; future = _load(); })),
                for (final item in snapshot.data!)
                  AnnouncementCard(announcement: item, onTap: _demo ? null : () async {
                    if (_managing) {
                      await _edit(item.name);
                    } else {
                      await showAnnouncementDetail(context, widget.repository.client, item.name);
                    }
                    if (mounted) setState(() { future = _load(); });
                  }),
                if (!_demo) Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  TextButton(onPressed: _page == 0 ? null : () => setState(() {
                    _page--; future = _load();
                  }), child: const Text('صفحه قبل')),
                  TextButton(onPressed: snapshot.data!.length < 50 ? null : () => setState(() {
                    _page++; future = _load();
                  }), child: const Text('صفحه بعد')),
                ]),
              ]);
            },
          ),
        ),
      );
}
