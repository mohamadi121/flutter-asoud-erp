import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_exception.dart';
import '../../core/network/frappe_client.dart';
import '../../core/theme/asoud_colors.dart';
import '../../core/theme/asoud_tile_colors.dart';
import '../../core/utils/jalali_date.dart';
import '../../core/utils/persian_time_zone.dart';
import '../../core/widgets/asoud_jalali_picker.dart';
import '../../core/widgets/asoud_ui.dart';
import 'calendar_repository.dart';
import 'calendar_scope_guard.dart';
import 'calendar_device_notifications.dart';
import 'official_holiday_import.dart';
import '../workflows/presentation/pages/workflow_task_detail_page.dart';
import '../directives/presentation/directive_pages.dart';

const _calendarBlue = AsoudColors.primary;

/// The same interactive calendar is used on home and on the full page.
class AsoudCalendar extends StatefulWidget {
  const AsoudCalendar({
    required this.company,
    this.compact = false,
    this.createReminder = false,
    this.repository,
    this.now,
    this.initialDate,
    this.onDateSelected,
    this.focusReminderId,
    super.key,
  });
  final String company;
  final bool compact;
  final bool createReminder;
  final CalendarRepository? repository;
  final DateTime? now, initialDate;
  final ValueChanged<DateTime>? onDateSelected;
  final String? focusReminderId;
  @override
  State<AsoudCalendar> createState() => _AsoudCalendarState();
}

class _AsoudCalendarState extends State<AsoudCalendar> {
  late CalendarRepository repository = widget.repository ??
      CalendarRepository(context.read<FrappeApiClient?>(), widget.company);
  late DateTime selected =
      DateUtils.dateOnly(widget.initialDate ?? widget.now ?? DateTime.now());
  late DateTime month = selected;
  bool loading = true, busy = false;
  String view = 'month';
  bool get weekly => view == 'week';
  bool get daily => view == 'day';
  bool get agenda => view == 'agenda';
  CalendarRow data = {};
  String? error, editing, notificationWarning;
  String newKind = 'Reminder';
  int generation = 0;
  DateTime? loadedFrom, loadedTo;
  DateTime? freshFrom, freshTo, fetchedAt;
  String category = 'همه';
  String taskStatus = 'all', taskPriority = 'all';
  DateTime? get today => widget.now == null
      ? dateInTimeZone(data['timezone'] as String?) : DateUtils.dateOnly(widget.now!);

  @override
  void initState() {
    super.initState();
    editing = widget.createReminder ? 'new' : widget.focusReminderId;
    CalendarDeviceNotifications.instance.opened
        .addListener(_notificationOpened);
    _load();
  }

