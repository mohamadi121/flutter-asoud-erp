import '../../../../core/config/app_config.dart';
import 'dart:async';
import '../../domain/personnel_file.dart';
import '../../../workflows/presentation/pages/workflow_notifications_page.dart';
// ignore_for_file: curly_braces_in_flow_control_structures

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/auth/capabilities.dart';
import '../../../../core/auth/access_denied.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/theme/asoud_tile_colors.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/utils/failure_message.dart';
import '../../data/work_report_submission_repository.dart';
import '../../domain/hr_models.dart';
import 'organization_page.dart';
import 'hr_essential_operations_page.dart';
import 'hr_management_reports_page.dart';
import '../../data/hr_management_reports_repository.dart';
import '../../../calendar/calendar_repository.dart';
import '../../../calendar/working_calendar_page.dart';
import 'correspondence_page.dart';
import '../../data/correspondence_repository.dart';
import '../../domain/hr_repository.dart';
import '../cubit/hr_cubit.dart';
import 'personnel_page.dart';
import 'hiring_orders_page.dart';
import '../../../../core/network/frappe_client.dart';
import '../../data/personnel_repository.dart';
import '../../data/personnel_file_repository.dart';
import '../../../request_templates/presentation/pages/request_list_pages.dart';
import '../../data/hr_contracts_repository.dart';
import '../../data/hr_contract_template_repository.dart';
import 'contracts/hr_contracts_page.dart';
import 'employment_certificates_page.dart';
import 'personnel_introduction_letters_page.dart';
import 'salary_change_orders_page.dart';
import 'salary_structure_settings_page.dart';
import '../../../workflows/presentation/pages/cartable_page.dart';

Future<Capabilities> _hrCapabilities(BuildContext context) async {
  try {
    return await loadCapabilities(context.read<FrappeApiClient>());
  } on ProviderNotFoundException {
    return Capabilities.fromRoles(const []);
  } catch (_) {
    return Capabilities.fromRoles(const []);
  }
}

class HrHomePage extends StatelessWidget {
  const HrHomePage({required this.company, this.offlinePreview = false, super.key});
  final String company;
  final bool offlinePreview;
  @override
  Widget build(BuildContext context) {
    final signedIn = context.read<FrappeApiClient?>()?.isAuthenticated == true;
    if (!signedIn && !offlinePreview) return const AccessDeniedScaffold();
    return BlocProvider(
      key: ValueKey(company),
      create: (_) =>
          HrCubit(context.read<HrRepository>(), company)..loadDashboard(),
      child: _HrHome(company: company, offlinePreview: offlinePreview),
    );
  }
}

class _HrHome extends StatelessWidget {
  const _HrHome({required this.company, required this.offlinePreview});
  final String company;
  final bool offlinePreview;

