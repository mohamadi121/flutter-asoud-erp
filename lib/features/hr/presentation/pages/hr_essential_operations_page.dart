import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/asoud_jalali_picker.dart';
import '../../../../core/widgets/states.dart';
import '../../data/work_report_submission_repository.dart';
import '../../domain/hr_models.dart';

typedef _Row = Map<String, dynamic>;
const _limit = 20;
const _prefix = 'asoud_erp.api.v1.';

_Row _object(Object? value) {
  if (value is! Map) throw const ApiException.protocol();
  return Map<String, dynamic>.from(value);
}

List<_Row> _rows(Object? value) {
  if (value is! List) throw const ApiException.protocol();
  return value.map(_object).toList();
}

String _value(_Row row, String key) => row[key]?.toString() ?? '';
String _date(Object? date) => date == null || date.toString().isEmpty
    ? '—' : formatDateJalali(date);
String _iso(DateTime date) => date.toIso8601String().split('T').first;
String _status(Object? value) => switch (value) {
  'Active' => 'فعال',
  'Left' => 'پایان همکاری',
  'Open' => 'باز',
  'Pending' => 'در انتظار',
  'Draft' => 'پیش‌نویس',
  'Submitted' => 'ارسال شده',
  'Under Review' => 'در حال بررسی',
  'Returned' => 'برگشت داده شده',
  'Approved' => 'تأیید شده',
  'Rejected' => 'رد شده',
  'Cancelled' => 'لغو شده',
  'Completed' => 'تکمیل شده',
  'Archived' => 'بایگانی شده',
  _ => 'ثبت نشده',
};

Future<dynamic> _call(FrappeApiClient client, String method, String company,
    [_Row data = const {}]) {
  if (!client.isAuthenticated) {
    throw const ApiException(kind: ApiFailureKind.forbidden,
        message: 'برای عملیات مدیریتی وارد حساب خود شوید.');
  }
  return client.callAsoudMethod('$_prefix$method', data: {'company': company, ...data});
}

enum HrEssentialSection { shifts, leave, checkins, reports, exit }

class HrEssentialOperationsPage extends StatefulWidget {
  const HrEssentialOperationsPage({required this.company, required this.section,
    this.access = const {}, this.employee, super.key});
  final String company;
  final HrEssentialSection section;
  final Map<String, bool> access;
  final String? employee;

  @override
  State<HrEssentialOperationsPage> createState() => _HrEssentialOperationsPageState();
}

class _HrEssentialOperationsPageState extends State<HrEssentialOperationsPage> {
  late final FrappeApiClient _client = context.read<FrappeApiClient>();
  _Row? _employee;
  String? _filter;
  String _leaveHistoryKind = 'daily';
  DateTime _asOf = DateTime.now();
  int _start = 0;
  bool _busy = false;
  late Future<_Row> _future = _load();

  String get _title => switch (widget.section) {
    HrEssentialSection.shifts => 'شیفت و برنامه کاری',
    HrEssentialSection.leave => 'مانده و سوابق مرخصی',
    HrEssentialSection.checkins => 'بازبینی مغایرت تردد',
    HrEssentialSection.reports => 'بررسی گزارش کار',
    HrEssentialSection.exit => 'خاتمه همکاری',
  };

  Future<dynamic> _request(String method, [_Row data = const {}]) =>
      _call(_client, 'hr_operations.$method', widget.company, data);

