part of 'employee_home_page.dart';

class _DailyWorkView extends StatelessWidget {
  const _DailyWorkView(
      {required this.company,
      required this.data,
      required this.pendingCheckins,
      required this.refresh,
      required this.files,
      required this.attendance,
      required this.open,
      required this.preview,
      this.now, super.key});

  final String company;
  final Future<EmployeeHome> data;
  final Future<List<Map<String, dynamic>>> pendingCheckins;
  final Future<void> Function() refresh;
  final PersonnelFileRepository files;
  final Widget Function(bool) attendance;
  final Future<void> Function(Widget) open;
  final bool preview;
  final DateTime? now;

  Widget _queueStatus([EmployeeHome? home]) => FutureBuilder<List<Map<String, dynamic>>>(
      key: ValueKey(company),
      future: pendingCheckins,
      builder: (context, snapshot) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (snapshot.hasError)
            TextButton(onPressed: refresh,
              child: const Text('دریافت صف تردد ممکن نشد؛ تلاش دوباره')),
          for (final row in snapshot.connectionState == ConnectionState.done
              ? snapshot.data ?? const <Map<String, dynamic>>[] : const <Map<String, dynamic>>[])
            if (home == null || !home.attendanceReviews.any((server) => row['request_id'] != null &&
                row['request_id'] == server['request_id']))
              Text('${_queueDay(row, home)} · ${switch (row['status']) {
                'approved' || 'accepted' => 'تأییدشده', 'rejected' => 'رد شده', 'pending_review' => 'در انتظار بررسی منابع انسانی',
                _ => row['queue_failed'] == true ? 'ارسال ناموفق؛ در صف دستگاه باقی مانده' : 'در انتظار ارسال',
              }}', style: _dailyMuted),
        ],
      ));

  String _queueDay(Map<String, dynamic> row, EmployeeHome? home) {
    final time = DateTime.tryParse('${row['time'] ?? ''}');
    if (time == null || home?.dayStart == null || home?.dayEnd == null) return 'تردد صف دستگاه';
    return !time.isBefore(home!.dayStart!) && time.isBefore(home.dayEnd!)
        ? 'تردد امروز' : 'تردد روزهای دیگر · ${formatJalaliIso('${row['time']}')}';
  }

  String _clock(dynamic value) {
    final match = RegExp(r'[T ](\d{2}:\d{2})').firstMatch('$value');
    return match == null ? '' : toPersianDigits(match[1]!);
  }

  String _attendanceText(EmployeeHome home) {
    final row = home.attendanceToday;
    final checkin = _clock(row['in']);
    final checkout = _clock(row['out']);
    return switch (row['status']) {
      'checked_in' => 'ورود ثبت شده ${checkin.isEmpty ? '' : '· $checkin'}',
      'checked_out' => 'خروج ثبت شده ${checkout.isEmpty ? '' : '· $checkout'}',
      'no_checkin' => 'ثبت ورود نشده',
      'leave' => 'مرخصی تأییدشده',
      'mission' => 'مأموریت تأییدشده',
      'holiday' => 'روز غیرکاری',
      'absent' => 'غیبت ثبت‌شده',
      'unavailable' => 'پروندهٔ استخدامی معتبر یافت نشد',
      _ => home.sectionErrors.contains('attendance')
          ? 'دریافت وضعیت ممکن نشد'
          : 'وضعیت نامشخص',
    };
  }

  String _reportText(EmployeeHome home) => switch (home.workReportToday) {
        'none' => 'ثبت نشده',
        'Draft' => 'پیش‌نویس',
        'Submitted' => 'ثبت شده',
        'Under Review' => 'در انتظار بررسی',
        'Approved' => 'تأیید شده',
        'Returned' => 'برگشت داده شده',
        'Archived' => 'بایگانی شده',
        'unavailable' => 'در دسترس نیست',
        _ => home.sectionErrors.contains('report')
            ? 'دریافت وضعیت ممکن نشد'
            : 'وضعیت نامشخص',
      };

  @override
  Widget build(BuildContext context) {
    final notificationRepo = FrappeWorkflowNotificationRepository(
        context.read<FrappeApiClient>(),
        company: company);
    void alerts() =>
        open(WorkflowNotificationsPage(repository: notificationRepo));
    void requests([String status = 'processing']) =>
        open(GenericRequestsPage(company: company, initialStatusGroup: status, personalWorkspace: true));
    void profile() => open(MyInfoPage(repository: files));
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: const Color(0xFFF6F8FC),
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: refresh,
            child: FutureBuilder<EmployeeHome>(
              future: data,
              builder: (context, snapshot) {
                final home = snapshot.connectionState == ConnectionState.done
                    ? snapshot.data
                    : null;
                final items =
                    (home?.notificationSummary['items'] as List? ?? const [])
                        .whereType<Map>()
                        .take(3);
                final unread =
                    (home?.notificationSummary['unread'] as num?)?.toInt();
                void report() => open(WorkReportsPage(company: company,
                    canCreate: home != null && _can(home, 'report_create'),
                    canWrite: home != null && _can(home, 'report_write')));
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
                  children: [
                    Row(children: [
                      const Expanded(
                          child: Text('کارهای من', style: _dailyHeading)),
                      IconButton(
                        tooltip: 'اعلان‌های من',
                        onPressed: home != null && !preview ? alerts : null,
                        icon: Badge(
                          isLabelVisible: (unread ?? 0) > 0,
                          label: Text(toPersianDigits(unread ?? 0)),
                          child: const Icon(Icons.notifications_none_rounded,
                              color: AsoudColors.primary),
                        ),
                      ),
                    ]),
                    if (home == null && (!snapshot.hasError || isRetryableOfflineFailure(snapshot.error!))) _queueStatus(),
                    if (home == null)
                      if (snapshot.hasError)
                        TextButton.icon(
                            onPressed: refresh,
                            icon: const Icon(Icons.refresh),
                            label: Text(_errorText(snapshot.error!)))
                      else
                        const LinearProgressIndicator(),
                    if (home != null) ...[
                      _identity(home),
                      if (home.staleSections.isNotEmpty)
                        Text('اطلاعات قبلی؛ به‌روز نشده: ${home.staleSections.map((section) => switch (section) {
                          'attendance' => 'حضور امروز', 'attendance_reviews' => 'بررسی تردد',
                          'report' => 'گزارش کار', 'requests' => 'درخواست‌ها',
                          'notifications' => 'اعلان‌ها', 'photo' => 'تصویر', _ => 'همه بخش‌ها',
                        }).join('، ')}', style: _dailyMuted),
                      if (preview)
                        const Text('پیش‌نمایش آفلاین · اطلاعات شخصی نمونه است',
                            style: _dailyMuted)
                      else if (home.employmentLink == 'ambiguous')
                        const Text(
                            'بیش از یک پروندهٔ استخدامی در این دفتر پیدا شد؛ اتصال باید بررسی شود.',
                            style: _dailyMuted)
                      else if (home.employmentLink == 'unlinked' &&
                          !home.adminIdentity)
                        const Text(
                            'پروندهٔ استخدامی فعال در این دفتر متصل نیست.',
                            style: _dailyMuted),
                      const SizedBox(height: 12),
                      const Text('دسترسی سریع', style: _dailyHeading),
                      const SizedBox(height: 7),
                      _QuickActions(compact: true, actions: [
                        _Action('درخواست‌ها', Icons.calendar_month_outlined,
                            AsoudColors.purple,
                            badge: home.pendingRequests,
                            onTap: _can(home, 'requests') ? requests : null),
                        _Action('حضور و غیاب', Icons.schedule_rounded,
                            AsoudColors.primary,
                            onTap: _can(home, 'attendance')
                                ? () => open(attendance(_can(home, 'attendance_create')))
                                : null),
                        _Action('گزارش کار', Icons.description_outlined,
                            AsoudColors.success,
                            onTap: _can(home, 'report') ? report : null),
                        _Action('مکاتبات', Icons.mail_outline_rounded,
                            AsoudColors.cyan,
                            onTap: _can(home, 'communications') ? () =>
                                open(HrCommunicationsPage(company: company)) : null),
                        _Action('پرونده من', Icons.person_outline,
                            AsoudColors.danger,
                            onTap: _can(home, 'profile') ? profile : null),
                        _Action(
                            'مدارک', Icons.folder_outlined, AsoudColors.warning,
                            onTap: _can(home, 'profile')
                                ? () => open(MyInfoPage(
                                    repository: files, showDocuments: true))
                                : null),
                      ]),
                      const SizedBox(height: 12),
                      Card(
                          color: Colors.white,
                          elevation: 0,
                          child: Column(children: [
                            const Padding(
                                padding: EdgeInsets.fromLTRB(12, 10, 12, 2),
                                child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text('وضعیت کاری امروز',
                                        style: _dailyHeading))),
                            _summaryRow(
                                Icons.schedule,
                                AsoudColors.primary,
                                'وضعیت حضور امروز',
                                _attendanceText(home),
                                _can(home, 'attendance')
                                    ? () => open(attendance(_can(home, 'attendance_create')))
                                    : null),
                            const Divider(height: 1, indent: 12, endIndent: 12),
                            _summaryRow(
                                Icons.pending_actions_outlined,
                                AsoudColors.purple,
                                'درخواست‌های در جریان',
                                home.pendingRequests == null
                                    ? 'تعداد در دسترس نیست'
                                    : toPersianDigits(home.pendingRequests!),
                                _can(home, 'requests') ? () => requests('processing') : null),
                            const Divider(height: 1, indent: 12, endIndent: 12),
                            _summaryRow(
                                Icons.description_outlined,
                                AsoudColors.success,
                                'گزارش کار امروز',
                                _reportText(home),
                                _can(home, 'report') ? report : null),
                          ])),
                      _queueStatus(home),
                      for (final row in home.attendanceReviews)
                        Text('${row['log_type'] == 'OUT' ? 'خروج' : 'ورود'} · ${switch (row['status']) {
                          'approved' => 'تأییدشده',
                          'rejected' => 'رد شده',
                          _ => 'در انتظار بررسی منابع انسانی',
                        }}', style: _dailyMuted),
                      if (home.sectionErrors.isNotEmpty)
                        TextButton.icon(onPressed: refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('دریافت برخی اطلاعات ممکن نشد؛ تلاش دوباره')),
                      Row(children: [
                        const Expanded(
                            child: Text('اعلان‌ها', style: _dailyHeading)),
                        TextButton(
                            onPressed: preview ? null : alerts,
                            child: const Text('مشاهدهٔ همه')),
                      ]),
                      if (items.isEmpty)
                        Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(
                                home.sectionErrors.contains('notifications')
                                    ? 'دریافت اعلان‌ها ممکن نشد.'
                                    : 'اعلانی برای نمایش نیست.',
                                style: _dailyMuted)),
                      for (final item in items)
                        Card(
                            color: Colors.white,
                            elevation: 0,
                            child: ListTile(
                              dense: true,
                              leading: AsoudIconBox(
                                  icon: Icons.notifications_none,
                                  color: AsoudColors.primary,
                                  size: 32),
                              trailing: Icon(Icons.circle,
                                  size: 7,
                                  color: item['read'] == true
                                      ? AsoudColors.muted
                                      : AsoudColors.primary),
                              title: Text('${item['title'] ?? ''}',
                                  maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle:
                                  item['message']?.toString().isNotEmpty == true
                                      ? Text('${item['message']}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis)
                                      : null,
                              onTap: () async {
                                try {
                                  await notificationRepo.markRead('${item['id']}');
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('ثبت خوانده‌شدن اعلان ممکن نشد.')));
                                  }
                                  return;
                                }
                                final target = '${item['instance'] ?? ''}';
                                if (context.mounted && target.isNotEmpty) {
                                  await openNotificationTarget(context, WorkflowNotification(
                                    id: '${item['id']}', title: '${item['title'] ?? ''}', instance: target,
                                    documentType: '${item['document_type'] ?? 'ASOUD Workflow Instance'}',
                                    company: company,
                                    target: item['target'] is Map ? Map<String, dynamic>.from(item['target'] as Map) : const {}));
                                  await refresh();
                                }
                              },
                            )),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  bool _can(EmployeeHome home, String link) =>
      preview || home.dailyLinks[link] == true;

  Widget _identity(EmployeeHome home) {
    final date = DateTime.tryParse(home.date) ?? (preview ? now : null);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AsoudColors.primary.withValues(alpha: .085),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (home.photoRecord?.isNotEmpty == true)
            EmployeePhoto(name: home.name, recordId: home.photoRecord)
          else
            const CircleAvatar(radius: 26, child: Icon(Icons.person_outline)),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text('خوش آمدید', style: _dailyMuted),
                Text(home.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _dailyHeading),
                if (home.designation.isNotEmpty)
                  Text(organizationLabel(home.designation),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _dailyMuted),
              ])),
        ]),
        if (date != null) ...[
          const SizedBox(height: 8),
          Text(formatJalaliLong(date), style: _dailyMuted),
        ],
      ]),
    );
  }

  Widget _summaryRow(IconData icon, Color color, String title, String value,
          VoidCallback? tap) =>
      ListTile(
        dense: true,
        onTap: tap,
        leading: AsoudIconBox(icon: icon, color: color, size: 29),
        title: Text(title),
        subtitle: Text(value, style: _dailyMuted),
        trailing: tap == null ? null : const Icon(Icons.chevron_left, size: 16),
      );
}

const _dailyHeading = TextStyle(
    fontWeight: FontWeight.w900, color: Color(0xFF173451), fontSize: 15);
const _dailyMuted = TextStyle(color: AsoudColors.muted, fontSize: 11);
