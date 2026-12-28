import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/network/asoud_api_response.dart';
import '../../../../core/utils/failure_message.dart';
import '../../data/personnel_compensation_repository.dart';

class SalaryStructureSettingsPage extends StatefulWidget {
  const SalaryStructureSettingsPage({required this.company, required this.client, super.key});
  final String company;
  final FrappeApiClient client;
  @override
  State<SalaryStructureSettingsPage> createState() => _SalaryStructureSettingsPageState();
}

class _SalaryStructureSettingsPageState extends State<SalaryStructureSettingsPage> {
  late Future<Map> _options = _load();
  late final StreamSubscription<bool> _session;
  bool _creating = false;
  String _kind = 'structure', _search = '', _state = '';
  int _start = 0;
  PersonnelCompensationRepository get repository => PersonnelCompensationRepository(widget.client);

  @override
  void initState() {
    super.initState();
    _session = widget.client.authenticationChanges.listen((_) {
      if (mounted) setState(() { _options = _load(); });
    });
  }

  @override
  void dispose() {
    _session.cancel();
    super.dispose();
  }

  Future<Map> _load() async {
    final client = widget.client;
    final scope = client is FrappeClient ? client.queueContext : null;
    final data = await client.callAsoudMethod('asoud_erp.api.v1.payroll.payroll_options',
      data: {'company': widget.company});
    if (client is FrappeClient && client.queueContext != scope) throw FrappeClient.queueContextChanged;
    if (data is! Map) throw const FormatException('salary structure options');
    final allowed = data[_kind == 'structure' ? 'can_read_structures' : 'can_read_components'] == true;
    final records = allowed ? await repository.settings(widget.company,
      kind: _kind, search: _search, state: _state, start: _start) : null;
    return {...data, 'settings': records};
  }

  void reload() { if (mounted) setState(() { _options = _load(); }); }

  Future<void> _editor([Map? row]) async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final response = row == null ? null : await repository.settings(widget.company,
        kind: _kind, name: row['name'] as String);
      if (!mounted) return;
      final detail = response?['record'] as Map? ?? {};
      final saved = await showDialog<bool>(context: context, builder: (context) => _SalarySetupEditor(
        company: widget.company, kind: _kind, repository: repository, record: detail));
      if (saved == true) reload();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _usePreset(Map preset) async {
    final client = widget.client;
    if (_creating || !client.isAuthenticated) return;
    final scope = client is FrappeClient ? client.queueContext : null;
    final presetId = preset['id'];
    if (presetId is! String || presetId.isEmpty) return;
    String title = '';
    final selected = await showDialog<String>(context: context, builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(preset['label']?.toString() ?? 'الگوی ساختار حقوق'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(maxLength: 120, decoration: const InputDecoration(labelText: 'نام ساختار حقوق'),
            onChanged: (value) => update(() { title = value.trim(); })),
          const Text('اقلام الگو'),
          for (final item in (preset['components'] as List? ?? const []).whereType<Map>())
            Text(item['label']?.toString() ?? ''),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(onPressed: title.isEmpty ? null : () => Navigator.pop(context, title),
            child: const Text('ایجاد پیش‌نویس')),
        ],
      ),
    ));
    if (!mounted || selected == null) return;
    setState(() { _creating = true; });
    try {
      if (!client.isAuthenticated ||
          (client is FrappeClient && client.queueContext != scope)) {
        throw FrappeClient.queueContextChanged;
      }
      final response = await client.callMethod('asoud_erp.api.v1.payroll.create_salary_setup_draft',
        data: {'company': widget.company, 'title': selected, 'preset': presetId});
      if (client is FrappeClient && client.queueContext != scope) throw FrappeClient.queueContextChanged;
      final data = AsoudApiResponse<Map<String, dynamic>>.fromFrappe(
        response, (value) => Map<String, dynamic>.from(value as Map),
      ).data;
      if (data['company'] != widget.company || data['docstatus'] != 0 || data['name'] is! String) {
        throw const FormatException('salary structure draft');
      }
      if (mounted) setState(() { _options = _load(); });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
    } finally {
      if (mounted) setState(() { _creating = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تنظیمات حقوق و مزایا')),
    body: SafeArea(child: FutureBuilder<Map>(future: _options, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) {
        return Center(child: TextButton(onPressed: reload,
          child: Text('${failureMessage(snapshot.error!)} · تلاش دوباره')));
      }
      final options = snapshot.data ?? {};
      final settings = options['settings'] as Map?;
      final permissions = settings?['permissions'] as Map? ?? {};
      final rows = (settings?['rows'] as List? ?? const []).whereType<Map>();
      return ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, children: [
          for (final entry in {'structure': 'ساختارهای حقوق', 'component': 'اقلام مشترک حقوق'}.entries)
            ChoiceChip(label: Text(entry.value), selected: _kind == entry.key, onSelected: _creating ? null : (_) {
              _kind = entry.key; _state = ''; _start = 0; reload();
            }),
        ]),
        TextField(decoration: const InputDecoration(labelText: 'جست‌وجو', suffixIcon: Icon(Icons.search)),
          onSubmitted: (value) { _search = value; _start = 0; reload(); }),
        DropdownButtonFormField<String>(initialValue: _state,
          decoration: const InputDecoration(labelText: 'وضعیت'),
          items: [for (final entry in {'': 'همه', if (_kind == 'structure') ...{
            'draft': 'پیش‌نویس', 'submitted': 'تأییدشده'}, 'active': 'فعال', 'inactive': 'غیرفعال'}.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value))],
          onChanged: _creating ? null : (value) { _state = value ?? ''; _start = 0; reload(); }),
        if (_kind == 'component') const Text('اقلام حقوق بین شرکت‌ها مشترک‌اند؛ مدیریت آن‌ها مجوز مستقل دارد.'),
        if (_kind == 'structure' && options['can_create_salary_preset'] == true)
          for (final preset in (options['salary_presets'] as List? ?? const []).whereType<Map>())
            OutlinedButton.icon(onPressed: _creating ? null : () => _usePreset(preset),
              icon: const Icon(Icons.library_add_outlined), label: Text(preset['label']?.toString() ?? 'الگوی حقوق')),
        if (permissions['create'] == true)
          FilledButton.icon(onPressed: _creating ? null : () => _editor(), icon: const Icon(Icons.add),
            label: Text(_kind == 'structure' ? 'ساختار جدید' : 'قلم جدید')),
        if (_creating) const LinearProgressIndicator(),
        if (settings == null) const Text('مجوز مشاهدهٔ این بخش را ندارید.')
        else if (rows.isEmpty) const Text('موردی با این جست‌وجو و وضعیت یافت نشد.'),
        for (final row in rows) ListTile(title: Text(row['name']?.toString() ?? ''),
          subtitle: Text(_kind == 'component'
            ? '${row['type'] == 'Deduction' ? 'کسور' : 'دریافتی'} · ${row['disabled'] == 1 ? 'غیرفعال' : 'فعال'}'
            : '${row['docstatus'] == 0 ? 'پیش‌نویس' : row['docstatus'] == 1 ? 'تأییدشده' : 'لغوشده'} · ${row['is_active'] == 'Yes' ? 'فعال' : 'غیرفعال'} · ${row['currency'] ?? ''}'),
          trailing: const Icon(Icons.chevron_left), onTap: _creating ? null : () => _editor(row)),
        Wrap(children: [
          if (_start > 0) TextButton(onPressed: () { _start = (_start >= 50 ? _start - 50 : 0); reload(); }, child: const Text('قبلی')),
          if (settings?['next_start'] case final int next)
            TextButton(onPressed: () { _start = next; reload(); }, child: const Text('بعدی')),
        ]),
      ]);
    })),
  );
}