  Future<_Row> _load() async {
    final page = {'start': _start, 'length': _limit};
    final employee = _employee?['name'];
    switch (widget.section) {
      case HrEssentialSection.shifts:
        final method = employee == null ? 'list_shift_types' : 'list_shift_assignments';
        return {'rows': _rows(await _request(method, {...page,
          if (employee != null) 'employee': employee}))};
      case HrEssentialSection.leave:
        if (employee == null) return {'rows': <_Row>[]};
        final kind = _leaveHistoryKind;
        final data = _object(await _request('get_leave_details', {...page,
          'employee': employee, 'as_of': _iso(_asOf), 'history_kind': kind,
          if (_filter != null) 'status': _filter}));
        return {'rows': _rows(data[kind == 'hourly' ? 'hourly_requests' : 'applications']),
          'balances': _rows(data['balances'])};
      case HrEssentialSection.checkins:
        return {'rows': _rows(await _call(_client, 'hr_self_service.list_checkin_reviews',
          widget.company, {'limit_start': _start, 'limit_page_length': _limit}))};
      case HrEssentialSection.reports:
        return {'rows': _rows(await _request('list_report_reviews', {...page,
          if (_filter != null) 'status': _filter}))};
      case HrEssentialSection.exit:
        if (widget.employee == null) throw const ApiException.protocol();
        return _object(await _request('get_exit_state', {'employee': widget.employee}));
    }
  }

  void _reload({bool reset = false}) {
    if (!mounted) return;
    setState(() {
      if (reset) _start = 0;
      _future = _load();
    });
  }

