import 'dart:async';
import '../../../hr/domain/personnel_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../hr/data/personnel_file_repository.dart';
import '../../../hr/presentation/pages/hr_home_page.dart';
import '../../../auth/presentation/pages/account_security_page.dart';
import 'my_info_page.dart';
import '../../../workflows/presentation/pages/generic_request_page.dart';
import '../../../workflows/presentation/pages/workflow_notifications_page.dart';
import '../../../workflows/presentation/pages/cartable_page.dart';
import '../../data/demo/employee_demo_data.dart';
import '../../data/self_service_repository.dart';
import 'employee_home_page.dart';
import 'my_attendance_page.dart';

/// The employee's own panel: خانه · درخواست‌ها · مکاتبات · بیشتر.
class EmployeeShell extends StatefulWidget {
  const EmployeeShell({
    required this.company,
    this.files,
    this.selfService,
    this.initialTab = 0,
    super.key,
  });

  final String company;
  final PersonnelFileRepository? files;
  final SelfServiceRepository? selfService;
  final int initialTab;

  @override
  State<EmployeeShell> createState() => _EmployeeShellState();
}

class _EmployeeShellState extends State<EmployeeShell> {
  late int tab = widget.initialTab;
  late final PersonnelFileRepository files =
      widget.files ?? PersonnelFileRepository(context.read<FrappeApiClient>());
  late final SelfServiceRepository selfService = widget.selfService ??
      SelfServiceRepository(context.read<FrappeApiClient>());

  void _open(int index) => setState(() => tab = index);

  bool _previewFiles() {
    if (widget.files != null) return false;
    try {
      return AppConfig.offlineDemoMode &&
          !context.read<FrappeApiClient>().isAuthenticated;
    } catch (_) {
      return false;
    }
  }

  Widget _body() => switch (tab) {
        1 => CartablePage(company: widget.company, embedded: true),
        2 => GenericRequestsPage(company: widget.company, personalWorkspace: !_previewFiles()),
        3 => HrCommunicationsPage(company: widget.company),
        4 => _MoreTab(
            company: widget.company,
            files: files,
            selfService: selfService,
            previewDemo: _previewFiles()),
        5 => EmployeeHomePage(
            key: ValueKey((widget.company, 'daily-work')),
            company: widget.company,
            files: files,
            selfService: selfService,
            demoPreview: _previewFiles(),
            dailyWork: true,
            onOpenTab: _open),
        _ => EmployeeHomePage(
            company: widget.company,
            files: files,
            selfService: selfService,
            demoPreview: _previewFiles(),
            onOpenTab: _open),
      };

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: _body(),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab == 1
                ? 3
                : tab == 2
                    ? 1
                    : tab == 5
                        ? 2
                        : tab == 0
                            ? 0
                            : 4,
            onDestinationSelected: (index) =>
                _open(const [0, 2, 5, 1, 4][index]),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'خانه'),
              NavigationDestination(
                  icon: Icon(Icons.description_outlined), label: 'درخواست‌ها'),
              NavigationDestination(
                  icon: Icon(Icons.checklist_rounded),
                  selectedIcon:
                      Icon(Icons.checklist_rounded, color: AsoudColors.primary),
                  label: 'کارهای من'),
              NavigationDestination(
                  icon: Icon(Icons.assignment_ind_outlined), label: 'کارتابل'),
              NavigationDestination(
                  icon: Icon(Icons.more_horiz_rounded), label: 'بیشتر'),
            ],
          ),
        ),
      );
}

class _MoreTab extends StatefulWidget {
  const _MoreTab(
      {required this.company,
      required this.files,
      required this.selfService,
      this.previewDemo = false});
  final String company;
  final PersonnelFileRepository files;
  final SelfServiceRepository selfService;
  final bool previewDemo;
  @override
  State<_MoreTab> createState() => _MoreTabState();
}

class _MoreTabState extends State<_MoreTab> {
  String get company => widget.company;
  PersonnelFileRepository get files => widget.files;
  SelfServiceRepository get selfService => widget.selfService;
  bool get previewDemo => widget.previewDemo;
  late Future<EmployeeHome> _access = files.myDailyWork(company);
  StreamSubscription<bool>? _subscription;
  @override
  void initState() {
    super.initState();
    void reload(bool _) {
      if (!mounted) return;
      files.clearDailyWork();
      setState(() { _access = files.myDailyWork(company); });
    }
    final client = context.read<FrappeApiClient>();
    if (client is FrappeClient) {
      _subscription = client.accessChanges.listen(reload);
    }
  }
  @override
  void didUpdateWidget(_MoreTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != company) {
      files.clearDailyWork();
      _access = files.myDailyWork(company);
    }
  }
  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<EmployeeHome>(
    future: previewDemo ? null : _access,
    builder: (context, snapshot) {
    bool allowed(String key) => previewDemo || (snapshot.connectionState == ConnectionState.done &&
        snapshot.data?.dailyLinks[key] == true);
    void push(Widget page) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    final items = <(String, IconData, Color, VoidCallback?)>[
      (
        'پرونده من',
        Icons.badge_outlined,
        AsoudColors.cyan,
        () => push(MyInfoPage(repository: files))
      ),
      (
        'مدارک من',
        Icons.folder_outlined,
        AsoudColors.danger,
        () => push(MyInfoPage(repository: files, showDocuments: true))
      ),
      (
        'حضور و غیاب',
        Icons.schedule_rounded,
        AsoudColors.success,
        allowed('attendance') ? () => push(MyAttendancePage(repository: selfService)) : null
      ),
      (
        'گزارش کار',
        Icons.fact_check_outlined,
        AsoudColors.warning,
        allowed('report') ? () => push(WorkReportsPage(company: company)) : null
      ),
      (
        'اعلان‌های من',
        Icons.notifications_none_rounded,
        AsoudColors.primary,
        () => push(WorkflowNotificationsPage(company: company))
      ),
      (
        'حساب کاربری · امنیت حساب',
        Icons.shield_outlined,
        AsoudColors.cyan,
        () => push(const AccountSecurityPage())
      ),
      (
        'اطلاعیه‌های سازمان',
        Icons.campaign_outlined,
        AsoudColors.purple,
        () => push(AnnouncementsPage(
            repository: files,
            demoItems: previewDemo ? demoAnnouncements() : null))
      ),
    ];
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('بیشتر',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        if (snapshot.hasError) TextButton(onPressed: () => setState(() { _access = files.myDailyWork(company); }),
          child: const Text('دریافت مجوزها ممکن نشد؛ تلاش دوباره')),
        for (final (label, icon, color, onTap) in items)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: AsoudIconBox(icon: icon, color: color, size: 38),
              title: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: onTap,
            ),
          ),
      ]),
    );
  });
}