  void _push(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AsoudHeader(title: 'منابع انسانی', subtitle: company,
      action: const AsoudIconBox(icon: Icons.people_outline_rounded, color: AsoudColors.primary)),
    body: SafeArea(child: BlocBuilder<HrCubit, HrState>(
      builder: (context, state) {
        if (state.status == HrStatus.loading && state.dashboard == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.dashboard == null) {
          return ErrorState(failure: state.message ?? 'دریافت منابع انسانی ممکن نشد.',
            onRetry: context.read<HrCubit>().loadDashboard);
        }
        final data = state.dashboard!;
        final signedIn = context.read<FrappeApiClient?>()?.isAuthenticated == true;
        final preview = offlinePreview && !signedIn;
        if (!signedIn && !preview) return const Center(child: Text('نشست کاربری معتبر نیست.'));
        final caps = preview ? Capabilities.full : Capabilities.fromRoles(
            data.officeRoles,
            permissions: data.access.entries.where((entry) => entry.value).map((entry) => entry.key));
        bool allowed(String key) => preview || data.access[key] == true;
        final people = <_Action>[
          if (allowed('personnel'))
            _Action('مدیریت پرسنل', 'ثبت، فهرست و پروندهٔ پرسنلی', Icons.people_alt_outlined,
              AsoudTileColors.base, () => _push(context, PersonnelPage(company: company))),
          if (allowed('organization'))
            _Action('ساختار سازمانی', 'واحدها، سمت‌ها و جایگاه‌ها', Icons.account_tree_outlined,
              AsoudTileColors.base, () => _push(context, OrganizationPage(company: company))),
        ];
        final attendance = <_Action>[
          if (signedIn && data.access['hr.work_calendar'] == true)
            _Action('تقویم کاری و تعطیلات', 'تقویم بومی مؤثر بر شیفت و کارکرد', Icons.calendar_today_outlined,
              AsoudTileColors.base, () => _push(context, WorkingCalendarPage(
                repository: CalendarRepository(context.read<FrappeApiClient>(), company)))),
          if (signedIn && data.access['hr.shifts'] == true)
            _Action('شیفت و برنامه کاری', 'تعریف، تخصیص و شیفت پیش‌فرض', Icons.calendar_month_outlined,
              AsoudTileColors.base, () => _push(context, HrEssentialOperationsPage(company: company,
                section: HrEssentialSection.shifts, access: data.access))),
          if (signedIn && data.access['hr.checkin_reviews'] == true)
            _Action('بازبینی مغایرت تردد', 'بررسی و تعیین تکلیف ثبت‌ها', Icons.fact_check_outlined,
              AsoudTileColors.base, () => _push(context, HrEssentialOperationsPage(company: company,
                section: HrEssentialSection.checkins, access: data.access))),
          if (allowed('attendance'))
            _Action('حضور و غیاب', 'کارکرد و تردد پرسنل', Icons.schedule_rounded,
              AsoudTileColors.base, () => _push(context, PersonnelAttendanceManagementPage(
                company: company, repository: PersonnelFileRepository(context.read<FrappeApiClient>())))),
        ];
        final followup = <_Action>[
          if (signedIn && data.access['hr.management_reports'] == true)
            _Action('گزارش‌های مدیریتی', 'آمار پرسنل و سررسید قراردادها و مدارک', Icons.analytics_outlined,
              AsoudTileColors.base, () => _push(context, HrManagementReportsPage(
                repository: HrManagementReportsRepository(context.read<FrappeApiClient>(), company)))),
          if (signedIn && data.access['hr.leave_balances'] == true)
            _Action('مانده و سوابق مرخصی', 'مانده بومی و وضعیت درخواست‌ها', Icons.beach_access_outlined,
              AsoudTileColors.base, () => _push(context, HrEssentialOperationsPage(company: company,
                section: HrEssentialSection.leave, access: data.access))),
          if (signedIn && data.access['hr.report_reviews'] == true)
            _Action('بررسی گزارش کار', 'رسیدگی به گزارش‌های مجاز', Icons.fact_check_outlined,
              AsoudTileColors.base, () => _push(context, HrEssentialOperationsPage(company: company,
                section: HrEssentialSection.reports, access: data.access))),
          if (allowed('leave_requests'))
            _Action('درخواست‌های مرخصی', 'فهرست درخواست‌ها', Icons.beach_access_outlined,
              AsoudTileColors.base, () => _push(context, LeaveRequestsListPage(company: company))),
          _Action('گزارش کار روزانه', 'ثبت و پیگیری فعالیت‌ها', Icons.fact_check_outlined,
            AsoudTileColors.base, () => _push(context, WorkReportsPage(company: company))),
        ];
        final documents = _hrDocumentActions(context, company, caps, (page) => _push(context, page));
        final salary = _hrSalaryActions(context, company, caps, (page) => _push(context, page));
        final settings = <_Action>[
          if (allowed('references'))
            _Action('مراجع پرونده', 'مقاطع، مراکز و بیمه‌گران', Icons.settings_outlined,
              AsoudTileColors.base, () => _push(context, PersonnelReferenceSettingsPage(
                company: company, client: context.read<FrappeApiClient>()))),
        ];
        final shortcuts = <_Action>[
          if (data.employee.id.isNotEmpty)
            _Action('پرونده من', 'مشاهدهٔ پرونده پرسنلی', Icons.account_circle_outlined,
              AsoudTileColors.base, () => _push(context, PersonnelDetailPage(
                id: data.employee.partyProfile.isNotEmpty ? data.employee.partyProfile : data.employee.id,
                readOnly: true, repository: PersonnelRepository(context.read<FrappeApiClient>())))),
          _Action('کارتابل', 'وظایف و درخواست‌های ارجاع‌شده', Icons.assignment_ind_outlined,
            AsoudTileColors.base, () => _push(context, CartablePage(company: company))),
          _Action('مکاتبات داخلی', 'نامه‌ها و درخواست‌ها', Icons.mark_email_unread_outlined,
            AsoudTileColors.base, () => _push(context, HrCommunicationsPage(company: company))),
          _Action('اعلان‌ها', 'رویدادها و مهلت‌ها', Icons.notifications_active_outlined,
            AsoudTileColors.base, () => _push(context, HrNotificationsPage(company: company))),
        ];
        final groups = <_HrGroup>[
          if (people.isNotEmpty) _HrGroup('پرسنل و سازمان', Icons.people_outline, people),
          if (attendance.isNotEmpty) _HrGroup('حضور و کارکرد', Icons.schedule_rounded, attendance),
          _HrGroup('مرخصی و پیگیری', Icons.fact_check_outlined, followup),
          if (documents.isNotEmpty) _HrGroup('اسناد کارگزینی', Icons.description_outlined, documents),
          if (salary.isNotEmpty) _HrGroup('حقوق و مزایا', Icons.account_balance_wallet_outlined, salary),
          if (settings.isNotEmpty) _HrGroup('تنظیمات و مراجع', Icons.settings_outlined, settings),
        ];
        return RefreshIndicator(onRefresh: context.read<HrCubit>().loadDashboard,
          child: ListView(physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16), children: [
              if (preview) const AsoudOfflinePreviewBanner(),
              if (!preview && data.employee.id.isEmpty) Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(data.employmentState == 'ambiguous'
                  ? 'چند رابطهٔ استخدامی فعال وجود دارد؛ برای خدمات شخصی پروندهٔ معتبر را مشخص کنید.'
                  : 'این حساب پروندهٔ پرسنلی فعال ندارد؛ امکانات مجاز دفتر در دسترس است.')),
              const Text('مدیریت منابع انسانی', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10,
                mainAxisExtent: 142 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.8),
                children: groups),
              const SizedBox(height: 20),
              const Text('دسترسی سریع', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: MediaQuery.sizeOf(context).width < 380 ? 2 : 4,
                mainAxisSpacing: 8, crossAxisSpacing: 8,
                mainAxisExtent: 106 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.8),
                children: shortcuts),
              const SizedBox(height: 16),
              if (!preview && data.hasStatistics) ...[
                GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2, mainAxisSpacing: 8, crossAxisSpacing: 8,
                  mainAxisExtent: 92 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.8),
                  children: [
                    if (data.employee.id.isNotEmpty)
                      _Metric('گزارش امروز', data.todayReportStatus ?? 'ثبت نشده',
                        Icons.today_outlined, AsoudColors.primary),
                    _Metric('کارتابل من', formatCount(data.pendingTasks, 'مورد'),
                      Icons.assignment_ind_outlined, AsoudColors.primary),
                    _Metric('مکاتبات جدید', formatCount(data.unreadCommunications, 'مورد'),
                      Icons.mail_outline, AsoudColors.primary),
                    _Metric('اعلان‌های من', formatCount(data.unreadNotifications, 'مورد'),
                      Icons.notifications_none, AsoudColors.primary),
                  ]),
                const SizedBox(height: 16),
              ],
            ]));
      },
    )),
  );
}