  Future<void> _mutate(Future<dynamic> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
      _reload(reset: true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failureDetail(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<_Row?> _pick(String title, String method, String label, [_Row extra = const {}]) =>
      showDialog<_Row>(context: context, builder: (_) => _PickerDialog(
        title: title, label: label,
        load: (query, start) async => _rows(await _request(method, {
          ...extra, 'query': query, 'start': start, 'length': _limit,
        }))));

  Future<void> _pickEmployee() async {
    final chosen = await _pick('انتخاب پرسنل', 'list_people', 'employee_name',
      {'section': widget.section == HrEssentialSection.shifts ? 'shift' : 'leave'});
    if (chosen == null || !mounted) return;
    _employee = chosen;
    _reload(reset: true);
  }

  Future<void> _shiftType([_Row? row]) async {
    final data = await showDialog<_Row>(context: context, builder: (_) =>
      _ShiftTypeDialog(row: row));
    if (data == null || !mounted) return;
    await _mutate(() => _request('save_shift_type', data), 'شیفت ذخیره شد.');
  }

  Future<void> _assign({bool defaultShift = false}) async {
    final person = _employee;
    if (person == null) return;
    final shift = await _pick('انتخاب شیفت', 'list_shift_types', 'name');
    if (shift == null || !mounted) return;
    if (defaultShift) {
      final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('تغییر شیفت پیش‌فرض'),
        content: Text('شیفت پیش‌فرض ${_value(person, 'employee_name')} به ${_value(shift, 'name')} تغییر کند؟'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأیید'))]));
      if (confirm != true || !mounted) return;
      await _mutate(() async {
        await _request('update_default_shift', {'employee': person['name'], 'shift_type': shift['name']});
        _employee = {...person, 'default_shift': shift['name']};
      }, 'شیفت پیش‌فرض تغییر کرد.');
      return;
    }
    final range = await showDialog<_Row>(context: context, builder: (_) => const _RangeDialog());
    if (range == null || !mounted) return;
    await _mutate(() => _request('create_shift_assignment', {
      'employee': person['name'], 'shift_type': shift['name'], ...range,
    }), 'تخصیص شیفت ثبت شد.');
  }

  Future<void> _endAssignment(_Row row) async {
    final person = _employee;
    if (person == null) return;
    final day = await _chooseDate(context, DateTime.tryParse(_value(row, 'end_date')) ?? DateTime.now());
    if (day == null || !mounted) return;
    await _mutate(() => _request('update_shift_end', {
      'employee': person['name'], 'assignment': row['name'], 'end_date': _iso(day),
    }), 'تاریخ پایان تخصیص ذخیره شد.');
  }

  Future<void> _checkin(_Row row, String decision) async {
    final reason = await _reason(context, decision == 'approve' ? 'دلیل تأیید تردد' : 'دلیل رد تردد');
    if (reason == null || !mounted) return;
    await _mutate(() => _call(_client, 'hr_self_service.review_checkin', widget.company,
      {'review_id': row['review_id'], 'decision': decision, 'reason': reason}), 'نتیجه بازبینی ثبت شد.');
  }

  Future<void> _exit(_Row state, {required bool finish}) async {
    final saved = DateTime.tryParse(_value(state, 'relieving_date'));
    final day = finish ? saved : await _chooseDate(context, saved ?? DateTime.now());
    if (day == null || !mounted) return;
    final reason = await _reason(context, finish ? 'تأیید قطعی خاتمه همکاری' : 'دلیل و ثبت پیش‌نویس خروج');
    if (reason == null || !mounted) return;
    await _mutate(() => _request('save_exit', {'employee': widget.employee,
      'last_day': _iso(day), 'reason': reason, 'finish': finish ? 1 : 0}),
      finish ? 'خاتمه همکاری ثبت شد.' : 'پیش‌نویس خروج ثبت شد.');
  }

  Future<void> _editExit(_Row state) async {
    final day = await _chooseDate(context,
      DateTime.tryParse(_value(state, 'relieving_date')) ?? DateTime.now());
    if (day == null || !mounted) return;
    final reason = await _reason(context, 'دلیل اصلاح پیش‌نویس خروج');
    if (reason == null || !mounted) return;
    await _mutate(() => _request('update_exit_draft', {
      'employee': widget.employee, 'interview': state['active_draft'],
      'expected_day': _value(state, 'relieving_date'), 'last_day': _iso(day),
      'reason': reason,
    }), 'پیش‌نویس خروج اصلاح شد.');
  }

  Future<void> _cancelExit(_Row state) async {
    String? restoreDay;
    var clearDate = false;
    String title;
    if (state['restore_known'] == true) {
      final previous = _value(state, 'previous_relieving_date');
      title = previous.isEmpty
        ? 'لغو خروج و پاک کردن تاریخ پایان همکاری'
        : 'لغو خروج و بازگردانی تاریخ ${_date(previous)}';
    } else {
      final choice = await showDialog<String>(context: context, builder: (ctx) =>
        AlertDialog(title: const Text('لغو پیش‌نویس خروج'),
          content: const Text('تاریخ پیش از ثبت این پیش‌نویس مشخص نیست. وضعیت تاریخ پایان همکاری را انتخاب کنید.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'restore'), child: const Text('بازگردانی تاریخ مشخص')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'clear'), child: const Text('پاک کردن تاریخ پایان')),
          ]));
      if (choice == null || !mounted) return;
      clearDate = choice == 'clear';
      if (!clearDate) {
        final day = await _chooseDate(context,
          DateTime.tryParse(_value(state, 'relieving_date')) ?? DateTime.now());
        if (day == null || !mounted) return;
        restoreDay = _iso(day);
      }
      title = clearDate ? 'لغو خروج و پاک کردن تاریخ پایان همکاری'
        : 'لغو خروج و بازگردانی تاریخ ${_date(restoreDay)}';
    }
    final reason = await _reason(context, title);
    if (reason == null || !mounted) return;
    await _mutate(() => _request('cancel_exit_draft', {
      'employee': widget.employee, 'interview': state['active_draft'],
      'expected_day': _value(state, 'relieving_date'), 'reason': reason,
      if (restoreDay != null) 'restore_day': restoreDay,
      if (clearDate) 'clear_date': 1,
    }), 'پیش‌نویس خروج لغو شد.');
  }

  Widget _exitBody(_Row state) {
    final interviews = _rows(state['interviews']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(child: ListTile(title: Text(_value(state, 'employee_name')),
        subtitle: Text('وضعیت: ${_status(state['status'])}\nآخرین روز همکاری: ${_date(state['relieving_date'])}'))),
      for (final item in interviews) Card(child: ListTile(title: const Text('پرونده خروج'),
        subtitle: Text(_status(item['status'])))),
      const Text('این عملیات فقط رابطه استخدامی را مدیریت می‌کند؛ تسویه مالی و حساب کاربری مستقل از آن هستند.'),
      if (state['can_create'] == true)
        FilledButton(onPressed: _busy ? null : () => _exit(state, finish: false), child: const Text('ثبت پیش‌نویس خروج')),
      if (state['can_edit'] == true)
        OutlinedButton(onPressed: _busy ? null : () => _editExit(state), child: const Text('اصلاح پیش‌نویس خروج')),
      if (state['can_cancel'] == true)
        OutlinedButton(onPressed: _busy ? null : () => _cancelExit(state), child: const Text('لغو پیش‌نویس خروج')),
      if (state['can_finish'] == true)
        FilledButton(onPressed: _busy ? null : () => _exit(state, finish: true),
          child: const Text('تأیید قطعی پایان همکاری')),
    ]);
  }

  Widget _row(_Row row) {
    switch (widget.section) {
      case HrEssentialSection.shifts:
        if (_employee == null) {
          return Card(child: ListTile(title: Text(_value(row, 'name')),
            subtitle: Text('${_value(row, 'start_time')} تا ${_value(row, 'end_time')}'),
            trailing: widget.access['hr.shift_type_write'] == true
              ? IconButton(onPressed: _busy ? null : () => _shiftType(row),
                tooltip: 'ویرایش شیفت', icon: const Icon(Icons.edit_outlined)) : null));
        }
        return Card(child: ListTile(title: Text(_value(row, 'shift_type')),
          subtitle: Text('${_date(row['start_date'])} تا ${row['end_date'] == null ? 'بدون پایان' : _date(row['end_date'])}'),
          trailing: widget.access['hr.shift_edit'] == true ? IconButton(
            tooltip: 'تاریخ پایان تخصیص', icon: const Icon(Icons.edit_calendar_outlined),
            onPressed: _busy ? null : () => _endAssignment(row)) : null));
      case HrEssentialSection.leave:
        if (row['request_kind'] == 'Hourly') {
          final status = row['status'] == 'Cancelled' ? _status(row['status']) : switch (row['status_key']) {
            'draft' => 'پیش‌نویس',
            'submitted' => 'ارسال شده',
            'in_review' => 'در حال بررسی',
            'returned' => 'برگشت داده شده',
            _ => _status(row['status']),
          };
          return Card(child: ListTile(title: Text(_value(row, 'leave_type')),
            subtitle: Text([
              _date(row['from_date']),
              if (_value(row, 'start_time').isNotEmpty && _value(row, 'end_time').isNotEmpty)
                '${_value(row, 'start_time')} تا ${_value(row, 'end_time')}',
              if (row['hours'] != null) '${formatNumber(row['hours'])} ساعت',
              if (row['status'] == 'Approved' && row['native_status'] != 'Created')
                'ثبت نهایی در دفتر مرخصی تأیید نشده',
            ].join(' • ')),
            trailing: Text(status)));
        }
        return Card(child: ListTile(title: Text(_value(row, 'leave_type')),
          subtitle: Text('${_date(row['from_date'])} تا ${_date(row['to_date'])} • ${formatNumber(row['total_leave_days'])} روز'),
          trailing: Text(_status(row['status']))));
      case HrEssentialSection.checkins:
        final flags = (row['review_flags'] as List? ?? const []).map((flag) => switch (flag) {
          'future_device_time' => 'زمان دستگاه در آینده',
          'outside_employment' => 'خارج از دوره استخدام',
          _ => 'نیاز به بازبینی',
        }).join('، ');
        return Card(child: Padding(padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_value(row, 'employee_name').isEmpty ? 'پرسنل منتسب' : _value(row, 'employee_name')),
            Text('${row['log_type'] == 'IN' ? 'ورود' : 'خروج'} • ${formatDateTimeJalali(row['time'])}'),
            Text('دریافت: ${formatDateTimeJalali(row['received_at'])}'),
            Text(flags),
            Wrap(spacing: 8, children: [
              OutlinedButton(onPressed: _busy ? null : () => _checkin(row, 'reject'), child: const Text('رد')),
              if (widget.access['hr.checkin_approve'] == true)
                FilledButton(onPressed: _busy ? null : () => _checkin(row, 'approve'), child: const Text('تأیید')),
            ]),
          ])));
      case HrEssentialSection.reports:
        return Card(child: ListTile(title: Text(_value(row, 'employee_name').isEmpty ? 'ثبت‌کننده گزارش' : _value(row, 'employee_name')),
          subtitle: Text('${_date(row['report_date'])} • ${formatNumber(row['total_minutes'])} دقیقه • ${_status(row['status'])}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: _busy ? null : () async {
            await Navigator.push<void>(context, MaterialPageRoute(builder: (_) =>
              WorkReportDetailsPage(company: widget.company, reportId: _value(row, 'name'))));
            if (mounted) _reload(reset: true);
          }));
      case HrEssentialSection.exit:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl,
    child: Scaffold(appBar: AsoudHeader(title: _title, subtitle: widget.company),
      body: SafeArea(child: FutureBuilder<_Row>(future: _future, builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return ErrorState(failure: snapshot.error!, onRetry: _reload);
        final data = snapshot.data ?? const {};
        final rows = _rows(data['rows'] ?? const []);
        final person = _employee;
        return ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) const LinearProgressIndicator(),
          if (widget.section == HrEssentialSection.exit) _exitBody(data) else ...[
            if (widget.section == HrEssentialSection.shifts || widget.section == HrEssentialSection.leave)
              OutlinedButton.icon(icon: const Icon(Icons.person_search_outlined),
                onPressed: _busy ? null : _pickEmployee,
                label: Text(person == null ? 'انتخاب پرسنل' : _value(person, 'employee_name'))),
            if (widget.section == HrEssentialSection.shifts) ...[
              if (person == null && widget.access['hr.shift_type_create'] == true)
                FilledButton(onPressed: _busy ? null : () => _shiftType(), child: const Text('تعریف شیفت')),
              if (person != null) ...[
                Text('شیفت پیش‌فرض: ${_value(person, 'default_shift').isEmpty ? 'ثبت نشده' : _value(person, 'default_shift')}'),
                Wrap(spacing: 8, children: [
                  if (widget.access['hr.shift_default'] == true)
                    OutlinedButton(onPressed: _busy ? null : () => _assign(defaultShift: true), child: const Text('شیفت پیش‌فرض')),
                  if (widget.access['hr.shift_assign'] == true)
                    FilledButton(onPressed: _busy ? null : () => _assign(), child: const Text('تخصیص شیفت')),
                  TextButton(onPressed: _busy ? null : () { _employee = null; _reload(reset: true); }, child: const Text('انواع شیفت')),
                ]),
              ],
            ],
            if (widget.section == HrEssentialSection.leave && person != null) ...[
              OutlinedButton(onPressed: _busy ? null : () async {
                final day = await _chooseDate(context, _asOf);
                if (day != null && mounted) { _asOf = day; _reload(reset: true); }
              }, child: Text('مانده در تاریخ ${_date(_iso(_asOf))}')),
              for (final balance in _rows(data['balances'] ?? const []))
                Card(child: ListTile(title: Text(_value(balance, 'leave_type')),
                  subtitle: Text('مانده قابل استفاده: ${formatNumber(balance['available'])} روز'))),
              const Text('سوابق درخواست مرخصی'),
              DropdownButtonFormField<String>(
                initialValue: _leaveHistoryKind,
                decoration: const InputDecoration(labelText: 'نوع مرخصی'),
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('روزانه')),
                  DropdownMenuItem(value: 'hourly', child: Text('ساعتی')),
                ],
                onChanged: _busy ? null : (value) {
                  if (value == null || value == _leaveHistoryKind) return;
                  _leaveHistoryKind = value;
                  _reload(reset: true);
                }),
            ],
            if ((widget.section == HrEssentialSection.leave && person != null) ||
                widget.section == HrEssentialSection.reports)
              DropdownButtonFormField<String>(initialValue: _filter ?? '', decoration: const InputDecoration(labelText: 'وضعیت'),
                items: [const DropdownMenuItem(value: '', child: Text('همه وضعیت‌های قابل مشاهده')),
                  for (final status in widget.section == HrEssentialSection.leave
                    ? ['Open', 'Approved', 'Rejected', 'Cancelled']
                    : ['Submitted', 'Under Review', 'Approved', 'Returned'])
                    DropdownMenuItem(value: status, child: Text(_status(status)))],
                onChanged: _busy ? null : (value) { _filter = value == '' ? null : value; _reload(reset: true); }),
            if (rows.isEmpty) Padding(padding: const EdgeInsets.all(16),
              child: Text(widget.section == HrEssentialSection.leave && person == null
                ? 'ابتدا پرسنل را انتخاب کنید.' : 'موردی برای نمایش وجود ندارد.')),
            ...rows.map(_row),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              TextButton(onPressed: _busy || _start == 0 ? null : () { _start -= _limit; _reload(); },
                child: const Text('قبلی')),
              TextButton(onPressed: _busy || rows.length < _limit ? null : () { _start += _limit; _reload(); },
                child: const Text('بعدی')),
            ]),
          ],
        ]);
      }))));
}