  @override
  void didUpdateWidget(AsoudCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company || oldWidget.repository != widget.repository) {
      generation++;
      repository = widget.repository ?? CalendarRepository(context.read<FrappeApiClient?>(), widget.company);
      data = {}; error = null; editing = null; busy = false;
      loadedFrom = loadedTo = freshFrom = freshTo = fetchedAt = null;
      _load();
    }
  }

  @override
  void dispose() {
    generation++;
    CalendarDeviceNotifications.instance.opened
        .removeListener(_notificationOpened);
    super.dispose();
  }

  Future<void> _notificationOpened() async {
    final api = repository.client;
    if (isPersonnelRepresentation(api)) return;
    final notice = CalendarDeviceNotifications.instance.opened.value;
    if (notice == null) return;
    try {
      final scope = await repository.notificationScope();
      if (!mounted ||
          notice['scope'] != scope ||
          !identical(
              CalendarDeviceNotifications.instance.opened.value, notice) ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      CalendarDeviceNotifications.instance.opened.value = null;
      final date = DateTime.tryParse('${notice['date']}');
      if (date == null) return;
      if (widget.compact) {
        setState(() {
          selected = date;
          month = date;
        });
        await Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => AsoudCalendar(
                    company: widget.company,
                    repository: repository,
                    initialDate: date,
                    now: widget.now,
                    focusReminderId: notice['id'] as String?,
                    onDateSelected: (value) {
                      if (mounted) {
                        setState(() {
                          selected = value;
                          month = value;
                        });
                      }
                    })));
        if (mounted) _load();
      } else {
        _select(date);
        setState(() => editing = notice['id'] as String?);
      }
    } catch (_) {
      /* Changed identity: do not open cached personal information. */
    }
  }

  List<CalendarRow> get items => calendarRows(data['items']);
  DateTime _add(DateTime value, int days) =>
      DateTime(value.year, value.month, value.day + days);
  DateTime get first {
    final j = JalaliDate.fromDateTime(month);
    return parseJalaliDate('${j.year}/${j.month}/1')!;
  }

  DateTime get last {
    final j = JalaliDate.fromDateTime(month);
    final total = j.year * 12 + j.month;
    return _add(parseJalaliDate('${total ~/ 12}/${total % 12 + 1}/1')!, -1);
  }

  DateTime get weekStart => widget.compact
      ? _add(selected, -3)
      : _add(selected, -((selected.weekday + 1) % 7));
  DateTime get visibleFrom => daily ? selected : widget.compact || weekly ? weekStart : first;
  DateTime get visibleTo => daily ? selected : widget.compact || weekly ? _add(weekStart, 6) : last;

  Future<void> _load({bool refreshRemote = true, String? source}) async {
    final token = ++generation;
    final resolveToday = loadedFrom == null && widget.initialDate == null && widget.now == null;
    final from = visibleFrom;
    final to = visibleTo;
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final result = await repository.load(
        from,
        to,
        refreshRemote: refreshRemote, source: source,
      );
      if (mounted && token == generation) {
        setState(() {
          data = result;
          loadedFrom = from;
          loadedTo = to;
          if (result['cached'] != true) {
            freshFrom = from;
            freshTo = to;
            fetchedAt = DateTime.now();
          }
          error = result['load_warning'] as String?;
          notificationWarning = result['notification_warning'] as String?;
          if (resolveToday && today != null) {
            selected = today!;
            month = selected;
          }
        });
        if (resolveToday && (selected.isBefore(from) || selected.isAfter(to))) {
          await _load(refreshRemote: refreshRemote, source: source);
          return;
        }
        await _notificationOpened();
      }
    } catch (e) {
      if (mounted && token == generation) {
        setState(() {
          data = {};
          error = _message(e);
        });
      }
    } finally {
      if (mounted && token == generation) setState(() => loading = false);
    }
  }

  String _message(Object e) => e is ApiException
      ? e.message
      : e is StateError
          ? e.message
          : 'دریافت یا ذخیره تقویم انجام نشد؛ دوباره تلاش کنید.';

  Future<void> _perform(Future<void> Function() action,
      {bool refreshRemote = true}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() => editing = null);
      await _load(refreshRemote: refreshRemote);
    } catch (e) {
      if (mounted) {
        await _load(refreshRemote: false);
        if (mounted) setState(() => error = _message(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _meeting([CalendarRow? row]) async {
    try {
      final detail = row == null ? null : await repository.getMeeting('${row['source_id']}');
      if (!mounted) return;
      final changed = await showDialog<bool>(context: context, barrierDismissible: false,
        builder: (_) => CalendarScopeGuard(repository: repository, child: _MeetingEditor(repository: repository, initial: detail, date: selected,
          canParticipants: data['can_meeting_participants'] == true,
          onOpenRecord: row == null ? null : () => _showSource(row))));
      if (changed == true && mounted) await _load(source: 'Event');
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _save(CalendarRow row) => _perform(() async {
        if (row['kind'] == 'Organization') {
          final preview = await repository.previewHoliday(row);
          if (!mounted) return;
          final overlaps = calendarRows(preview['overlaps']);
          if (overlaps.isNotEmpty) {
            final confirmed = await showDialog<bool>(context: context,
              builder: (dialog) => AlertDialog(
                title: const Text('تعطیلات همپوشان'),
                content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('این موارد در همین دفتر همزمان هستند. ثبت جداگانه تأیید می‌شود؟'),
                  for (final item in overlaps)
                    Text('${item['title']} · ${formatJalaliIso('${item['start_date']}')} تا ${formatJalaliIso('${item['end_date']}')}'),
                ])),
                actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('انصراف')),
                  FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('ثبت جداگانه'))],
              ));
            if (confirmed != true) return;
          }
          await repository.holiday({...row, 'revision': preview['revision'], 'confirm_overlap': overlaps.isNotEmpty});
        } else {
          await repository.save(row);
          // Local persistence is success even when the server is unavailable.
          // The existing sync action sends the durable queue explicitly.
        }
        if (!mounted) return;
        setState(() {
          selected = DateTime.tryParse('${row['date']}') ?? selected;
          month = selected;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(row['kind'] == 'Organization' || isPersonnelRepresentation(repository.client)
              ? 'تغییر در سرور ذخیره شد.'
              : 'روی دستگاه ذخیره شد؛ در انتظار ارسال به سرور.'),
        ));
      }, refreshRemote: row['kind'] == 'Organization' || isPersonnelRepresentation(repository.client));

  Future<void> _delete(CalendarRow row) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف از تقویم؟'),
        content: Text('${row['title']}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (yes == true) await _save({...row, 'deleted': true});
  }

  Future<void> _resolve(CalendarRow local) => _perform(() async {
    final server = await repository.serverPersonal('${local['id']}');
    if (!mounted) return;
    final remote = calendarMap(server['item']);
    final choice = await showDialog<String>(context: context,
      builder: (dialog) => CalendarScopeGuard(repository: repository, child: AlertDialog(
        title: const Text('مقایسه تغییر محلی و سرور'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('تغییر این دستگاه'),
            Text('${local['title']}\n${formatJalaliIso('${local['date']}')} — ${formatJalaliIso('${local['end_date']}')}\n${toPersianDigits(local['time'] ?? '')}'),
            Text(local['deleted'] == true ? 'درخواست حذف' : local['done'] == true ? 'تکمیل‌شده' : 'باز'),
            const Divider(), const Text('نسخه فعلی سرور'),
            if (remote.isEmpty) const Text('رکورد در سرور حذف شده است.')
            else ...[
              Text('${remote['title']}\n${formatJalaliIso('${remote['date']}')} — ${formatJalaliIso('${remote['end_date']}')}\n${toPersianDigits(remote['time'] ?? '')}'),
              Text(remote['done'] == true ? 'تکمیل‌شده' : 'باز'),
            ],
          ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('فعلاً حفظ شود')),
          TextButton(onPressed: () => Navigator.pop(dialog, 'server'), child: const Text('پذیرش سرور')),
          if (remote.isNotEmpty && local['deleted'] == true) TextButton(onPressed: () => Navigator.pop(dialog, 'delete'), child: const Text('تأیید حذف نسخه فعلی سرور')),
          if (remote.isNotEmpty) TextButton(onPressed: () => Navigator.pop(dialog, 'edit'), child: const Text('اصلاح تغییر محلی')),
        ],
      )));
    if (!mounted || choice == null) return;
    if (choice == 'server') {
      await repository.resolveConflict('${local['id']}', server,
        expectedMutation: local['mutation_id'] as String?);
      return;
    }
    if (choice == 'delete') {
      await repository.resolveConflict('${local['id']}', server, edited: {...local, 'deleted': true},
        expectedMutation: local['mutation_id'] as String?);
      await repository.retry('${local['id']}');
      return;
    }
    final edited = await showDialog<CalendarRow>(context: context,
      builder: (dialog) => CalendarScopeGuard(repository: repository, child: Dialog(child: SingleChildScrollView(child: CalendarEntryEditor(
        date: DateTime.parse('${local['date']}'), kind: '${local['kind']}',
        busy: false, row: {...local, 'deleted': false},
        deviceNotifications: !isPersonnelRepresentation(repository.client),
        onCancel: () => Navigator.pop(dialog),
        onSave: (value) async => Navigator.pop(dialog, value),
      )))));
    if (edited != null) {
      await repository.resolveConflict('${local['id']}', server, edited: edited,
        expectedMutation: local['mutation_id'] as String?);
      await repository.retry('${local['id']}');
    }
  });

  void _select(DateTime date) {
    widget.onDateSelected?.call(date);
    setState(() {
      selected = date;
      month = date;
      editing = null;
    });
    final from = visibleFrom;
    final to = visibleTo;
    if (loadedFrom != from || loadedTo != to || data['coverage_complete'] == false ||
        fetchedAt == null || DateTime.now().difference(fetchedAt!) >= const Duration(minutes: 2)) {
      _loadView();
    }
  }

  void _loadView() {
    final fresh = freshFrom != null && freshTo != null && fetchedAt != null &&
        !visibleFrom.isBefore(freshFrom!) && !visibleTo.isAfter(freshTo!) &&
        DateTime.now().difference(fetchedAt!) < const Duration(minutes: 2);
    _load(refreshRemote: !fresh);
  }

  void _move(int delta) {
    if (daily) {
      _select(_add(selected, delta));
      return;
    }
    if (weekly || widget.compact) {
      _select(_add(selected, delta * 7));
      return;
    }
    final j = JalaliDate.fromDateTime(month);
    final total = j.year * 12 + j.month - 1 + delta;
    if (total ~/ 12 < 1200 || total ~/ 12 > 1500) return;
    _select(parseJalaliDate('${total ~/ 12}/${total % 12 + 1}/1')!);
  }

  List<CalendarRow> _on(DateTime date) {
    final key = calendarDate(date);
    return items
        .where(
          (r) =>
              '${r['date']}'.compareTo(key) <= 0 &&
              '${r['end_date'] ?? r['date']}'.compareTo(key) >= 0,
        )
        .toList()
      ..sort((a, b) {
        final time = '${a['time'] ?? ''}'.compareTo('${b['time'] ?? ''}');
        return time != 0 ? time : '${a['id']}'.compareTo('${b['id']}');
      });
  }

  Widget _day(DateTime date) {
    final index = (date.weekday + 1) % 7;
    final isToday = DateUtils.isSameDay(date, today);
    final chosen = DateUtils.isSameDay(date, selected);
    final rows = _on(date);
    final holiday = date.weekday == DateTime.friday ||
        rows.any((r) => ['Official', 'Organization'].contains(r['kind']));
    final overdue = rows.any((r) => r['overdue'] == true && r['done'] != true);
    final background = AsoudTileColors.dayBackground(
        selected: chosen, overdue: overdue, holiday: holiday, today: isToday);
    final foreground = AsoudTileColors.dayForeground(selected: chosen);
    return Semantics(
      label:
          '${formatJalaliLong(date)}${isToday ? '، امروز' : ''}${holiday ? '، نشان تقویمی؛ وضعیت کاری تابع شیفت است' : ''}',
      selected: chosen,
      button: true,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
              color: isToday || chosen
                  ? AsoudColors.primary
                  : AsoudColors.border,
              width: isToday ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _select(date),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      const ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'][index],
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: foreground,
                        fontSize: isToday ? 14.4 : 12,
                        fontWeight: isToday ? FontWeight.w900 : FontWeight.w500,
                      ),
                    ),
                    Text(
                      toPersianDigits(JalaliDate.fromDateTime(date).day),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: foreground,
                        fontSize: isToday ? 19.2 : 16,
                        fontWeight: isToday ? FontWeight.w900 : FontWeight.w500,
                      ),
                    ),
                    SizedBox(
                      height: 8,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final row in rows.take(3))
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 1),
                                child: Icon(
                                    row['done'] == true
                                        ? Icons.check
                                        : Icons.circle,
                                    size: row['done'] == true ? 8 : 5,
                                    color: chosen
                                        ? Colors.white
                                        : _itemColor(row))),
                          if (rows.length > 3)
                            Text('+${toPersianDigits(rows.length - 3)}',
                                textDirection: TextDirection.ltr,
                                style:
                                    TextStyle(fontSize: 8, color: foreground)),
                        ],
                      ),
                    ),
                  ],
                )),
          ),
        ),
      ),
    );
  }

  Color _itemColor(CalendarRow row) =>
      row['kind'] == 'WorkHoliday'
          ? AsoudColors.danger
          : row['kind'] == 'HourlyLeave' || row['kind'] == 'WorkShift'
              ? AsoudColors.primary
              : row['overdue'] == true && row['done'] != true
          ? AsoudColors.danger
          : row['done'] == true || row['deadline'] == true
              ? const Color(0xFF22966B)
              : row['kind'] == 'Reminder'
                  ? const Color(0xFF8050BA)
                  : const Color(0xFF2878DE);

  Future<void> _showSource(CalendarRow row) async {
    // This is a read-only view of the original source returned by the existing calendar.
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => CalendarScopeGuard(repository: repository, child: Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
                child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${row['title']}',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Text(
                        '${formatJalaliIso('${row['date']}')} تا ${formatJalaliIso('${row['end_date'] ?? row['date']}')}'),
                    if (row['all_day'] != true && '${row['time'] ?? ''}'.isNotEmpty)
                      Text(
                          '${toPersianDigits(row['time'] ?? '')} — ${toPersianDigits(row['end_time'] ?? '')}'),
                    if (row['half_day'] == true)
                      Text('نیم‌روز: ${formatJalaliIso('${row['half_day_date'] ?? row['date']}')}'),
                    if ('${row['detail'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('${row['detail']}')
                    ],
                    if (['Event', 'Attendance Request', 'Travel Request', 'Leave Application', 'ASOUD Workflow Request', 'Shift Type', 'Holiday List'].contains(row['record_doctype'] ?? row['source_type']) &&
                        row['source_id'] is String && '${row['source_id']}'.trim().isNotEmpty &&
                        repository.client is FrappeClient && repository.client!.isAuthenticated &&
                        !isPersonnelRepresentation(repository.client))
                      TextButton.icon(icon: const Icon(Icons.open_in_new),
                        label: const Text('باز کردن سند اصلی در سامانه'),
                        onPressed: () async {
                          try {
                            await repository.notificationScope();
                            final api = repository.client as FrappeClient;
                            final route = '${row['record_doctype'] ?? row['source_type']}'.toLowerCase().replaceAll(' ', '-');
                            final uri = Uri.parse(api.serverIdentity).resolve(
                                '/app/${Uri.encodeComponent(route)}/${Uri.encodeComponent('${row['source_id']}')}');
                            if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                              throw StateError('باز کردن سند اصلی ممکن نشد.');
                            }
                          } catch (failure) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(_message(failure))));
                            }
                          }
                        }),
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('بستن')),
                  ]),
            )))));
  }

  Widget _editor(CalendarRow? row) => CalendarEntryEditor(
        key: ValueKey('$editing:$newKind'),
        date: selected,
        row: row,
        kind: row?['kind'] as String? ?? newKind,
        busy: busy || loading,
        deviceNotifications: !isPersonnelRepresentation(repository.client),
        onSave: _save,
        onCancel: () => setState(() => editing = null),
        onDelete: row == null ? null : () => _delete(row),
      );

  Widget _content() {
    final j = JalaliDate.fromDateTime(month);
    final dayRows = (agenda ? items : _on(selected))
        .where((row) => (category == 'همه' || row['kind'] == category || category == 'Directive' && row['task_kind'] == category) &&
          (taskStatus == 'all' || row['task_status'] == taskStatus || taskStatus == 'overdue' && row['overdue'] == true) &&
          (taskPriority == 'all' || row['priority'] == taskPriority)).toList();
    if (agenda) {
      dayRows.sort((a, b) => '${a['date']} ${a['time'] ?? ''}'
          .compareTo('${b['date']} ${b['time'] ?? ''}'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.compact)
          Row(
            children: [
              Expanded(
                child: Text(
                  'برنامه هفتگی من',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => AsoudCalendar(
                        company: widget.company,
                        repository: repository,
                        now: widget.now,
                        initialDate: selected,
                        onDateSelected: (value) {
                          if (mounted) {
                            setState(() {
                              selected = value;
                              month = value;
                            });
                          }
                        },
                      ),
                    ),
                  );
                  if (mounted) _load();
                },
                child: const Text('تقویم کامل'),
              ),
            ],
          ),
        Row(
          children: [
            IconButton(
              onPressed: () => _move(-1),
              tooltip: 'بازه قبل',
              icon: const Icon(Icons.chevron_right),
            ),
            Expanded(
              child: TextButton(onPressed: () async {
                final date = await showAsoudJalaliPicker(context, initialDate: selected);
                if (date != null && mounted) _select(date);
              }, child: Text('${j.monthName} ${toPersianDigits(j.year)}',
                  textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
            ),
            TextButton(
              onPressed: today == null ? null : () => _select(today!),
              child: const Text('امروز'),
            ),
            IconButton(
              onPressed: () => _move(1),
              tooltip: 'بازه بعد',
              icon: const Icon(Icons.chevron_left),
            ),
          ],
        ),
        if (!widget.compact)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6))),
              segments: const [
                ButtonSegment(value: 'month', label: Text('ماهانه')),
                ButtonSegment(value: 'week', label: Text('هفتگی')),
                ButtonSegment(value: 'day', label: Text('روزانه')),
                ButtonSegment(value: 'agenda', label: Text('فهرست')),
              ],
              selected: {view},
              onSelectionChanged: (v) {
                setState(() {
                  view = v.first;
                  editing = null;
                });
                _loadView();
              },
            ),
          ),
        if (widget.compact || weekly)
          Text('${formatJalaliIso(calendarDate(weekStart))} تا ${formatJalaliIso(calendarDate(_add(weekStart, 6)))}',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
        if (widget.compact || weekly)
          SizedBox(
              height: 80,
              child: Row(children: [
                for (var i = 0; i < 7; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(child: _day(_add(weekStart, i))),
                ],
              ]))
        else if (!daily && !agenda)
          GridView.count(
            crossAxisCount: 7,
            mainAxisSpacing: 5,
            crossAxisSpacing: 5,
            mainAxisExtent: 64,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < (first.weekday + 1) % 7; i++)
                const SizedBox.shrink(),
              for (var d = first; !d.isAfter(last); d = _add(d, 1)) _day(d),
            ],
          ),
        const SizedBox(height: 10),
        Text(
          formatJalaliLong(selected),
          style: const TextStyle(fontSize: 12, color: AsoudColors.muted),
        ),
        if (loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('در حال دریافت اطلاعات تقویم…',
                style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
          ),
        if (error != null)
          TextButton(
            onPressed: _load,
            child: Text(
              error!,
              style: const TextStyle(color: AsoudColors.danger),
            ),
          ),
        for (final warning in (data['source_warnings'] as List? ?? []))
          Text('$warning',
              style: const TextStyle(fontSize: 12, color: AsoudColors.danger)),
        if (notificationWarning != null)
          Text(notificationWarning!,
              style: const TextStyle(fontSize: 12, color: AsoudColors.danger)),
        if (data['cached'] == true)
          const Text(
            'نمایش اطلاعات ذخیره‌شده روی دستگاه',
            style: TextStyle(fontSize: 11, color: AsoudColors.muted),
          ),
        if (!widget.compact) ...[
          for (final alert in calendarRows(data['alerts']))
            Card(
                child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined,
                  color: _calendarBlue),
              title: Text('${alert['title']}'),
              subtitle: Text(formatJalaliDateTimeIso('${alert['due']}')),
              trailing: IconButton(
                  tooltip: 'خواندم',
                  icon: const Icon(Icons.done),
                  onPressed: busy
                      ? null
                      : () => _perform(
                          () => repository.readAlert('${alert['id']}'))),
            )),
          Text(
            'منطقه زمانی: ${data['timezone'] != null ? formatPersianTimeZone('${data['timezone']}', now: widget.now) : 'هنوز از سرور دریافت نشده'}',
            style: const TextStyle(fontSize: 11),
          ),
          Text(
            data['official_status'] as String? ??
                'اطلاعات تعطیلات رسمی هنوز دریافت نشده است.',
            style: const TextStyle(fontSize: 11, color: AsoudColors.muted),
          ),
          if (calendarMap(data['official_metadata'])['last_reviewed'] != null)
            Text('آخرین تأیید داده‌های این بازه: ${formatJalaliDateTimeIso('${calendarMap(data['official_metadata'])['last_reviewed']}')}',
                style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
          for (final source in (calendarMap(data['official_metadata'])['source_urls'] as List? ?? []))
            Text('منبع: $source', style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
          for (final entry in calendarMap(data['source_status']).entries)
            if (entry.key != '*' && entry.value != 'ok')
              ListTile(contentPadding: EdgeInsets.zero, dense: true,
                leading: Icon(entry.value == 'denied' ? Icons.lock_outline : Icons.info_outline),
                title: Text('${const {
                  'Task': 'وظایف', 'Event': 'جلسات', 'Reminder': 'یادآورها', 'PersonalDay': 'روزهای شخصی',
                  'Organization': 'تعطیلات سازمانی', 'Official': 'تعطیلات رسمی',
                  'Attendance Request': 'مأموریت', 'Travel Request': 'سفر کاری',
                  'Leave Application': 'مرخصی', 'Work Schedule': 'برنامه کاری', 'Hourly Leave': 'مرخصی ساعتی',
                }[entry.key] ?? 'منبع تقویم'}: ${entry.value == 'denied' ? 'دسترسی مجاز نیست' : entry.value == 'unavailable' ? 'در دسترس نیست' : 'اطلاعات کامل و تازه نیست'}'),
                subtitle: calendarMap(data['source_fetched_at'])[entry.key] == null ? null :
                  Text('آخرین دریافت معتبر: ${formatJalaliDateTimeIso('${calendarMap(data['source_fetched_at'])[entry.key]}')}'),
                trailing: IconButton(tooltip: 'دریافت دوباره این منبع', icon: const Icon(Icons.refresh),
                  onPressed: busy || loading || entry.value == 'unavailable' ? null : () => _load(source: entry.key))),
          if (data['fetched_at'] != null)
            Text('${data['coverage_complete'] == true ? 'آخرین دریافت معتبر' : 'آخرین پاسخ سرور (پوشش ناقص)'}: ${formatJalaliDateTimeIso('${data['fetched_at']}')}',
              style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
          if (data['can_import'] == true) TextButton.icon(
            icon: const Icon(Icons.file_upload_outlined), label: const Text('ورود تعطیلات رسمی'),
            onPressed: busy || loading ? null : () => _perform(() async {
              await showDialog<bool>(context: context,
                builder: (_) => OfficialHolidayImport(repository: repository));
            })),
        ],
        if ((data['pending_count'] as num? ?? 0) > 0)
          TextButton.icon(
            onPressed: busy ? null : () => _perform(repository.sync),
            icon: const Icon(Icons.sync),
            label: Text(
              '${toPersianDigits(data['pending_count'])} تغییر روی دستگاه؛ ارسال به سرور',
            ),
          ),
        for (final pending in calendarRows(data['pending_items']))
          if (pending['sync_error'] != null)
            Card(child: ListTile(
              title: Text('${pending['title']}'),
              subtitle: Text('${pending['sync_error']}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (pending['sync_status'] == 'conflict')
                  IconButton(tooltip: 'مقایسه و رفع تعارض', icon: const Icon(Icons.compare_arrows),
                    onPressed: busy ? null : () => _resolve(pending)),
                IconButton(tooltip: 'تلاش مجدد همین مورد', icon: const Icon(Icons.sync),
                  onPressed: busy ? null : () => _perform(() => repository.retry('${pending['id']}'))),
                if (['conflict', 'denied', 'failed'].contains(pending['sync_status']))
                  IconButton(tooltip: 'کنار گذاشتن تغییر محلی',
                      icon: const Icon(Icons.undo), onPressed: busy ? null : () async {
                        final confirmed = await showDialog<bool>(context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('تغییر محلی کنار گذاشته شود؟'),
                            content: const Text('نسخه سرور حفظ می‌شود. تغییر ذخیره‌شده روی این دستگاه حذف خواهد شد.'),
                            actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
                              TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('کنار گذاشتن'))]));
                        if (confirmed == true && mounted) {
                          await _perform(() => repository.discardFailed('${pending['id']}'));
                        }
                      }),
              ]),
            )),
        Row(
          children: [
            Expanded(
              child: Text(
                agenda ? 'برنامه‌های این ماه' : 'برنامه‌های این روز',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFFF0E9FF),
                foregroundColor: const Color(0xFF6841B5),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: busy || data['can_personal'] != true
                  ? null
                  : () => setState(() {
                        editing = 'new';
                        newKind = 'Reminder';
                      }),
              icon: const Icon(Icons.add),
              label: const Text('یادآور'),
            ),
          ],
        ),
        AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: data['can_personal'] == true && editing == 'new' && newKind == 'Reminder'
                ? _editor(null)
                : const SizedBox.shrink()),
        if (!widget.compact)
          Wrap(spacing: 4, children: [
            for (final filter in const {'همه': 'همه', 'Reminder': 'یادآور',
              'Deadline': 'وظیفه', 'Directive': 'دستور مدیر', 'Meeting': 'جلسه', 'Event': 'رویداد',
              'Mission': 'مأموریت', 'Leave': 'مرخصی', 'PersonalDay': 'روز شخصی',
              'Organization': 'تعطیلی سازمانی (نمایشی)', 'Official': 'تعطیلی رسمی (نمایشی)',
              'WorkShift': 'برنامه کاری', 'WorkHoliday': 'تعطیلی کاری', 'HourlyLeave': 'مرخصی ساعتی'}.entries)
              ChoiceChip(label: Text(filter.value), selected: category == filter.key,
                onSelected: (_) => setState(() { category = filter.key; taskStatus = 'all'; taskPriority = 'all'; })),
          ]),
        if (!widget.compact && ['Deadline', 'Directive'].contains(category)) ...[
          TextButton.icon(icon: const Icon(Icons.list_alt), label: const Text('فهرست مستقل وظایف بدون موعد'),
            onPressed: busy || loading ? null : () => showDialog<void>(context: context,
              builder: (_) => _UndatedTasks(repository: repository))),
          Wrap(spacing: 4, children: [
            for (final entry in const {'all': 'همه وضعیت‌ها', 'Open': 'باز', 'overdue': 'معوق',
              'Completed': 'تکمیل‌شده', 'Cancelled': 'لغوشده'}.entries)
              ChoiceChip(label: Text(entry.value), selected: taskStatus == entry.key,
                onSelected: (_) => setState(() => taskStatus = entry.key)),
          ]),
          Wrap(spacing: 4, children: [
            for (final entry in const {'all': 'همه اولویت‌ها', 'Low': 'کم', 'Normal': 'عادی',
              'High': 'زیاد', 'Urgent': 'فوری'}.entries)
              ChoiceChip(label: Text(entry.value), selected: taskPriority == entry.key,
                onSelected: (_) => setState(() => taskPriority = entry.key)),
          ]),
        ],
        if (selected.weekday == DateTime.friday)
          const Text(
            'جمعه · وضعیت کاری تابع تقویم و شیفت پرسنل است',
            style: TextStyle(color: AsoudColors.danger),
          ),
        if (dayRows.isEmpty && !loading && error == null && data['coverage_complete'] != false &&
            (data['source_warnings'] as List? ?? []).isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('موردی برای این روز ثبت نشده است.'),
          ),
        if (editing != null && editing != 'new' && !loading &&
            !dayRows.any((row) => row['id'] == editing))
          const Text('این یادآور در اطلاعات مجاز این روز موجود نیست؛ ممکن است حذف یا جابه‌جا شده باشد.'),
        for (final row in dayRows) ...[
          if (agenda) Text(formatJalaliIso('${row['date']}'),
              style: const TextStyle(fontSize: 12, color: AsoudColors.muted)),
          Card(
            color: const Color(0xFFF5F8FD),
            margin: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: row['kind'] == 'Reminder'
                  ? Checkbox(
                      value: row['done'] == true,
                      onChanged:
                          busy || loading || data['can_personal_write'] != true || row['sync_status'] != null ? null : (v) => _save({...row, 'done': v}),
                    )
                  : Icon(
                      row['kind'] == 'PersonalDay'
                          ? Icons.person_outline
                          : row['deadline'] == true
                              ? Icons.task_alt
                              : Icons.event_outlined,
                      color: _itemColor(row),
                    ),
              onTap: row['kind'] == 'Meeting' ? () => _meeting(row) : row['source_type'] != null && row['source_type'] != 'Task'
                  ? () => _showSource(row)
                  : row['source_type'] == 'Task' && row['source_id'] is String && '${row['source_id']}'.trim().isNotEmpty
                      ? () async {
                          await Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) => row['task_kind'] == 'Directive' && row['directive_id'] is String
                                  ? DirectiveDetailPage(company: widget.company, id: row['directive_id'] as String)
                                  : WorkflowTaskDetailPage(task: '${row['source_id']}')));
                          if (mounted) _load();
                        }
                      : null,
              title: Text(
                '${row['title']}${row['stale'] == true ? ' · اطلاعات قدیمی' : ''}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  decoration:
                      row['done'] == true ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Text(
                row['kind'] == 'WorkHoliday'
                    ? 'تعطیل طبق تقویم واقعی پرسنل'
                    : row['kind'] == 'WorkShift' || row['kind'] == 'HourlyLeave'
                        ? '${row['record_status'] ?? ''}${row['time'] == null || row['time'] == '' ? '' : ' · ${toPersianDigits(row['time'])} — ${toPersianDigits(row['end_time'] ?? '')}'}${row['scheduled_minutes'] is num ? ' · ${toPersianDigits(row['scheduled_minutes'])} دقیقه برنامه' : ''}'
                    : row['kind'] == 'Reminder'
                    ? '${toPersianDigits(row['time'] ?? '')}${row['pending'] == true ? ' · منتظر ارسال' : ''}'
                    : row['kind'] == 'PersonalDay'
                        ? 'روز غیرکاری شخصی · بدون ثبت مرخصی'
                        : row['kind'] == 'Official'
                            ? 'تعطیلی رسمی · نمایشی'
                            : row['kind'] == 'Leave'
                                ? 'مرخصی تأییدشده${row['half_day'] == true ? ' · نیم‌روز' : ''}'
                            : ['Event', 'Meeting', 'Mission']
                                    .contains(row['kind'])
                                ? '${row['kind'] == 'Meeting' ? 'جلسه' : row['kind'] == 'Mission' ? 'مأموریت' : 'رویداد'} · ${row['all_day'] == true ? 'تمام روز' : toPersianDigits('${row['time'] ?? ''} — ${row['end_time'] ?? ''}')} · ${row['stale'] == true ? 'اطلاعات قدیمی' : row['record_status'] ?? (row['done'] == true ? 'تکمیل‌شده' : 'ثبت‌شده')}'
                                : row['deadline'] == true
                                    ? '${row['overdue'] == true ? 'معوق' : row['record_status'] ?? 'مهلت اقدام'} · ${toPersianDigits(row['time'] ?? '')}'
                                    : 'تعطیلی سازمانی · نمایشی',
                style: const TextStyle(
                  color: _calendarBlue,
                  fontSize: 14,
                ),
              ),
              trailing: (['Reminder', 'PersonalDay'].contains(row['kind']) && data['can_personal_write'] != true) || row['source_type'] != null ||
                      row['kind'] == 'Official' ||
                      (row['kind'] == 'Organization' &&
                          data['can_manage'] != true)
                  ? null
                  : IconButton(
                      tooltip: 'ویرایش',
                      onPressed: busy || loading || row['sync_status'] != null
                          ? null
                          : () => setState(() => editing = '${row['id']}'),
                      icon: const Icon(Icons.edit_outlined),
                    ),
            ),
          ),
          AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: editing == row['id']
                  ? _editor(row)
                  : const SizedBox.shrink()),
        ],
        if (!widget.compact) ...[
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(onPressed: busy || loading ? null : () => _load(),
                  icon: const Icon(Icons.refresh), label: const Text('به‌روزرسانی')),
              TextButton.icon(
                onPressed: busy || data['can_personal'] != true
                    ? null
                    : () => setState(() {
                          editing = 'new';
                          newKind = 'PersonalDay';
                        }),
                icon: const Icon(Icons.person_outline),
                label: const Text('روز غیرکاری شخصی'),
              ),
              if (data['can_meeting'] == true)
                TextButton.icon(onPressed: busy || loading ? null : () => _meeting(),
                  icon: const Icon(Icons.groups_outlined), label: const Text('جلسه جدید')),
              if (data['can_manage'] == true)
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                            editing = 'new';
                            newKind = 'Organization';
                          }),
                  icon: const Icon(Icons.event_busy),
                  label: const Text('تعطیلی سازمانی'),
                ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: editing == 'new' && newKind != 'Reminder' && (newKind == 'Organization' ? data['can_manage'] == true : data['can_personal'] == true)
                ? _editor(null)
                : const SizedBox.shrink(),
          ),
          const Text(
            'این تقویم اطلاعات رکوردهای اصلی را تغییر نمی‌دهد. تحویل اعلان گوشی به مجوز و محدودیت‌های سیستم‌عامل وابسته است.',
            style: TextStyle(fontSize: 11, color: AsoudColors.muted),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => CalendarScopeGuard(repository: repository, child: Directionality(
        textDirection: TextDirection.rtl,
        child: widget.compact
            ? Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: Color(0xFFD9E7FC)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _content(),
                ),
              )
            : Scaffold(
                appBar: const AsoudHeader(title: 'تقویم من'),
                body: SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _content(),
                    ],
                  ),
                ),
              ),
      ));
}