/// A category only exists when at least one of its original destinations is accessible.
class _HrGroup extends StatelessWidget {
  const _HrGroup(this.title, this.icon, this.actions);
  final String title;
  final IconData icon;
  final List<_Action> actions;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AsoudHeader(title: title, subtitle: 'عملیات منابع انسانی'),
            body: SafeArea(child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final action in actions)
                  Card(child: ListTile(
                    leading: AsoudIconBox(icon: action.icon, color: action.color),
                    title: Text(action.title),
                    subtitle: Text(action.subtitle),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: action.onTap,
                  )),
              ],
            )),
          ),
        ),
      )),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            AsoudIconBox(icon: icon, color: AsoudTileColors.base, size: 36),
            const Spacer(),
            const Icon(Icons.chevron_left, color: AsoudColors.muted, size: 18),
          ]),
          const SizedBox(height: 8),
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 3),
          Expanded(child: Text(actions.map((action) => action.title).join('، '),
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: AsoudColors.muted))),
        ]),
      ),
    ),
  );
}

class _HrOperationsGrid extends StatelessWidget {
  const _HrOperationsGrid({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => GridView.count(
    shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 3,
    mainAxisSpacing: 10, crossAxisSpacing: 10,
    mainAxisExtent: 114 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.8),
    children: children,
  );
}

class HrProfilePage extends StatelessWidget {
  const HrProfilePage({required this.employee, super.key});
  final HrEmployee employee;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const AsoudHeader(
            title: 'پروفایل من', subtitle: 'اطلاعات پرسنلی و سازمانی'),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          _ProfileCard(employee: employee),
          const SizedBox(height: 12),
          for (final row in [
            ('کد پرسنلی', employee.id),
            ('شرکت', employee.company),
            ('واحد', employee.department),
            ('سمت', employee.designation),
            ('مدیر مستقیم', employee.manager),
            ('تلفن', employee.phone),
            ('ایمیل', employee.email),
            ('وضعیت همکاری', employee.status)
          ])
            Card(
                child: ListTile(
                    title: Text(row.$1),
                    trailing: Text(row.$2.isEmpty ? 'ثبت نشده' : row.$2))),
          OutlinedButton.icon(
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('درخواست اصلاح در کارتابل ثبت خواهد شد.')),
            ),
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('درخواست اصلاح اطلاعات'),
          ),
        ]),
      );
}