Future<DateTime?> _chooseDate(BuildContext context, DateTime initial) =>
    showAsoudJalaliPicker(context, initialDate: initial);

Future<String?> _reason(BuildContext context, String title) =>
  showDialog<String>(context: context, builder: (_) => _ReasonDialog(title: title));

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title});
  final String title;
  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}
class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(title: Text(widget.title),
    content: TextField(controller: _controller, maxLength: 500, maxLines: 3,
      onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'دلیل')),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: _controller.text.trim().isEmpty ? null : () =>
        Navigator.pop(context, _controller.text.trim()), child: const Text('ثبت'))]);
}

class _PickerDialog extends StatefulWidget {
  const _PickerDialog({required this.title, required this.label, required this.load});
  final String title, label;
  final Future<List<_Row>> Function(String, int) load;
  @override
  State<_PickerDialog> createState() => _PickerDialogState();
}
class _PickerDialogState extends State<_PickerDialog> {
  final _query = TextEditingController();
  String _submitted = '';
  int _start = 0;
  late Future<List<_Row>> _future = widget.load('', 0);
  @override
  void dispose() { _query.dispose(); super.dispose(); }
  void _reload() => setState(() { _future = widget.load(_submitted, _start); });
  @override
  Widget build(BuildContext context) => AlertDialog(title: Text(widget.title),
    content: SizedBox(width: 440, height: 360, child: Column(children: [
      TextField(controller: _query, textInputAction: TextInputAction.search,
        onSubmitted: (query) { _submitted = query.trim(); _start = 0; _reload(); },
        decoration: InputDecoration(labelText: 'جست‌وجو', suffixIcon: IconButton(
          onPressed: () { _submitted = _query.text.trim(); _start = 0; _reload(); },
          icon: const Icon(Icons.search)))),
      Expanded(child: FutureBuilder<List<_Row>>(future: _future, builder: (_, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return ErrorState(failure: snapshot.error!, onRetry: _reload);
        final rows = snapshot.data ?? const [];
        return Column(children: [
          Expanded(child: rows.isEmpty ? const Center(child: Text('موردی یافت نشد.')) :
            ListView.builder(itemCount: rows.length, itemBuilder: (_, i) => ListTile(
              title: Text(_value(rows[i], widget.label)), onTap: () => Navigator.pop(context, rows[i])))),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            TextButton(onPressed: _start == 0 ? null : () { _start -= _limit; _reload(); }, child: const Text('قبلی')),
            TextButton(onPressed: rows.length < _limit ? null : () { _start += _limit; _reload(); }, child: const Text('بعدی')),
          ]),
        ]);
      })),
    ])), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف'))]);
}

