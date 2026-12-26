import 'package:flutter/material.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/identity_request_id.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../data/self_service_repository.dart';
import '../../../hr/presentation/pages/personnel_page.dart' show AttendanceWorkSummary;

const attendanceStatusLabels = {
  'Present': 'حاضر',
  'Absent': 'غایب',
  'On Leave': 'مرخصی',
  'Half Day': 'نیم‌روز',
  'Work From Home': 'دورکاری',
};

String _iso(DateTime value) => value.toIso8601String().substring(0, 10);

/// «حضور و غیاب»: check in/out now, this month's attendance and recent logs.
class MyAttendancePage extends StatefulWidget {
  const MyAttendancePage({required this.repository, this.today, super.key});
  final SelfServiceRepository repository;
  final DateTime? today;

  @override
  State<MyAttendancePage> createState() => _MyAttendancePageState();
}

class _MyAttendancePageState extends State<MyAttendancePage> {
  late Future<
          ({List<Map<String, dynamic>> days, List<Map<String, dynamic>> logs})>
      future = _load();
  bool saving = false;
  final List<Map<String, dynamic>> _pendingLogs = [];

  DateTime get _today => widget.today ?? widget.repository.attendanceToday ?? DateTime.now();

  @override
  void didUpdateWidget(MyAttendancePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _pendingLogs.clear();
      future = _load();
    }
  }

  Future<({List<Map<String, dynamic>> days, List<Map<String, dynamic>> logs})>
      _load() async {
    final repository = widget.repository;
    final today = _today;
    final jalali = JalaliDate.fromDateTime(today);
    final first = parseJalaliDate('${jalali.year}/${jalali.month}/1')!;
    var days = const <Map<String, dynamic>>[];
    var logs = const <Map<String, dynamic>>[];
    days = await repository.attendance(_iso(first), _iso(today));
    final serverToday = repository.attendanceToday;
    if (widget.today == null && serverToday != null && _iso(serverToday) != _iso(today)) {
      final month = JalaliDate.fromDateTime(serverToday);
      final start = parseJalaliDate('${month.year}/${month.month}/1')!;
      days = await repository.attendance(_iso(start), _iso(serverToday));
    }
    logs = await repository.checkins();
    logs = [...await repository.checkinReviews(), ...logs];
    return (days: days, logs: logs);
  }

  Future<void> _checkin(String logType) async {
    if (saving) return;
    setState(() => saving = true);
    final time = DateTime.now();
    final requestId = newIdentityRequestId();
    try {
      final result = await widget.repository.checkin(logType, occurredAt: time, requestId: requestId);
      if (!mounted) return;
      if (result == CheckinResult.queued) {
        setState(() {
          _pendingLogs.insert(0, {
            'log_type': logType,
            'time': time.toIso8601String(),
            'request_id': requestId,
            'pending': true,
          });
          future = _load();
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('ذخیره شد؛ پس از اتصال ارسال می‌شود')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(result == CheckinResult.pendingReview
                ? 'ثبت برای بررسی منابع انسانی ارسال شد.'
                : logType == 'IN' ? 'ورود ثبت شد.' : 'خروج ثبت شد.')));
        setState(() {
          future = _load();
        });
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error is ApiException
              ? failureMessage(error)
              : 'ثبت انجام نشد؛ اتصال را بررسی کنید.')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  /// Only the receipt for the same request replaces its local pending row.
  bool _confirmedByServer(
      Map<String, dynamic> pending, List<Map<String, dynamic>> server) {
    final id = pending['request_id'];
    return id != null && server.any((row) => row['request_id'] == id);
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: const AsoudHeader(title: 'حضور و غیاب'),
          body: FutureBuilder(
            key: ObjectKey(widget.repository),
            future: future,
            builder: (context, snapshot) {
              final serverLogs = snapshot.data?.logs ?? const [];
              final logs = [
                for (final pending in _pendingLogs)
                  if (!_confirmedByServer(pending, serverLogs)) pending,
                ...serverLogs,
              ];
              final last = logs.where((log) => log['pending'] != true &&
                  log['status'] != 'pending_review' && log['status'] != 'rejected').firstOrNull;
              return ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(formatJalaliLong(_today),
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 4),
                          Text(
                              snapshot.hasError ? 'دریافت آخرین تردد انجام نشد.' : last == null
                                  ? 'امروز ورودی ثبت نشده است.'
                                  : 'آخرین ثبت: ${last['log_type'] == 'OUT' ? 'خروج' : 'ورود'} · '
                                      '${formatJalaliDateTimeIso('${last['time']}')}',
                              style: const TextStyle(
                                  fontSize: 12, color: AsoudColors.muted)),
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: saving ? null : () => _checkin('IN'),
                                icon: const Icon(Icons.login_rounded),
                                label: const Text('ثبت ورود'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed:
                                    saving ? null : () => _checkin('OUT'),
                                icon: const Icon(Icons.logout_rounded),
                                label: const Text('ثبت خروج'),
                              ),
                            ),
                          ]),
                        ]),
                  ),
                ),
                const SizedBox(height: 12),
                if (!snapshot.hasError && snapshot.connectionState == ConnectionState.done && widget.repository.workSummary?.isNotEmpty == true)
                  AttendanceWorkSummary(widget.repository.workSummary!),
                if (snapshot.hasError)
                  ErrorState(
                      failure: snapshot.error ?? 'دریافت حضور ممکن نشد.',
                      onRetry: () => setState(() {
                            future = _load();
                          }))
                else if (!snapshot.hasData)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  const AsoudSectionTitle(title: 'حضور این ماه'),
                  if (snapshot.data!.days.isEmpty)
                    const EmptyState(
                        icon: Icons.event_busy_outlined,
                        title: 'حضوری ثبت نشده',
                        description:
                            'هنوز حضوری برای این ماه ثبت نشده است.')
                  else
                    for (final day in snapshot.data!.days)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title:
                            Text(formatJalaliIso('${day['attendance_date']}')),
                        trailing: Text(
                            day['status_label'] as String? ?? attendanceStatusLabels['${day['status']}'] ??
                                'پردازش‌نشده',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                  const SizedBox(height: 12),
                  const AsoudSectionTitle(title: 'ثبت‌های اخیر'),
                  if (logs.isEmpty)
                    const Text('ثبتی برای نمایش وجود ندارد.',
                        style: TextStyle(color: AsoudColors.muted)),
                  for (final log in logs.take(20))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                          log['log_type'] == 'OUT'
                              ? Icons.logout_rounded
                              : Icons.login_rounded,
                          color: AsoudColors.primary),
                      title: Text(log['log_type'] == 'OUT' ? 'خروج' : 'ورود'),
                      trailing: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(formatJalaliDateTimeIso('${log['time']}')),
                          if (log['pending'] == true)
                            const Text('در انتظار ارسال',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: AsoudColors.warning,
                                    fontWeight: FontWeight.w700)),
                          if (log['status'] == 'pending_review' || log['status'] == 'rejected')
                            Text(log['status'] == 'pending_review'
                                ? 'در انتظار بررسی منابع انسانی' : 'رد شده',
                                style: const TextStyle(fontSize: 10, color: AsoudColors.warning)),
                        ],
                      ),
                    ),
                ],
              ]);
            },
          ),
        ),
      );
}
