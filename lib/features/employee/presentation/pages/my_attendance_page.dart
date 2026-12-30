import 'dart:async';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/offline/offline_failure.dart';
import '../../../hr/data/personnel_file_repository.dart';
import 'package:flutter/material.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/identity_request_id.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../data/self_service_repository.dart';
import '../../../hr/presentation/pages/personnel_page.dart' show AttendanceWorkSummary, attendanceMinutes;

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
  const MyAttendancePage({required this.repository, this.today, this.canCheckin, super.key});
  final SelfServiceRepository repository;
  final DateTime? today;
  final bool? canCheckin;

  @override
  State<MyAttendancePage> createState() => _MyAttendancePageState();
}

class _MyAttendancePageState extends State<MyAttendancePage> {
  late Future<
          ({List<Map<String, dynamic>> days, List<Map<String, dynamic>> logs})>
      future = _load();
  bool saving = false;
  bool _canCheckin = false;
  int _loadVersion = 0, _scopeVersion = 0;
  StreamSubscription<bool>? _accessSubscription, _authSubscription;

  @override
  void initState() {
    super.initState();
    final client = widget.repository.client;
    void reset(bool _) {
      if (!mounted) return;
      setState(() {
        _scopeVersion++;
        _canCheckin = false;
        saving = false;
        _pendingLogs.clear();
        _days = []; _logs = []; _reviews = []; _errors.clear();
        widget.repository.workSummary = null;
        future = _load();
      });
    }
    if (client is FrappeClient) {
      _accessSubscription = client.accessChanges.listen(reset);
    } else {
      _authSubscription = client.authenticationChanges.listen(reset);
    }
  }

  @override
  void dispose() {
    _accessSubscription?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }

  final List<Map<String, dynamic>> _pendingLogs = [];
  final Map<String, Object> _errors = {};
  List<Map<String, dynamic>> _days = [], _logs = [], _reviews = [];

  DateTime get _today => widget.today ?? widget.repository.attendanceToday ?? DateTime.now();