class _SalarySetupEditor extends StatefulWidget {
  const _SalarySetupEditor({required this.company, required this.kind, required this.repository, required this.record});
  final String company, kind;
  final PersonnelCompensationRepository repository;
  final Map record;
  @override
  State<_SalarySetupEditor> createState() => _SalarySetupEditorState();
}

class _SalarySetupEditorState extends State<_SalarySetupEditor> {
  final title = TextEditingController(), abbreviation = TextEditingController(), description = TextEditingController();
  final reason = TextEditingController();
  final amounts = <String, TextEditingController>{};
  String type = 'Earning';
  Object? failure;
  bool saving = false;
  StreamSubscription<bool>? session;
  bool get isNew => widget.record['name'] == null;
  Map get permissions => widget.record['permissions'] as Map? ?? {};
  bool get editable => isNew || (widget.record['docstatus'] == 0 && permissions['write'] == true);

  @override
  void initState() {
    super.initState();
    session = widget.repository.client.authenticationChanges.listen((_) {
      if (mounted) Navigator.pop(context);
    });
    title.text = widget.record['name']?.toString() ?? '';
    abbreviation.text = widget.record['salary_component_abbr']?.toString() ?? '';
    description.text = widget.record['description']?.toString() ?? '';
    type = widget.record['type']?.toString() ?? 'Earning';
    for (final row in (widget.record['components'] as List? ?? const []).whereType<Map>()) {
      if (row['variable'] != true) amounts[row['salary_component'] as String] = TextEditingController(text: row['amount']?.toString() ?? '');
    }
  }

  @override
  void dispose() {
    session?.cancel();
    for (final controller in [title, abbreviation, description, reason, ...amounts.values]) { controller.dispose(); }
    super.dispose();
  }

