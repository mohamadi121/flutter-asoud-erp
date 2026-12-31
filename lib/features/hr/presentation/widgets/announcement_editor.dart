import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/widgets/asoud_jalali_picker.dart';
import '../../data/personnel_file_repository.dart';

Future<void> showAnnouncementEditor(BuildContext context, PersonnelFileRepository repository,
    Map<String, dynamic> capabilities, {String? name}) => showModalBottomSheet<void>(
  context: context, isScrollControlled: true, showDragHandle: true,
  builder: (_) => _Editor(repository: repository, capabilities: capabilities, name: name));

class _Editor extends StatefulWidget {
  const _Editor({required this.repository, required this.capabilities, this.name});
  final PersonnelFileRepository repository;
  final Map<String, dynamic> capabilities;
  final String? name;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final _title = TextEditingController(), _content = TextEditingController();
  Map<String, dynamic> _values = {'status': 'Draft', 'scope': 'Company', 'important': false};
  final _labels = <String, String>{};
  StreamSubscription<bool>? _session;
  bool _busy = false, _invalid = false;
  String? _error, _revision;
  bool get _publish => widget.capabilities['can_publish'] == true;

  @override
  void initState() {
    super.initState();
    _session = (widget.repository.client is FrappeClient
        ? (widget.repository.client as FrappeClient).accessChanges
        : widget.repository.client.authenticationChanges).listen((_) {
      if (mounted) setState(() { _invalid = true; _values = {}; _title.clear(); _content.clear(); });
    });
    _values['company'] = widget.capabilities['company'];
    if (widget.name != null) _load();
  }

  Future<void> _load() async {
    setState(() { _busy = true; _error = null; });
    try {
      final row = await widget.repository.announcementCall('get_announcement', {'name': widget.name, 'management': 1});
      if (!mounted || _invalid) return;
      _values = row;
      _revision = row['revision'] as String;
      _title.text = '${row['title'] ?? ''}';
      _content.text = '${row['content'] ?? ''}';
    } catch (error) {
      if (mounted) _error = failureMessage(error);
    } finally { if (mounted) setState(() { _busy = false; }); }
  }