class _UndatedTasks extends StatefulWidget {
  const _UndatedTasks({required this.repository});
  final CalendarRepository repository;
  @override
  State<_UndatedTasks> createState() => _UndatedTasksState();
}

class _UndatedTasksState extends State<_UndatedTasks> {
  final rows = <CalendarRow>[];
  int? cursor = 0;
  bool loading = false;
  String status = 'Any';
  String? priority, error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load({bool reset = false}) async {
    if (loading) return;
    setState(() { loading = true; error = null; if (reset) { rows.clear(); cursor = 0; } });
    try {
      final result = await widget.repository.undatedTasks(start: cursor ?? 0, status: status, priority: priority);
      if (mounted) {
        setState(() {
          rows.addAll(calendarRows(result['items']));
          cursor = int.tryParse('${result['next_cursor'] ?? ''}');
        });
      }
    } catch (failure) {
      if (mounted) setState(() => error = failure is ApiException ? failure.message : 'دریافت وظایف بدون موعد انجام نشد.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => CalendarScopeGuard(repository: widget.repository, child: AlertDialog(
    title: const Text('وظایف بدون موعد'),
    content: SizedBox(width: 520, height: 420, child: Column(children: [
      DropdownButtonFormField<String>(initialValue: status, isExpanded: true,
        decoration: const InputDecoration(labelText: 'وضعیت'),
        items: [for (final entry in const {'Any': 'همه', 'Open': 'باز', 'Completed': 'تکمیل‌شده',
          'Rejected': 'ردشده', 'Cancelled': 'لغوشده'}.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value))],
        onChanged: loading ? null : (value) { status = value!; _load(reset: true); }),
      DropdownButtonFormField<String>(initialValue: priority ?? 'all', isExpanded: true,
        decoration: const InputDecoration(labelText: 'اولویت'),
        items: [for (final entry in const {'all': 'همه', 'Low': 'کم', 'Normal': 'عادی', 'High': 'زیاد', 'Urgent': 'فوری'}.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value))],
        onChanged: loading ? null : (value) { priority = value == 'all' ? null : value; _load(reset: true); }),
      if (error != null) Text(error!),
      Expanded(child: ListView.builder(itemCount: rows.length, itemBuilder: (_, index) {
        final row = rows[index];
        final name = row['name'];
        return ListTile(title: Text('${row['task_title'] ?? 'وظیفه'}'),
          subtitle: const Text('بدون موعد تعیین‌شده'),
          onTap: name is! String || name.isEmpty ? null : () async {
            try {
              await widget.repository.notificationScope();
              if (!context.mounted) return;
              await Navigator.push(context, MaterialPageRoute<void>(
                builder: (_) => '${row['directive_kind'] ?? ''}'.isNotEmpty && row['directive_id'] is String
                  ? DirectiveDetailPage(company: widget.repository.company, id: row['directive_id'] as String)
                  : WorkflowTaskDetailPage(task: name)));
            } catch (_) {
              if (mounted) setState(() => error = 'دسترسی به وظیفه تأیید نشد؛ فهرست را دوباره دریافت کنید.');
            }
          });
      })),
      if (loading) const LinearProgressIndicator()
      else if (error != null || cursor != null) TextButton(onPressed: _load,
        child: Text(error == null ? 'دریافت بیشتر' : 'تلاش مجدد'))
      else if (rows.isEmpty) const Text('وظیفه بدون موعد در این فیلتر وجود ندارد.'),
    ])),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن'))],
  ));
}