class HrTeamPage extends StatelessWidget {
  const HrTeamPage({required this.company, super.key});
  final String company;
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) =>
            HrCubit(context.read<HrRepository>(), company)..loadTeam(),
        child: Scaffold(
          appBar: const AsoudHeader(
              title: 'تیم من', subtitle: 'پرسنل و ساختار سازمانی'),
          body: BlocBuilder<HrCubit, HrState>(builder: (context, state) {
            if (state.status == HrStatus.loading)
              return const Center(child: CircularProgressIndicator());
            return ListView(padding: const EdgeInsets.all(16), children: [
              const TextField(
                  decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'جست‌وجوی همکار یا واحد...')),
              const SizedBox(height: 10),
              if (state.team.isEmpty)
                const _Empty('پرسنلی برای نمایش وجود ندارد'),
              ...state.team.map((person) => Card(
                      child: ListTile(
                    leading: const AsoudIconBox(
                        icon: Icons.person_outline, color: AsoudColors.primary),
                    title: Text(person.name),
                    subtitle:
                        Text('${person.designation} • ${person.department}'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => HrProfilePage(employee: person))),
                  ))),
            ]);
          }),
        ),
      );
}

class WorkReportsPage extends StatefulWidget {
  const WorkReportsPage({required this.company, this.canCreate, this.canWrite, super.key});
  final String company;
  final bool? canCreate;
  final bool? canWrite;
  @override
  State<WorkReportsPage> createState() => _WorkReportsPageState();
}

class _WorkReportsPageState extends State<WorkReportsPage> {
  String get company => widget.company;
  bool get canWrite => widget.canWrite != false && _access?.dailyLinks['report_write'] == true;
  bool get canCreate => widget.canCreate != false && _access?.dailyLinks['report_create'] == true;
  EmployeeHome? _access;
  late final _client = context.read<FrappeApiClient>();
  late final _files = PersonnelFileRepository(_client);
  late Future<EmployeeHome> _permissions = _loadPermissions();
  StreamSubscription<bool>? _accessSubscription;
  int _generation = 0;