  Future<void> _save() async {
    if (_busy || _invalid || (widget.name != null && _revision == null)) return;
    setState(() { _busy = true; _error = null; });
    final payload = <String, dynamic>{'title': _title.text.trim(), 'content': _content.text.trim(),
      for (final key in ['scope', 'company', 'department', 'roles', 'users', 'starts_on', 'expire_on', 'status'])
        if (_values.containsKey(key)) key: _values[key],
      'important': _values['important'] == true || _values['important'] == 1 ? 1 : 0};
    try {
      await widget.repository.announcementCall(widget.name == null ? 'create_announcement' : 'update_announcement',
        widget.name == null ? payload : {'name': widget.name, 'revision': _revision, 'payload': payload});
      if (mounted && !_invalid) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() {
        _error = failureMessage(error);
        if (failureIsForbidden(error)) { _invalid = true; _values = {}; _title.clear(); _content.clear(); }
      });
    } finally { if (mounted) setState(() { _busy = false; }); }
  }

  Future<void> _date(String key, String title) async {
    final date = await showAsoudJalaliPicker(context, title: title,
      initialDate: DateTime.tryParse('${_values[key] ?? ''}'));
    if (date == null || !mounted || _invalid) return;
    var result = date;
    if (key == 'starts_on') {
      final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(
        DateTime.tryParse('${_values[key] ?? ''}') ?? DateTime.now()));
      if (time == null || !mounted || _invalid) return;
      result = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    }
    setState(() { _values[key] = key == 'starts_on' ? result.toIso8601String() : result.toIso8601String().substring(0, 10); });
  }

  Future<void> _audience(String key, String title) async {
    final selected = key == 'department' ? <String>{if (_values[key] != null && _values[key] != '') '${_values[key]}'}
        : Set<String>.from((_values[key] as List?) ?? const []);
    final result = await showModalBottomSheet<Map<String, String>>(context: context,
      isScrollControlled: true, showDragHandle: true,
      builder: (_) => _Audience(repository: widget.repository, kind: key, title: title, selected: selected, scope: "${_values['scope'] ?? 'Company'}"));
    if (result == null || !mounted || _invalid) return;
    setState(() {
      _labels.addAll(result);
      _values[key] = key == 'department' ? (result.isEmpty ? null : result.keys.first) : result.keys.toList();
    });
  }

  @override
  void dispose() { _session?.cancel(); _title.dispose(); _content.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.viewInsetsOf(context).bottom + 24),
    child: _invalid ? const Text('نشست تغییر کرده است؛ فرم را دوباره باز کنید.') : Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.name == null ? 'ایجاد اطلاعیه' : 'ویرایش اطلاعیه', style: Theme.of(context).textTheme.titleLarge),
      if (_busy) const LinearProgressIndicator(),
      if (_error != null) Text(_error!),
      if (_values['delivery_failed'] == true) const Text('ارسال اعلان پس از چند تلاش متوقف شده است؛ پس از رفع خطا، اطلاعیه را به پیش‌نویس برگردانید و دوباره منتشر کنید.'),
      if (_values['scope'] != 'Global') Text('دفتر: ${widget.capabilities['company'] ?? ''}'),
      if (widget.name != null && _revision == null) TextButton(onPressed: _busy ? null : _load, child: const Text('دریافت نسخهٔ جدید')),
      TextField(controller: _title, enabled: !_busy, decoration: const InputDecoration(labelText: 'عنوان')),
      TextField(controller: _content, enabled: !_busy, minLines: 3, maxLines: 8, decoration: const InputDecoration(labelText: 'متن اطلاعیه')),
      if (widget.capabilities['can_global'] == true) DropdownButtonFormField<String>(
        value: '${_values['scope'] ?? 'Company'}', decoration: const InputDecoration(labelText: 'محدودهٔ انتشار'),
        items: const [DropdownMenuItem(value: 'Company', child: Text('دفتر انتخاب‌شده')),
          DropdownMenuItem(value: 'Global', child: Text('سراسری'))], onChanged: _busy ? null : (value) => setState(() {
            _values['scope'] = value; _values['department'] = null;
            _values['company'] = value == 'Company' ? widget.capabilities['company'] : null;
            if (value == 'Company') _values['users'] = <String>[];
          })),
      DropdownButtonFormField<String>(value: '${_values['status'] ?? 'Draft'}',
        decoration: const InputDecoration(labelText: 'وضعیت انتشار'),
        items: [const DropdownMenuItem(value: 'Draft', child: Text('پیش‌نویس')),
          if (_publish || _values['status'] == 'Published') const DropdownMenuItem(value: 'Published', child: Text('منتشرشده')),
          const DropdownMenuItem(value: 'Cancelled', child: Text('لغوشده'))],
        onChanged: _busy ? null : (value) => setState(() { _values['status'] = value; })),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('اطلاعیه مهم'),
        value: _values['important'] == true || _values['important'] == 1,
        onChanged: _busy ? null : (value) => setState(() { _values['important'] = value; })),
      for (final entry in {'starts_on': 'شروع انتشار', 'expire_on': 'پایان نمایش'}.entries)
        ListTile(contentPadding: EdgeInsets.zero, title: Text(entry.value),
          subtitle: Text('${_values[entry.key] ?? ''}'.isEmpty ? 'تعیین نشده' : entry.key == 'starts_on'
            ? formatJalaliDateTime(DateTime.parse('${_values[entry.key]}')) : formatJalaliIso('${_values[entry.key]}')),
          onTap: _busy ? null : () => _date(entry.key, entry.value),
          trailing: IconButton(onPressed: _busy ? null : () => setState(() { _values[entry.key] = null; }),
            tooltip: 'پاک کردن تاریخ', icon: const Icon(Icons.clear))),
      for (final entry in {'department': 'واحد سازمانی', 'roles': 'نقش‌های مخاطب', 'users': 'کاربران منتخب'}.entries)
        if (entry.key != 'department' || _values['scope'] != 'Global') ListTile(contentPadding: EdgeInsets.zero,
          title: Text(entry.value), subtitle: Text(entry.key == 'department'
            ? (_labels[_values[entry.key]] ?? (_values[entry.key] == null || _values[entry.key] == '' ? 'همهٔ واحدها' : 'واحد منتخب'))
            : 'انتخاب‌شده: ${toPersianDigits((_values[entry.key] as List?)?.length ?? 0)}'),
          trailing: const Icon(Icons.people_outline), onTap: _busy ? null : () => _audience(entry.key, entry.value)),
      const Text('در صورت انتخاب چند گروه، اعضای هر یک از گروه‌ها مخاطب هستند. بدون انتخاب، همهٔ کاربران مجاز مخاطب‌اند.'),
      FilledButton(onPressed: _busy || (widget.name != null && _revision == null) ? null : _save, child: const Text('ذخیره')),
    ]));
}