  @override
  void didUpdateWidget(MyAttendancePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _pendingLogs.clear();
      _days = []; _logs = []; _reviews = []; _errors.clear();
      future = _load();
    }
  }

  Future<({List<Map<String, dynamic>> days, List<Map<String, dynamic>> logs})>
      _load([String? section]) async {
    final repository = widget.repository;
    final version = ++_loadVersion;
    final client = repository.client;
    final scope = client is FrappeClient ? client.queueContext : null;
    bool active() => mounted && repository == widget.repository && version == _loadVersion &&
        (client is! FrappeClient || client.queueContext == scope);
    _canCheckin = false;
    try {
      if (repository.isLocal) {
        _canCheckin = widget.canCheckin != false;
      } else {
        final company = (await client.getCurrentUser()).company;
        final access = await PersonnelFileRepository(client).myDailyWork(company ?? '');
        if (!active()) return (days: <Map<String, dynamic>>[], logs: <Map<String, dynamic>>[]);
        if (access.dailyLinks['attendance'] != true) {
          throw const ApiException(kind: ApiFailureKind.forbidden, message: 'مجوز مشاهده تردد در دسترس نیست.');
        }
        _canCheckin = widget.canCheckin != false && access.dailyLinks['attendance_create'] == true;
      }
      _errors.remove('مجوزها');
    } catch (error) {
      if (active()) {
        _errors['مجوزها'] = error;
        if (error is! TimeoutException && !isRetryableOfflineFailure(error)) {
          _days = []; _logs = []; _reviews = []; _pendingLogs.clear();
          repository.workSummary = null;
        }
      }
      return (days: _days, logs: [..._reviews, ..._logs]);
    }
    Future<void> read(String key, Future<void> Function() load) async {
      if (!active() || (section != null && section != 'مجوزها' && section != key)) return;
      try {
        await load();
        if (active()) _errors.remove(key);
      } catch (error) {
        if (active()) {
          _errors[key] = error;
          if (error is! TimeoutException && !isRetryableOfflineFailure(error)) {
            switch (key) {
              case 'صف ارسال': _pendingLogs.clear();
              case 'کارکرد ماهانه': _days = []; repository.workSummary = null;
              case 'سوابق تردد': _logs = [];
              case 'بررسی منابع انسانی': _reviews = [];
            }
          }
        }
      }
    }
    await read('صف ارسال', () async {
      final pending = await repository.pendingCheckins();
      if (active()) _pendingLogs..clear()..addAll(pending);
    });
    final today = _today;
    final jalali = JalaliDate.fromDateTime(today);
    final first = parseJalaliDate('${jalali.year}/${jalali.month}/1')!;
    await read('کارکرد ماهانه', () async {
      var days = await repository.attendance(_iso(first), _iso(today));
      final serverToday = repository.attendanceToday;
      if (widget.today == null && serverToday != null && _iso(serverToday) != _iso(today)) {
        final month = JalaliDate.fromDateTime(serverToday);
        final start = parseJalaliDate('${month.year}/${month.month}/1')!;
        days = await repository.attendance(_iso(start), _iso(serverToday));
      }
      if (active()) _days = days;
    });
    await read('سوابق تردد', () async {
      final logs = await repository.checkins();
      if (active()) _logs = logs;
    });
    await read('بررسی منابع انسانی', () async {
      final reviews = await repository.checkinReviews();
      if (active()) _reviews = reviews;
    });
    final receipts = _logs.map((row) => row['request_id']).whereType<String>().toSet();
    final logs = [..._reviews.where((row) => !receipts.contains(row['request_id'])), ..._logs];
    logs.sort((a, b) => '${b['time']}'.compareTo('${a['time']}'));
    return (days: _days, logs: logs);
  }

  Future<void> _checkin(String logType) async {
    if (saving || !_canCheckin) return;
    setState(() => saving = true);
    final version = _scopeVersion;
    final time = DateTime.now();
    final requestId = newIdentityRequestId();
    try {
      final result = await widget.repository.checkin(logType, occurredAt: time, requestId: requestId);
      if (!mounted || version != _scopeVersion) return;
      if (result == CheckinResult.queued) {
        setState(() {
          _pendingLogs.insert(0, {
            'log_type': logType,
            'time': time.toUtc().toIso8601String(),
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
      if (!mounted || version != _scopeVersion) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error is ApiException
              ? failureMessage(error)
              : 'ثبت انجام نشد؛ اتصال را بررسی کنید.')));
    } finally {
      if (mounted && version == _scopeVersion) setState(() => saving = false);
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
            key: ValueKey((widget.repository, _scopeVersion)),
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
                              snapshot.hasError || _errors.containsKey('سوابق تردد') ? 'دریافت آخرین تردد انجام نشد.' : last == null
                                  ? 'امروز ورودی ثبت نشده است.'
                                  : 'آخرین ثبت: ${last['log_type'] == 'OUT' ? 'خروج' : 'ورود'} · '
                                      '${formatJalaliDateTimeIso('${last['time']}')}',
                              style: const TextStyle(
                                  fontSize: 12, color: AsoudColors.muted)),
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: saving || !_canCheckin ? null : () => _checkin('IN'),
                                icon: const Icon(Icons.login_rounded),
                                label: const Text('ثبت ورود'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed:
                                    saving || !_canCheckin ? null : () => _checkin('OUT'),
                                icon: const Icon(Icons.logout_rounded),
                                label: const Text('ثبت خروج'),
                              ),
                            ),
                          ]),
                        ]),
                  ),
                ),
                const SizedBox(height: 12),
                for (final entry in _errors.entries)
                  TextButton.icon(
                    onPressed: () => setState(() { future = _load(entry.key); }),
                    icon: const Icon(Icons.refresh),
                    label: Text('${entry.key}: ${failureMessage(entry.value)}؛ اطلاعات قبلی ممکن است به‌روز نباشد؛ تلاش دوباره')),
                if (!_errors.containsKey('کارکرد ماهانه') && !snapshot.hasError && snapshot.connectionState == ConnectionState.done && widget.repository.workSummary?.isNotEmpty == true)
                  AttendanceWorkSummary(widget.repository.workSummary!),
                if (snapshot.hasError)
                  for (final log in _pendingLogs)
                    ListTile(title: Text(log['log_type'] == 'OUT' ? 'خروج' : 'ورود'),
                      subtitle: Text(formatJalaliDateTimeIso('${log['time']}')),
                      trailing: const Text('در صف دستگاه')),
                if (snapshot.hasError)
                  ErrorState(
                      failure: snapshot.error ?? 'دریافت حضور ممکن نشد.',
                      onRetry: () => setState(() {
                            future = _load();
                          }))
                else if (!snapshot.hasData)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (widget.repository.attendanceState == 'not_permitted')
                    const Text('دسترسی به اطلاعات حضور و غیاب مجاز نیست.'),
                  if (widget.repository.attendanceState == 'not_configured')
                    const Text('حضور و غیاب هنوز راه‌اندازی نشده است.'),
                  const AsoudSectionTitle(title: 'حضور این ماه'),
                  if (!_errors.containsKey('کارکرد ماهانه') && snapshot.data!.days.isEmpty &&
                      !const ['not_permitted', 'not_configured'].contains(widget.repository.attendanceState))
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
                        subtitle: Row(children: [
                          for (final entry in {'actual_minutes': 'کارکرد', 'excess_minutes': 'مازاد',
                            'approved_minutes': 'تأییدشده'}.entries)
                            Expanded(child: Text('${entry.value} · ${attendanceMinutes(day[entry.key])}',
                                textAlign: TextAlign.center, style: const TextStyle(fontSize: 10))),
                        ]),
                        trailing: Text(
                            day['status_label'] as String? ?? attendanceStatusLabels['${day['status']}'] ??
                                'پردازش‌نشده',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                  const SizedBox(height: 12),
                  const AsoudSectionTitle(title: 'ثبت‌های اخیر'),
                  if (logs.isEmpty && !_errors.containsKey('سوابق تردد') && !_errors.containsKey('بررسی منابع انسانی'))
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
                            Text(log['queue_failed'] == true ? 'ارسال ناموفق؛ در صف باقی مانده' : 'در انتظار ارسال',
                                style: const TextStyle(
                                    fontSize: 10,
                                    color: AsoudColors.warning,
                                    fontWeight: FontWeight.w700)),
                          if (log['attendance'] != null && '${log['attendance']}'.isNotEmpty)
                            const Text('پردازش‌شده', style: TextStyle(fontSize: 10)),
                          if (const ['approved', 'accepted'].contains(log['status']) && (log['attendance'] == null || '${log['attendance']}'.isEmpty))
                            const Text('تأییدشده؛ در انتظار پردازش', style: TextStyle(fontSize: 10)),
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