  Future<EmployeeHome> _loadPermissions() async {
    if (AppConfig.offlineDemoMode && !_client.isAuthenticated) {
      return EmployeeHome.fromJson({'daily_links': {'report': true, 'report_create': true, 'report_write': true}});
    }
    return _files.myDailyWork(company);
  }

  @override
  void didUpdateWidget(WorkReportsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != company) {
      _files.clearDailyWork();
      _access = null;
      _generation++;
      _permissions = _loadPermissions();
    }
  }


  @override
  void initState() {
    super.initState();
    void reset(bool _) {
      if (!mounted) return;
      _files.clearDailyWork();
      setState(() {
        _access = null;
        _generation++;
        _permissions = _loadPermissions();
      });
    }
    if (_client is FrappeClient) {
      _accessSubscription = (_client as FrappeClient).accessChanges.listen(reset);
    }
  }

  @override
  void dispose() {
    _accessSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider(
        key: ValueKey((company, _generation)),
        create: (_) =>
            HrCubit(context.read<HrRepository>(), company)..loadReports(),
        child: Builder(
            builder: (context) => FutureBuilder<EmployeeHome>(
                future: _permissions,
                builder: (context, snapshot) {
                  _access = snapshot.connectionState == ConnectionState.done ? snapshot.data : null;
                  if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                  if (snapshot.hasError) return Scaffold(appBar: const AsoudHeader(title: 'گزارش کار روزانه'),
                    body: ErrorState(failure: snapshot.error!, onRetry: () => setState(() {
                      _permissions = _loadPermissions();
                    })));
                  if (_access?.dailyLinks['report'] != true) return const AccessDeniedScaffold();
                  return Scaffold(
                      appBar: const AsoudHeader(
                          title: 'گزارش کار روزانه',
                          subtitle: 'ثبت فعالیت و بازخورد مدیر'),
                      floatingActionButton:
                          canCreate
                              ? FloatingActionButton.extended(
                                  onPressed: () => _add(context),
                                  icon: const Icon(Icons.add),
                                  label: const Text('گزارش امروز'))
                              : null,
                      body: BlocBuilder<HrCubit, HrState>(
                          builder: (context, state) => ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 90),
                                children: [
                                  if (state.reportsCached) const Text('سوابق ذخیره‌شده روی دستگاه؛ ممکن است کامل نباشد.'),
                                  if (state.status == HrStatus.loading && state.reports.isEmpty)
                                    const Center(child: CircularProgressIndicator())
                                  else if (state.status == HrStatus.failure && state.reports.isEmpty) ...[
                                    _Empty(state.message ?? 'دریافت گزارش‌های کار ممکن نشد.'),
                                    TextButton(onPressed: context.read<HrCubit>().loadReports,
                                      child: const Text('تلاش دوباره')),
                                  ] else if (state.reports.isEmpty)
                                    const _Empty('هنوز گزارش کاری ثبت نشده است'),
                                  ...state.reports.map((report) => Card(
                                            child: ListTile(
                                                leading: const AsoudIconBox(
                                                    icon: Icons
                                                        .fact_check_outlined,
                                                    color: AsoudColors.success),
                                                title: Text(formatJalaliIso(
                                                    report.date
                                                        .toIso8601String())),
                                                subtitle: Text(
                                                    '${report.totalMinutes} دقیقه • ${_hrLabel(report.status)}'),
                                                onTap: () async {
                                                  await Navigator.push<void>(context, MaterialPageRoute(builder: (_) =>
                                                    WorkReportDetailsPage(company: company, reportId: report.id, localReport: report)));
                                                  if (context.mounted) await context.read<HrCubit>().loadReports();
                                                },
                                                trailing: canWrite && report.id.isNotEmpty &&
                                                        report.activities
                                                            .isNotEmpty &&
                                                        !report.id
                                                            .startsWith('local-') &&
                                                        (report.status == 'Draft' ||
                                                            report.status ==
                                                                'Returned')
                                                    ? TextButton(
                                                        key: Key(
                                                            'send_report_${report.id}'),
                                                        onPressed: () =>
                                                            _send(context, report),
                                                        child: const Text(
                                                            'ارسال به مافوق'))
                                                    : null))),
                                  if (state.status == HrStatus.failure && state.reports.isNotEmpty) ...[
                                    Text(state.message ?? 'دریافت گزارش‌ها ممکن نشد.'),
                                    if (!state.reportsHasMore)
                                      TextButton(onPressed: context.read<HrCubit>().loadReports,
                                        child: const Text('تلاش دوباره')),
                                  ],
                                  if (state.reportsLoadingMore) const Center(child: CircularProgressIndicator()),
                                  if (state.reportsHasMore && !state.reportsLoadingMore)
                                    OutlinedButton(onPressed: context.read<HrCubit>().loadMoreReports,
                                      child: const Text('نمایش گزارش‌های بیشتر')),
                                ],
                              )),
                    );
                })),
      );
  Future<void> _send(BuildContext context, WorkReport report) async {
    if (!canWrite) return;
    final messenger = ScaffoldMessenger.of(context);
    final cubit = context.read<HrCubit>();
    try {
      final sent =
          await WorkReportSubmissionRepository(context.read<FrappeApiClient>())
              .send(report, company: company);
      messenger.showSnackBar(SnackBar(content: Text(sent.message)));
      await cubit.loadReports();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(failureDetail(e))));
    }
  }

  Future<void> _add(BuildContext context) async {
    if (!canCreate) return;
    final title = TextEditingController();
    final duration = TextEditingController();
    final result = await showModalBottomSheet<(WorkActivity, bool)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('افزودن فعالیت',
              style: TextStyle(fontWeight: FontWeight.w900)),
          TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'عنوان فعالیت *')),
          const SizedBox(height: 8),
          TextField(
              controller: duration,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'مدت به دقیقه')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: OutlinedButton(
              key: const Key('save_report_draft'),
              onPressed: () => title.text.trim().isEmpty
                  ? null
                  : Navigator.pop(context, (_activity(title, duration), false)),
              child: const Text('ذخیره پیش‌نویس'),
            )),
            const SizedBox(width: 8),
            Expanded(
                child: FilledButton(
              key: const Key('send_report_now'),
              onPressed: !canWrite ? null : () => title.text.trim().isEmpty
                  ? null
                  : Navigator.pop(context, (_activity(title, duration), true)),
              child: const Text('ارسال به مافوق'),
            )),
          ]),
        ]),
      ),
    );
    if (result != null && context.mounted && canCreate && (!result.$2 || canWrite)) {
      final messenger = ScaffoldMessenger.of(context);
      final report = WorkReport(date: DateTime.now(), activities: [result.$1]);
      try {
        if (result.$2) {
          // Same server method as a draft (`hr.save_report`), status Submitted.
          final sent = await WorkReportSubmissionRepository(
                  context.read<FrappeApiClient>())
              .send(report, company: company);
          messenger.showSnackBar(SnackBar(content: Text(sent.message)));
          if (context.mounted) await context.read<HrCubit>().loadReports();
        } else {
          await context.read<HrCubit>().saveReport(report);
        }
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(failureDetail(e))));
      }
    }
  }

  WorkActivity _activity(
          TextEditingController title, TextEditingController duration) =>
      WorkActivity(
          title: title.text.trim(),
          durationMinutes: int.tryParse(duration.text) ?? 0);
}