class _Audience extends StatefulWidget {
  const _Audience({required this.repository, required this.kind, required this.title, required this.selected, required this.scope});
  final PersonnelFileRepository repository;
  final String kind, title, scope;
  final Set<String> selected;
  @override
  State<_Audience> createState() => _AudienceState();
}

class _AudienceState extends State<_Audience> {
  final _search = TextEditingController();
  late final _selected = {for (final id in widget.selected) id: 'مخاطب منتخب'};
  List<Map> _rows = [];
  String? _error;
  bool _busy = false;
  bool _invalid = false;
  StreamSubscription<bool>? _session;
  int _start = 0;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    final client = widget.repository.client;
    _session = (client is FrappeClient ? client.accessChanges : client.authenticationChanges).listen((_) {
      if (mounted) setState(() { ++_generation; _invalid = true; _rows = []; _selected.clear(); });
    });
    _load();
  }
  Future<void> _load() async {
    if (_invalid) return;
    final generation = ++_generation;
    setState(() { _busy = true; _error = null; _rows = []; });
    try {
      final result = await widget.repository.announcementManagement(search: _search.text, optionStart: _start, audienceScope: widget.scope);
      if (mounted && generation == _generation) {
        _rows = ((result['options'] as Map?)?[widget.kind] as List? ?? const []).whereType<Map>().toList();
      }
    } catch (error) { if (mounted && generation == _generation) _error = failureMessage(error); }
    finally { if (mounted && generation == _generation) setState(() { _busy = false; }); }
  }
  @override
  void dispose() { _session?.cancel(); _search.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => _invalid ? const Padding(padding: EdgeInsets.all(24),
    child: Text('نشست تغییر کرده است؛ فهرست را دوباره باز کنید.')) : SizedBox(height: MediaQuery.sizeOf(context).height * .75,
    child: Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.viewInsetsOf(context).bottom),
      child: Column(children: [Text(widget.title), TextField(controller: _search,
        decoration: const InputDecoration(labelText: 'جست‌وجو'), onSubmitted: (_) { _start = 0; _load(); }),
        if (_busy) const LinearProgressIndicator(), if (_error != null) Text(_error!),
        Expanded(child: ListView(children: [for (final row in _rows) CheckboxListTile(
          title: Text(widget.kind == 'roles' ? persianRoleLabel('${row['label']}') : '${row['label'] ?? 'مخاطب'}'),
          value: _selected.containsKey(row['name']), onChanged: _busy ? null : (value) => setState(() {
            if (value == true) {
              if (widget.kind == 'department') _selected.clear();
              _selected['${row['name']}'] = '${row['label']}';
            } else { _selected.remove(row['name']); }
          }))])),
        Wrap(children: [TextButton(onPressed: _busy || _start == 0 ? null : () { _start -= 50; _load(); }, child: const Text('قبلی')),
          TextButton(onPressed: _busy || _rows.length < 50 ? null : () { _start += 50; _load(); }, child: const Text('بعدی')),
          TextButton(onPressed: _busy ? null : () => setState(_selected.clear), child: const Text('پاک کردن انتخاب‌ها')),
          FilledButton(onPressed: _busy ? null : () => Navigator.pop(context, _selected), child: const Text('تأیید'))]),
      ])));
}