  Future<void> save([String? action]) async {
    if (saving) return;
    setState(() { saving = true; failure = null; });
    try {
      if (action != null) {
        await widget.repository.changeState(widget.company, widget.kind, widget.record, action, reason.text);
      } else {
        await widget.repository.saveSettings(widget.company, widget.kind, {
          if (isNew) 'title': title.text.trim(),
          if (widget.kind == 'component') ...{'type': type, 'salary_component_abbr': abbreviation.text.trim(), 'description': description.text}
          else 'components': [for (final entry in amounts.entries)
            if (entry.value.text.trim().isNotEmpty) {'salary_component': entry.key,
              'amount': entry.value.text.trim().replaceAll(',', '').replaceAll('٬', '')}],
        }, name: widget.record['name'] as String?, revision: widget.record['revision'] as String?);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() { failure = error; saving = false; });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(canPop: !saving, child: AlertDialog(
    title: Text(widget.kind == 'structure' ? 'ساختار حقوق' : 'قلم حقوق'), scrollable: true,
    content: SizedBox(width: 440, child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: title, enabled: isNew && !saving, decoration: const InputDecoration(labelText: 'نام')),
      if (widget.kind == 'component') ...[
        TextField(controller: abbreviation, enabled: isNew && !saving, decoration: const InputDecoration(labelText: 'اختصار')),
        DropdownButtonFormField<String>(initialValue: type, items: const [
          DropdownMenuItem(value: 'Earning', child: Text('دریافتی')), DropdownMenuItem(value: 'Deduction', child: Text('کسور'))],
          onChanged: isNew && !saving ? (value) => setState(() => type = value!) : null),
        TextField(controller: description, enabled: editable && !saving, decoration: const InputDecoration(labelText: 'توضیح')),
      ] else ...[
        if (widget.record['currency'] != null) Text('ارز: ${widget.record['currency']}'),
        for (final entry in amounts.entries) TextField(controller: entry.value, enabled: editable && !saving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: entry.key)),
        for (final row in (widget.record['components'] as List? ?? const []).whereType<Map>())
          if (row['variable'] == true) Text('${row['salary_component']} · مبلغ وابسته به فرمول'),
        if (editable) TextButton(onPressed: saving ? null : () async {
          final component = await pickSalaryComponent(context, widget.repository, widget.company);
          if (mounted && component != null && !amounts.containsKey(component['name'])) {
            setState(() => amounts[component['name'] as String] = TextEditingController());
          }
        }, child: const Text('افزودن قلم اختیاری')),
      ],
      if (!isNew) TextField(controller: reason, maxLength: 500, decoration: const InputDecoration(labelText: 'دلیل تأیید یا تغییر وضعیت')),
      if (failure != null) Text(failureMessage(failure!)),
    ])),
    actions: [
      TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('بستن')),
      if (editable) FilledButton(onPressed: saving ? null : () => save(), child: const Text('ذخیره')),
      if (!isNew && widget.kind == 'structure' && widget.record['docstatus'] == 0 && permissions['submit'] == true)
        TextButton(onPressed: saving ? null : () => save('submit'), child: const Text('تأیید')),
      if (!isNew && widget.record['docstatus'] != 2 && permissions['write'] == true)
        TextButton(onPressed: saving ? null : () => save(widget.record['is_active'] == 'No' || widget.record['disabled'] == 1 ? 'enable' : 'disable'),
          child: Text(widget.record['is_active'] == 'No' || widget.record['disabled'] == 1 ? 'فعال‌سازی' : 'غیرفعال‌سازی')),
    ],
  ));
}

Future<Map?> pickSalaryComponent(BuildContext context, PersonnelCompensationRepository repository, String company) {
  String search = '';
  int start = 0;
  Future<Map<String, dynamic>> pending = repository.settings(company, kind: 'component', state: 'active');
  return showDialog<Map>(context: context, builder: (context) => StatefulBuilder(builder: (context, update) => AlertDialog(
    title: const Text('انتخاب قلم حقوق'), scrollable: true,
    content: SizedBox(width: 400, child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(decoration: const InputDecoration(labelText: 'جست‌وجو'), onSubmitted: (value) => update(() {
        search = value; start = 0; pending = repository.settings(company, kind: 'component', state: 'active', search: search);
      })),
      FutureBuilder<Map<String, dynamic>>(future: pending, builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
        if (snapshot.hasError) return Text(failureMessage(snapshot.error!));
        final data = snapshot.data ?? {};
        return Column(mainAxisSize: MainAxisSize.min, children: [
          for (final row in (data['rows'] as List? ?? const []).whereType<Map>())
            ListTile(title: Text(row['name'] as String), subtitle: Text(row['type'] == 'Deduction' ? 'کسور' : 'دریافتی'),
              onTap: () => Navigator.pop(context, row)),
          Wrap(children: [
            if (start > 0) TextButton(onPressed: () => update(() {
              start = (start >= 50 ? start - 50 : 0); pending = repository.settings(company, kind: 'component', state: 'active', search: search, start: start);
            }), child: const Text('قبلی')),
            if (data['next_start'] case final int next) TextButton(onPressed: () => update(() {
              start = next; pending = repository.settings(company, kind: 'component', state: 'active', search: search, start: start);
            }), child: const Text('بعدی')),
          ]),
        ]);
      }),
    ])),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف'))],
  )));
}