class HrCommunicationsPage extends StatelessWidget {
  const HrCommunicationsPage({required this.company, super.key});
  final String company;
  @override
  Widget build(BuildContext context) {
    final client = context.read<FrappeApiClient>();
    if (client.isAuthenticated) {
      return CorrespondencePage(repository: CorrespondenceRepository(client, company));
    }
    return BlocProvider(
        create: (_) => HrCubit(context.read<HrRepository>(), company)
          ..loadCommunications(),
        child: Builder(
            builder: (context) => FutureBuilder<Capabilities>(
                future: _hrCapabilities(context),
                builder: (context, snapshot) => Scaffold(
                      appBar: const AsoudHeader(
                          title: 'مکاتبات داخلی',
                          subtitle: 'دریافتی، ارسالی و اقدام‌ها'),
                      floatingActionButton:
                          snapshot.data?.canWriteOwnHrRecords == true
                              ? FloatingActionButton.extended(
                                  onPressed: () => _compose(context),
                                  icon: const Icon(Icons.edit),
                                  label: const Text('مکاتبه جدید'))
                              : null,
                      body: BlocBuilder<HrCubit, HrState>(
                          builder: (context, state) => ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 90),
                                children: state.communications.isEmpty
                                    ? const [
                                        _Empty(
                                            'مکاتبه‌ای برای نمایش وجود ندارد')
                                      ]
                                    : state.communications
                                        .map((item) => Card(
                                            child: ListTile(
                                                leading: AsoudIconBox(
                                                    icon: item.confidential
                                                        ? Icons.lock_outline
                                                        : Icons.mail_outline,
                                                    color: AsoudColors.purple),
                                                title: Text(item.subject),
                                                subtitle: Text(
                                                    '${item.sender} • ${_hrLabel(item.priority)}'))))
                                        .toList(),
                              )),
                    ))),
      );
  }
  Future<void> _compose(BuildContext context) async {
    final recipient = TextEditingController(),
        subject = TextEditingController(),
        body = TextEditingController();
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => Padding(
            padding: EdgeInsets.fromLTRB(
                16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('ایجاد مکاتبه',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              TextField(
                  controller: recipient,
                  decoration: const InputDecoration(labelText: 'گیرنده *')),
              TextField(
                  controller: subject,
                  decoration: const InputDecoration(labelText: 'موضوع *')),
              TextField(
                  controller: body,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'متن *')),
              const SizedBox(height: 12),
              SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: () async {
                        if (recipient.text.trim().isEmpty ||
                            subject.text.trim().isEmpty ||
                            body.text.trim().isEmpty) return;
                        try {
                          await context.read<HrCubit>().sendCommunication(
                              HrCommunication(
                                  subject: subject.text.trim(),
                                  content: body.text.trim(),
                                  recipients: [recipient.text.trim()]));
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'مکاتبه ارسال نشد. اتصال و دفتر جاری را بررسی کنید.'),
                              ),
                            );
                          }
                          return;
                        }
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('ارسال مکاتبه'))),
            ])));
  }
}