class _ShiftTypeDialog extends StatefulWidget {
  const _ShiftTypeDialog({this.row});
  final _Row? row;
  @override
  State<_ShiftTypeDialog> createState() => _ShiftTypeDialogState();
}
class _ShiftTypeDialogState extends State<_ShiftTypeDialog> {
  late final _name = TextEditingController(text: widget.row?['name']?.toString() ?? '');
  late TimeOfDay _first = _readTime(widget.row?['start_time'], const TimeOfDay(hour: 8, minute: 0));
  late TimeOfDay _last = _readTime(widget.row?['end_time'], const TimeOfDay(hour: 16, minute: 0));
  TimeOfDay _readTime(Object? raw, TimeOfDay fallback) {
    final parts = raw?.toString().split(':') ?? [];
    if (parts.length < 2) return fallback;
    final hour = int.tryParse(parts[0]), minute = int.tryParse(parts[1]);
    return hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59
        ? fallback : TimeOfDay(hour: hour, minute: minute);
  }
  String _clock(TimeOfDay v) => '${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}';
  @override
  void dispose() { _name.dispose(); super.dispose(); }
  Future<void> _time(bool first) async {
    final time = await showTimePicker(context: context, initialTime: first ? _first : _last,
      cancelText: 'انصراف', confirmText: 'تأیید', builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl, child: MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!)));
    if (time != null && mounted) setState(() { if (first) { _first = time; } else { _last = time; } });
  }
  @override
  Widget build(BuildContext context) => AlertDialog(title: Text(widget.row == null ? 'تعریف شیفت' : 'ویرایش شیفت'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _name, enabled: widget.row == null, onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'نام شیفت')),
      ListTile(title: const Text('شروع'), trailing: Text(_clock(_first)), onTap: () => _time(true)),
      ListTile(title: const Text('پایان'), trailing: Text(_clock(_last)), onTap: () => _time(false)),
      if (_last.hour * 60 + _last.minute < _first.hour * 60 + _first.minute)
        const Text('شیفت شب؛ پایان در روز بعد'),
      const Text('نوع شیفت بین دفترها مشترک است.'),
    ])), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: _name.text.trim().isEmpty || _first == _last ? null : () => Navigator.pop(context,
        {'name': _name.text.trim(), 'start_time': _clock(_first), 'end_time': _clock(_last), 'edit': widget.row == null ? 0 : 1}),
        child: const Text('ذخیره'))]);
}