class CalendarEntryEditor extends StatefulWidget {
  const CalendarEntryEditor({
    required this.date,
    required this.kind,
    required this.busy,
    required this.onSave,
    required this.onCancel,
    this.onDelete,
    this.row,
    this.deviceNotifications = true,
    super.key,
  });
  final DateTime date;
  final String kind;
  final bool busy;
  final CalendarRow? row;
  final bool deviceNotifications;
  final Future<void> Function(CalendarRow) onSave;
  final VoidCallback onCancel;
  final VoidCallback? onDelete;
  @override
  State<CalendarEntryEditor> createState() => _CalendarEntryEditorState();
}

class _CalendarEntryEditorState extends State<CalendarEntryEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(
    text: widget.row?['title'] as String? ?? '',
  );
  late DateTime date =
      DateTime.tryParse('${widget.row?['date']}') ?? widget.date;
  late DateTime end = DateTime.tryParse('${widget.row?['end_date']}') ?? date;
  late int hour =
      int.tryParse('${widget.row?['time'] ?? '09:00'}'.split(':').first) ?? 9;
  late int minute =
      int.tryParse('${widget.row?['time'] ?? '09:00'}'.split(':').last) ?? 0;
  late final id = widget.row?['id'] ?? calendarId();
  String? get dateError {
    final last = widget.kind == 'Reminder' ? date : end;
    if (date.year < 1900 || date.year > 2100 || last.year < 1900 || last.year > 2100) {
      return 'تاریخ انتخاب‌شده خارج از بازه پشتیبانی‌شده است.';
    }
    if (last.isBefore(date)) return 'تاریخ پایان باید پس از شروع باشد.';
    if (DateTime.utc(last.year, last.month, last.day)
        .difference(DateTime.utc(date.year, date.month, date.day)).inDays > 366) {
      return 'بازه نباید بیش از ۳۶۶ روز باشد.';
    }
    return null;
  }
  bool timeOpen = false;
  late bool notificationEnabled = widget.row?['notification_enabled'] == true;
  late int reminderMinutes =
      (widget.row?['reminder_minutes'] as num? ?? 0).toInt();
  late int serverReminderMinutes =
      (widget.row?['server_reminder_minutes'] as num? ?? 0).toInt();
  String? permissionWarning;
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> _date(bool ending) async {
    final value = await showAsoudJalaliPicker(
      context,
      initialDate: ending ? end : date,
    );
    if (value != null && mounted) {
      setState(() {
        if (ending) {
          end = value;
        } else {
          date = value;
          if (end.isBefore(date)) end = date;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        color: _calendarBlue.withValues(alpha: .04),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.kind == 'Reminder'
                      ? 'یادآور شخصی'
                      : widget.kind == 'PersonalDay'
                          ? 'روز غیرکاری شخصی'
                          : 'تعطیلی سازمانی',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(
                    tooltip: 'بستن',
                    onPressed: widget.busy ? null : widget.onCancel,
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: title,
                  enabled: !widget.busy,
                  maxLength: 140,
                  decoration: InputDecoration(
                      labelText: 'عنوان',
                      hintText: widget.kind == 'Reminder'
                          ? 'مثلاً تماس با مشتری'
                          : 'عنوان تعطیلی'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'عنوان را وارد کنید.' : null,
                ),
                OutlinedButton.icon(
                  onPressed: widget.busy ? null : () => _date(false),
                  icon: const Icon(Icons.calendar_month),
                  label: Text('تاریخ: ${formatJalaliIso(calendarDate(date))}'),
                ),
                if (widget.kind != 'Reminder')
                  OutlinedButton(
                    onPressed: widget.busy ? null : () => _date(true),
                    child:
                        Text('تا تاریخ: ${formatJalaliIso(calendarDate(end))}'),
                  ),
                if (widget.kind == 'Reminder') ...[
                  OutlinedButton.icon(
                    onPressed: widget.busy
                        ? null
                        : () => setState(() => timeOpen = !timeOpen),
                    icon: const Icon(Icons.schedule),
                    label: Text(
                      toPersianDigits(
                        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
                      ),
                    ),
                  ),
                  if (timeOpen)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F6FF),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: hour,
                                decoration:
                                    const InputDecoration(labelText: 'ساعت'),
                                items: [
                                  for (var i = 0; i < 24; i++)
                                    DropdownMenuItem(
                                      value: i,
                                      child: Text(
                                        toPersianDigits(
                                            i.toString().padLeft(2, '0')),
                                      ),
                                    ),
                                ],
                                onChanged: widget.busy
                                    ? null
                                    : (v) => setState(() => hour = v!),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 12),
                              child: Text(':', style: TextStyle(fontSize: 24)),
                            ),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: minute,
                                decoration:
                                    const InputDecoration(labelText: 'دقیقه'),
                                items: [
                                  for (final i in ({
                                    for (var n = 0; n < 60; n += 5) n,
                                    minute,
                                  }.toList()
                                    ..sort()))
                                    DropdownMenuItem(
                                      value: i,
                                      child: Text(
                                        toPersianDigits(
                                            i.toString().padLeft(2, '0')),
                                      ),
                                    ),
                                ],
                                onChanged: widget.busy
                                    ? null
                                    : (v) => setState(() => minute = v!),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (timeOpen)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: widget.busy
                            ? null
                            : () => setState(() => timeOpen = false),
                        child: const Text('تأیید ساعت'),
                      ),
                    ),
                ],
                if (widget.kind == 'Reminder' && widget.deviceNotifications && CalendarDeviceNotifications.instance.supported) ...[
                  SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('اعلان روی این گوشی'),
                      value: notificationEnabled,
                      onChanged: widget.busy
                          ? null
                          : (value) async {
                              final allowed = !value ||
                                  await CalendarDeviceNotifications.instance
                                      .requestPermission();
                              if (mounted) {
                                setState(() {
                                  notificationEnabled = value && allowed;
                                  permissionWarning = value && !allowed
                                      ? 'مجوز اعلان داده نشده یا این بستر پشتیبانی نمی‌شود.'
                                      : null;
                                });
                              }
                            }),
                  if (permissionWarning != null)
                    Text(permissionWarning!,
                        style: const TextStyle(color: AsoudColors.danger)),
                  if (notificationEnabled)
                    DropdownButtonFormField<int>(
                        initialValue: reminderMinutes,
                        decoration:
                            const InputDecoration(labelText: 'زمان اعلان'),
                        items: const [
                          DropdownMenuItem(
                              value: 0, child: Text('در زمان یادآور')),
                          DropdownMenuItem(
                              value: 5, child: Text('۵ دقیقه قبل')),
                          DropdownMenuItem(
                              value: 15, child: Text('۱۵ دقیقه قبل')),
                          DropdownMenuItem(
                              value: 30, child: Text('۳۰ دقیقه قبل')),
                          DropdownMenuItem(
                              value: 1440, child: Text('یک روز قبل')),
                        ],
                        onChanged: widget.busy
                            ? null
                            : (v) => setState(() => reminderMinutes = v!)),
                ],
                if (dateError != null)
                  Text(
                    dateError!,
                    style: const TextStyle(color: AsoudColors.danger),
                  ),
                if (widget.kind == 'Reminder') DropdownButtonFormField<int>(
                  initialValue: serverReminderMinutes, isExpanded: true,
                  decoration: const InputDecoration(labelText: 'یادآوری در سامانه پس از همگام‌سازی'),
                  items: [for (final value in [0, 5, 15, 30, 60, 1440]) DropdownMenuItem(
                    value: value, child: Text(value == 0 ? 'فقط هنگام موعد' : '${toPersianDigits(value)} دقیقه پیش از موعد و هنگام موعد',
                      maxLines: 1, overflow: TextOverflow.ellipsis))],
                  onChanged: widget.busy ? null : (value) => setState(() => serverReminderMinutes = value!),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: widget.busy
                          ? null
                          : () {
                              if (!form.currentState!.validate() || dateError != null) {
                                return;
                              }
                              widget.onSave({
                                ...?widget.row,
                                'id': id,
                                'kind': widget.kind,
                                'title': title.text.trim(),
                                'date': calendarDate(date),
                                'end_date': calendarDate(
                                  widget.kind == 'Reminder' ? date : end,
                                ),
                                'time':
                                    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
                                'done': widget.row?['done'] == true,
                                'notification_enabled': notificationEnabled,
                                'reminder_minutes': reminderMinutes,
                                'server_reminder_minutes': serverReminderMinutes,
                              });
                            },
                      child: Text(widget.busy ? 'در حال ذخیره…' : 'ذخیره'),
                    ),
                    TextButton(
                      onPressed: widget.busy ? null : widget.onCancel,
                      child: const Text('انصراف'),
                    ),
                    if (widget.onDelete != null)
                      TextButton(
                        onPressed: widget.busy ? null : widget.onDelete,
                        child: const Text('حذف'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}


class _MeetingEditor extends StatefulWidget {
  const _MeetingEditor({required this.repository, required this.initial, required this.date, required this.canParticipants, this.onOpenRecord});
  final CalendarRepository repository;
  final CalendarRow? initial;
  final DateTime date;
  final bool canParticipants;
  final VoidCallback? onOpenRecord;
  @override
  State<_MeetingEditor> createState() => _MeetingEditorState();
}

class _MeetingEditorState extends State<_MeetingEditor> {
  late final title = TextEditingController(text: '${widget.initial?['title'] ?? ''}');
  late final description = TextEditingController(text: '${widget.initial?['description'] ?? ''}');
  late final location = TextEditingController(text: '${widget.initial?['location'] ?? ''}');
  late DateTime first = DateTime.tryParse('${widget.initial?['date']}') ?? widget.date;
  late DateTime last = DateTime.tryParse('${widget.initial?['end_date']}') ?? first;
  late DateTime until = DateTime.tryParse('${widget.initial?['repeat_till']}') ?? last;
  late String clock = '${widget.initial?['time'] ?? '09:00'}', endClock = '${widget.initial?['end_time'] ?? '10:00'}';
  late String repeat = '${widget.initial?['repeat_on'] ?? ''}';
  late bool allDay = widget.initial?['all_day'] == true;
  late final weekdays = Set<String>.from(widget.initial?['weekdays'] as List? ?? []);
  late final users = {for (final row in calendarRows(widget.initial?['participants'])) '${row['user']}'};
  bool busy = false;
  String? error;
  CalendarRow? pending;
  List<dynamic> get actions => widget.initial?['allowed_actions'] as List? ?? [];
  bool get writable => widget.initial == null || actions.contains('edit');
  bool get locked => busy || pending != null;

  @override
  void dispose() { title.dispose(); description.dispose(); location.dispose(); super.dispose(); }

  Future<void> _date(int field) async {
    final chosen = await showAsoudJalaliPicker(context, initialDate: field == 0 ? first : field == 1 ? last : until);
    if (chosen != null && mounted) {
      setState(() {
        if (field == 0) {
          first = chosen;
        } else if (field == 1) {
          last = chosen;
        } else {
          until = chosen;
        }
      });
    }
  }

  Future<void> _people() async {
    var query = '', cursor = '';
    var rows = <CalendarRow>[];
    var loading = false;
    String? failure;
    await showDialog<void>(context: context, builder: (context) => CalendarScopeGuard(repository: widget.repository, child: StatefulBuilder(builder: (context, update) {
      Future<void> search({bool next = false}) async {
        if (loading) return;
        update(() { loading = true; failure = null; });
        try {
          final result = await widget.repository.meetingPeople(query, cursor: next ? cursor : null);
          if (!context.mounted) return;
          update(() { rows = calendarRows(result['items']); cursor = '${result['next_cursor'] ?? ''}'; });
        } catch (e) { if (context.mounted) update(() => failure = '$e'); }
        finally { if (context.mounted) update(() => loading = false); }
      }
      return AlertDialog(title: const Text('دعوت‌شدگان مجاز دفتر'),
        content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(enabled: !loading, decoration: const InputDecoration(labelText: 'نام پرسنل'), onChanged: (value) => query = value),
          TextButton(onPressed: loading ? null : () => search(), child: const Text('جست‌وجو')),
          if (loading) const LinearProgressIndicator(),
          if (failure != null) Text(failure!),
          for (final row in rows) CheckboxListTile(value: users.contains(row['user']), title: Text('${row['title']}'),
            onChanged: loading ? null : (value) { setState(() { if (value == true) { users.add('${row['user']}'); } else { users.remove('${row['user']}'); } }); update(() {}); }),
          if (cursor.isNotEmpty) TextButton(onPressed: loading ? null : () => search(next: true), child: const Text('صفحه بعد')),
        ]))), actions: [TextButton(onPressed: loading ? null : () => Navigator.pop(context), child: const Text('پایان انتخاب'))]);
    })));
  }

  Future<void> _submit(String action, {String? response}) async {
    if (busy) return;
    pending ??= {'action': action, 'mutation_id': calendarId(),
      if (widget.initial != null) 'id': widget.initial!['id'], if (widget.initial != null) 'version': widget.initial!['version'],
      'title': title.text.trim(), 'description': description.text, 'location': location.text,
      'date': calendarDate(first), 'end_date': calendarDate(last), 'time': clock, 'end_time': endClock,
      'all_day': allDay, 'participants': users.toList(), 'repeat_on': repeat,
      'repeat_till': calendarDate(until), 'weekdays': weekdays.toList(), if (response != null) 'response': response};
    setState(() { busy = true; error = null; });
    try {
      await widget.repository.saveMeeting(pending!);
      if (mounted) { setState(() => pending = null); Navigator.pop(context, true); }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = '$e';
        if (e is ApiException && ![ApiFailureKind.network, ApiFailureKind.timeout, ApiFailureKind.server, ApiFailureKind.protocol].contains(e.kind)) pending = null;
      });
    } finally { if (mounted) setState(() => busy = false); }
  }

  @override
  Widget build(BuildContext context) => PopScope(canPop: !locked, child: AlertDialog(
    title: Text(widget.initial == null ? 'جلسه جدید' : widget.initial!['status'] == 'Cancelled' ? 'جلسه لغوشده' : 'جزئیات جلسه'),
    content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: title, enabled: writable && !locked, maxLength: 140, decoration: const InputDecoration(labelText: 'عنوان جلسه')),
      TextField(controller: description, enabled: writable && !locked, maxLines: 3, decoration: const InputDecoration(labelText: 'شرح جلسه')),
      TextField(controller: location, enabled: writable && !locked, decoration: const InputDecoration(labelText: 'محل یا لینک جلسه')),
      Wrap(spacing: 8, children: [
        TextButton(onPressed: writable && !locked ? () => _date(0) : null, child: Text('شروع ${formatJalaliIso(calendarDate(first))}')),
        TextButton(onPressed: writable && !locked ? () => _date(1) : null, child: Text('پایان ${formatJalaliIso(calendarDate(last))}')),
      ]),
      SwitchListTile(value: allDay, title: const Text('تمام‌روزه'), onChanged: writable && !locked ? (value) => setState(() => allDay = value) : null),
      if (!allDay) ...[
        TextFormField(initialValue: clock, enabled: writable && !locked, decoration: const InputDecoration(labelText: 'ساعت شروع HH:mm'), onChanged: (value) => clock = value),
        TextFormField(initialValue: endClock, enabled: writable && !locked, decoration: const InputDecoration(labelText: 'ساعت پایان HH:mm'), onChanged: (value) => endClock = value),
      ],
      DropdownButtonFormField<String>(initialValue: repeat, isExpanded: true, decoration: const InputDecoration(labelText: 'تکرار بومی جلسه'),
        items: const {'': 'بدون تکرار', 'Daily': 'روزانه', 'Weekly': 'هفتگی', 'Monthly': 'ماهانه', 'Yearly': 'سالانه'}.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value))).toList(),
        onChanged: writable && !locked ? (value) => setState(() => repeat = value ?? '') : null),
      if (repeat.isNotEmpty) TextButton(onPressed: writable && !locked ? () => _date(2) : null, child: Text('تکرار تا ${formatJalaliIso(calendarDate(until))}')),
      if (repeat == 'Weekly') Wrap(children: [for (final entry in const {'saturday': 'شنبه', 'sunday': 'یکشنبه', 'monday': 'دوشنبه', 'tuesday': 'سه‌شنبه', 'wednesday': 'چهارشنبه', 'thursday': 'پنجشنبه', 'friday': 'جمعه'}.entries)
        FilterChip(label: Text(entry.value), selected: weekdays.contains(entry.key), onSelected: writable && !locked ? (selected) => setState(() { if (selected) { weekdays.add(entry.key); } else { weekdays.remove(entry.key); } }) : null)]),
      for (final user in users) InputChip(onDeleted: !locked && ((widget.initial == null && widget.canParticipants) || actions.contains('participants')) ? () => setState(() => users.remove(user)) : null, label: Text('$user · ${calendarRows(widget.initial?['participants']).where((row) => row['user'] == user).map((row) => const {'Yes': 'پذیرفته', 'No': 'ردشده', 'Maybe': 'شاید'}[row['response']] ?? 'بدون پاسخ').firstOrNull ?? 'دعوت جدید'}')),
      if ((widget.initial == null && widget.canParticipants) || actions.contains('participants'))
        TextButton(onPressed: locked ? null : _people, child: const Text('انتخاب دعوت‌شدگان')),
      if (actions.contains('rsvp')) Wrap(children: [for (final entry in const {'Yes': 'پذیرش', 'No': 'رد دعوت', 'Maybe': 'شاید'}.entries)
        TextButton(onPressed: locked ? null : () => _submit('rsvp', response: entry.key), child: Text(entry.value))]),
      if (widget.onOpenRecord != null) TextButton(onPressed: locked ? null : widget.onOpenRecord, child: const Text('مشاهده رکورد اصلی جلسه')),
      if (error != null) Text(error!),
      if (pending != null && !busy) TextButton(onPressed: () => _submit('${pending!['action']}'), child: const Text('تلاش مجدد همان درخواست؛ نتیجه قبلی نامشخص است')),
      if (busy) const LinearProgressIndicator(),
    ]))), actions: [
      TextButton(onPressed: locked ? null : () => Navigator.pop(context), child: const Text('بستن')),
      if (actions.contains('cancel')) TextButton(onPressed: locked ? null : () => _submit('cancel'), child: const Text('لغو جلسه')),
      if (!writable && actions.contains('participants')) FilledButton(onPressed: locked ? null : () => _submit('participants'), child: const Text('ثبت دعوت‌شدگان')),
      if (writable) FilledButton(onPressed: locked ? null : () => _submit(widget.initial == null ? 'create' : 'edit'), child: const Text('ثبت جلسه')),
    ],
  ));
}