class HrNotificationsPage extends StatelessWidget {
  const HrNotificationsPage({required this.company, super.key});
  final String company;
  @override
  Widget build(BuildContext context) => WorkflowNotificationsPage(company: company);
}

String _hrLabel(String value) => switch (value) {
      'Draft' => 'پیش‌نویس',
      'Submitted' => 'ارسال‌شده',
      'Active' => 'فعال',
      'Inactive' => 'غیرفعال',
      'High' => 'زیاد',
      'Medium' => 'متوسط',
      'Low' => 'کم',
      _ => value,
    };

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.employee});
  final HrEmployee employee;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: const Color(0xFFF3F7FF),
          border: Border.all(color: AsoudColors.border),
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        const CircleAvatar(radius: 27, child: Icon(Icons.person)),
        const SizedBox(width: 11),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(employee.name,
              style: const TextStyle(fontWeight: FontWeight.w900)),
          Text('${employee.designation} • ${employee.department}',
              style: const TextStyle(fontSize: 9, color: AsoudColors.muted)),
          Text(employee.company,
              style: const TextStyle(fontSize: 9, color: AsoudColors.primary))
        ]))
      ]));
}

class _Metric extends StatelessWidget {
  const _Metric(this.title, this.value, this.icon, this.color);
  final String title, value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AsoudColors.border),
          borderRadius: BorderRadius.circular(13)),
      child: Row(children: [
        AsoudIconBox(icon: icon, color: color, size: 34),
        const SizedBox(width: 7),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
              Text(title,
                  style:
                      const TextStyle(fontSize: 8, color: AsoudColors.muted)),
              Text(value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w800))
            ]))
      ]));
}