class _RangeDialog extends StatefulWidget {
  const _RangeDialog();
  @override
  State<_RangeDialog> createState() => _RangeDialogState();
}
class _RangeDialogState extends State<_RangeDialog> {
  DateTime _start = DateTime.now();
  DateTime? _end;
  Future<void> _pick(bool first) async {
    final date = await _chooseDate(context, first ? _start : _end ?? _start);
    if (date != null && mounted) setState(() { if (first) { _start = date; } else { _end = date; } });
  }
  @override
  Widget build(BuildContext context) => AlertDialog(title: const Text('دوره تخصیص شیفت'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(title: const Text('شروع'), trailing: Text(_date(_iso(_start))), onTap: () => _pick(true)),
      ListTile(title: const Text('پایان اختیاری'), subtitle: Text(_end == null ? 'بدون پایان' : _date(_iso(_end!))),
        onTap: () => _pick(false), trailing: IconButton(tooltip: 'بدون پایان',
          onPressed: () => setState(() => _end = null), icon: const Icon(Icons.clear))),
      if (_end != null && _iso(_end!).compareTo(_iso(_start)) < 0)
        const Text('تاریخ پایان نمی‌تواند پیش از شروع باشد.'),
    ]), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: _end != null && _iso(_end!).compareTo(_iso(_start)) < 0 ? null :
        () => Navigator.pop(context, {'start_date': _iso(_start), if (_end != null) 'end_date': _iso(_end!)}),
        child: const Text('ثبت تخصیص'))]);
}