class _Action extends StatelessWidget {
  const _Action(this.title, this.subtitle, this.icon, this.color, this.onTap);
  final String title, subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(message: subtitle,
    child: Material(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias, child: InkWell(onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(10), child: Column(
          mainAxisAlignment: MainAxisAlignment.center, children: [
            AsoudIconBox(icon: icon, color: color, size: 36), const SizedBox(height: 8),
            Flexible(child: Text(title, textAlign: TextAlign.center, maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
          ])))));
}

class _Empty extends StatelessWidget {
  const _Empty(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(children: [
        const AsoudIconBox(
            icon: Icons.inbox_outlined, color: AsoudColors.muted, size: 50),
        const SizedBox(height: 9),
        Text(title, style: const TextStyle(color: AsoudColors.muted))
      ]));
}


class HrDocumentActions extends StatefulWidget {
  const HrDocumentActions({required this.company, this.capabilities, super.key});
  final String company;
  final Capabilities? capabilities;

  @override
  State<HrDocumentActions> createState() => _HrDocumentActionsState();
}

class _HrDocumentActionsState extends State<HrDocumentActions> {
  late final Future<Capabilities> _capabilities = widget.capabilities != null
      ? Future.value(widget.capabilities!) : _hrCapabilities(context);

  void _open(Widget page) {
    Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Capabilities>(
    future: _capabilities,
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const SizedBox.shrink();
      final caps = snapshot.data!;
      final company = widget.company;
      return _HrOperationsGrid(children: [
        ..._hrDocumentActions(context, company, caps, _open),
        ..._hrSalaryActions(context, company, caps, _open),
      ]);
    },
  );
}

List<_Action> _hrDocumentActions(BuildContext context, String company, Capabilities caps,
    void Function(Widget) open) => [
    if (caps.canIssueHrDocuments) ...[
      _Action('قراردادهای پرسنلی', 'صدور، پیگیری و چاپ قراردادهای کار',
        Icons.badge_outlined, AsoudTileColors.base,
        () => open(HrContractsPage(company: company,
          canManageTemplate: caps.canManageContractTemplates,
          repository: ServerHrContractsRepository(context.read<FrappeApiClient>()),
          templateRepository: ServerHrContractTemplateRepository(context.read<FrappeApiClient>())))),
      _Action('گواهی‌های اشتغال به کار', 'صدور، مشاهده و چاپ اسناد پرسنلی',
        Icons.description_outlined, AsoudColors.cyan,
        () => open(EmploymentCertificatesPage(company: company,
          canManageTemplate: caps.canManageCertificateTemplates))),
      _Action('احکام استخدام', 'صدور، پیگیری و چاپ احکام کارگزینی',
        Icons.assignment_outlined, AsoudColors.purple,
        () => open(HiringOrdersPage(company: company, capabilities: caps))),
      _Action('معرفی‌نامه‌های پرسنلی', 'صدور، مشاهده و چاپ معرفی‌نامه‌ها',
        Icons.assignment_ind_outlined, AsoudColors.warning,
        () => open(PersonnelIntroductionLettersPage(company: company,
          canManageTemplate: caps.canManageIntroductionTemplates))),
    ],
];

List<_Action> _hrSalaryActions(BuildContext context, String company, Capabilities caps,
    void Function(Widget) open) => [
    if (caps.canReadSalaryOrders)
      _Action('احکام تغییر حقوق و مزایا', 'صدور، مقایسه، گردش‌کار و اعمال احکام حقوقی',
        Icons.request_quote_outlined, AsoudColors.success,
        () => open(SalaryChangeOrdersPage(company: company,
          canIssue: caps.canIssueSalaryOrders,
          canExecutePayroll: caps.canApplySalaryOrders))),
    if (caps.canReadSalarySettings)
      _Action('تنظیمات حقوق و مزایا', 'ساختارهای تأییدشده و اقلام حقوق',
        Icons.settings_outlined, AsoudColors.success,
        () => open(SalaryStructureSettingsPage(company: company,
          client: context.read<FrappeApiClient>()))),
];