class WorkReportDetailsPage extends StatefulWidget {
  const WorkReportDetailsPage({required this.company, required this.reportId, this.localReport, super.key});
  final String company, reportId;
  final WorkReport? localReport;
  @override
  State<WorkReportDetailsPage> createState() => _WorkReportDetailsPageState();
}
class _WorkReportDetailsPageState extends State<WorkReportDetailsPage> {
  late final _client = context.read<FrappeApiClient>();
  late Future<_Row> _future = _load();
  bool _busy = false, _invalidated = false;
  int _scopeVersion = 0;
  StreamSubscription<bool>? _subscription;
  @override
  void initState() {
    super.initState();
    final client = _client;
    if (client is! FrappeClient) return;
    _subscription = client.accessChanges.listen((_) {
      if (!mounted) return;
      setState(() {
        _invalidated = true;
        _scopeVersion++;
        _future = _load();
      });
    });
  }
  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<_Row> _load() async {
    if (_invalidated) throw FrappeClient.queueContextChanged;
    final version = _scopeVersion;
    final client = _client;
    final scope = client is FrappeClient ? client.queueContext : null;
    final local = widget.localReport;
    if (local != null && (!_client.isAuthenticated || local.id.startsWith('local-') || local.id.isEmpty)) {
      return {...local.toJson(), 'total_minutes': local.totalMinutes, 'manager_comment': local.managerComment, 'own': true};
    }
    final result = await _call(_client, 'hr_operations.get_report_detail', widget.company, {'report': widget.reportId});
    if (_invalidated || version != _scopeVersion || (client is FrappeClient && client.queueContext != scope)) {
      throw FrappeClient.queueContextChanged;
    }
    return _object(result);
  }
  Future<void> _action(String action, _Row data) async {
    if (_busy || _invalidated || (action == 'send' && data['can_write'] != true)) return;
    if (action == 'return') {
      final reason = await _reason(context, 'دلیل بازگشت گزارش');
      if (reason == null || !mounted) return;
      data = {...data, 'comment': reason};
    }
    setState(() => _busy = true);
    try {
      if (action == 'send') {
        await WorkReportSubmissionRepository(_client).send(WorkReport.fromJson(data), company: widget.company);
      } else {
        await _call(_client, 'hr.review_report', widget.company,
          {'report': widget.reportId, 'action': action, if (data['comment'] != null) 'comment': data['comment']});
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('عملیات گزارش ثبت شد.')));
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureDetail(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(
    appBar: const AsoudHeader(title: 'جزئیات گزارش کار'),
    body: FutureBuilder<_Row>(key: ValueKey(_scopeVersion), future: _future, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return ErrorState(failure: snapshot.error!, onRetry: () => setState(() => _future = _load()));
      final data = snapshot.data!;
      final report = WorkReport.fromJson(data);
      return ListView(padding: const EdgeInsets.all(16), children: [
        if (_busy) const LinearProgressIndicator(),
        Card(child: ListTile(title: Text(_date(data['report_date'])),
          subtitle: Text('${_status(report.status)} • ${formatNumber(report.totalMinutes)} دقیقه'))),
        if (report.managerComment.isNotEmpty) Card(child: ListTile(title: const Text('نظر مدیر'), subtitle: Text(report.managerComment))),
        if (report.activities.isEmpty) const Text('فعالیتی ثبت نشده است.'),
        for (final activity in report.activities) Card(child: ListTile(title: Text(activity.title),
          subtitle: Text([ '${formatNumber(activity.durationMinutes)} دقیقه',
            'پیشرفت: ${formatNumber(activity.progress)}٪',
            if (activity.description.isNotEmpty) activity.description,
            if (activity.output.isNotEmpty) 'خروجی: ${activity.output}',
            if (activity.blocker.isNotEmpty) 'مانع: ${activity.blocker}',
          ].join('\n')))),
        if (data['can_review'] == true) Wrap(spacing: 8, children: [
          if (report.status == 'Submitted') OutlinedButton(onPressed: _busy ? null : () => _action('review', data), child: const Text('شروع بررسی')),
          OutlinedButton(onPressed: _busy ? null : () => _action('return', data), child: const Text('بازگشت')),
          FilledButton(onPressed: _busy ? null : () => _action('approve', data), child: const Text('تأیید گزارش')),
        ]),
        if (data['own'] == true && data['can_write'] == true && _client.isAuthenticated && report.activities.isNotEmpty &&
            report.id.isNotEmpty && !report.id.startsWith('local-') &&
            (report.status == 'Draft' || report.status == 'Returned'))
          FilledButton(onPressed: _busy ? null : () => _action('send', data), child: const Text('ارسال به مافوق')),
      ]);
    })));
}
