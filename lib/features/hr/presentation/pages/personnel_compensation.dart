part of 'personnel_page.dart';

class _CompensationRecords extends StatefulWidget {
  const _CompensationRecords({
    required this.repository, required this.company, required this.employee, this.historyEntries = const [], super.key,
  });

  final PersonnelCompensationRepository repository;
  final String company, employee;
  final List<Widget> historyEntries;

  @override
  State<_CompensationRecords> createState() => _CompensationRecordsState();
}

class _CompensationRecordsState extends State<_CompensationRecords> with WidgetsBindingObserver {
  Map<String, dynamic>? data;
  List<Map<String, dynamic>> records = [];
  Object? failure;
  bool loading = false;
  int generation = 0;
  String search = '';
  late final StreamSubscription<bool> session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    session = widget.repository.client.authenticationChanges.listen((_) => invalidate());
    load();
  }

  void invalidate() {
    generation++;
    if (!mounted) return;
    setState(() { data = null; records = []; loading = false; failure = null; });
    if (widget.repository.client.isAuthenticated) load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) { invalidate(); }
    else if (mounted) {
      generation++;
      setState(() { data = null; records = []; loading = false; });
    }
  }

  @override
  void dispose() {
    generation++;
    session.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> transition(Map<String, dynamic> row, String kind, String action) async {
    String reason = '';
    final answer = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('دلیل تغییر وضعیت'),
      content: TextField(maxLength: 500, onChanged: (value) => reason = value),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(context, reason), child: const Text('ثبت'))],
    ));
    if (answer == null || !mounted || loading) return;
    setState(() => loading = true);
    try {
      await widget.repository.changeState(widget.company, kind, row, action, answer, employee: widget.employee);
      if (mounted) { setState(() => loading = false); await load(); }
    } catch (error) {
      if (mounted) setState(() { loading = false; failure = error; });
    }
  }

  List<Map<String, dynamic>> rows(Object? value) => (value is List ? value : const [])
      .whereType<Map>().map(Map<String, dynamic>.from).toList(growable: false);

  Future<void> load({int start = 0}) async {
    if (loading) return;
    final request = ++generation;
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      final result = await widget.repository.list(widget.company, widget.employee, start: start, search: search);
      if (!mounted || request != generation) return;
      setState(() {
        data = result;
        records = [if (start != 0) ...records, ...rows(result['records'])];
      });
    } catch (error) {
      if (mounted && request == generation) setState(() { failure = error; data = null; records = []; });
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  Future<void> loadHistory(int start) async {
    if (loading) return;
    final request = ++generation;
    setState(() { loading = true; failure = null; });
    try {
      final result = await widget.repository.list(widget.company, widget.employee, historyStart: start);
      if (!mounted || request != generation) return;
      setState(() {
        final previous = data ?? {};
        data = {...previous,
          'fixed_history': [...rows(previous['fixed_history']), ...rows(result['fixed_history'])],
          'fixed_history_next_start': result['fixed_history_next_start'],
        };
      });
    } catch (error) {
      if (mounted && request == generation) setState(() { data = null; records = []; failure = error; });
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  Future<void> edit([Map<String, dynamic>? row, bool fixed = false]) async {
    final snapshot = data;
    if (snapshot == null || loading) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _CompensationDraft(
        repository: widget.repository, company: widget.company,
        employee: widget.employee, row: row, fixed: fixed,
        initialFixed: {if (snapshot['assignment'] is Map) ...Map<String, dynamic>.from(snapshot['assignment'] as Map), 'components': snapshot['structure_components']},
        components: rows(snapshot['components']),
        references: rows(snapshot['references']),
        currency: '${row?['currency'] ?? snapshot['currency'] ?? ''}',
      ),
    );
    if (saved == true && mounted) await load();
  }

  String _amount(Map<String, dynamic> row) {
    final value = row['amount'];
    if (value == null) return row['variable'] == true ? 'متغیر طبق ساختار حقوق' : 'ثبت نشده';
    return '${toPersianDigits('$value')} ${capText(row['currency'])}';
  }

  Widget _record(Map<String, dynamic> row) {
    final status = switch (row['docstatus']) {
      1 when row['disabled'] == 1 => 'غیرفعال',
      1 => 'تأییدشده',
      2 => 'لغوشده',
      _ => 'پیش‌نویس',
    };
    final dates = row['is_recurring'] == 1 || row['is_recurring'] == true
        ? '${capDate(row['from_date'])} تا ${capDate(row['to_date'])}'
        : capDate(row['payroll_date']);
    final reference = row['reference'];
    final history = rows(row['history']);
    final versions = rows(row['change_history']);
    return Card(
      child: ListTile(
        title: Text(capText(row['salary_component'])),
        subtitle: Text([
          if (row['type'] == 'Deduction') 'کسور' else 'دریافتی',
          _amount(row), dates, status, row['is_recurring'] == 1 || row['is_recurring'] == true ? 'تکرارشونده' : 'یک‌باره',
          if (reference is Map) capText(reference['label']),
        ].join(' · ')),
        trailing: Wrap(children: [
          if (row['permissions'] is Map) PopupMenuButton<String>(
            enabled: !loading,
            onSelected: (action) => transition(row, 'additional', action),
            itemBuilder: (_) => [
              if (row['docstatus'] == 0 && (row['permissions'] as Map)['submit'] == true)
                const PopupMenuItem(value: 'submit', child: Text('تأیید')),
              if (row['docstatus'] == 1 && (row['permissions'] as Map)['cancel'] == true)
                const PopupMenuItem(value: 'cancel', child: Text('لغو')),
              if (row['docstatus'] == 1 && (row['is_recurring'] == 1 || row['is_recurring'] == true) && (row['permissions'] as Map)['write'] == true)
                PopupMenuItem(value: row['disabled'] == 1 ? 'enable' : 'disable', child: Text(row['disabled'] == 1 ? 'فعال‌سازی' : 'غیرفعال‌سازی')),
            ]),
          if (history.isNotEmpty || versions.isNotEmpty)
            IconButton(
              tooltip: 'فعالیت اخیر ثبت در آسود', icon: const Icon(Icons.history),
              onPressed: () => showDialog<void>(context: context,
                builder: (context) => AlertDialog(
                  title: const Text('فعالیت اخیر ثبت در آسود'),
                  content: SizedBox(width: 360, child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final event in versions) ListTile(
                        title: Text(capText(event['reason']?.toString())),
                        subtitle: Text([
                          capText(event['by']?.toString()),
                          toPersianDigits(capText(event['at']?.toString())),
                          for (final change in (event['changes'] as List? ?? const []).whereType<List>())
                            if (change.length == 3 && change[0] == 'amount')
                              'مبلغ قبلی: ${toPersianDigits(change[1]?.toString() ?? capEmpty)}، مبلغ جدید: ${toPersianDigits(change[2]?.toString() ?? capEmpty)}',
                        ].join('\n')),
                      ),
                      for (final event in history) ListTile(
                      title: Text(capText(event['by'])),
                      subtitle: Text(toPersianDigits(capText(event['at']))),
                    )],
                  )),
                )),
            ),
          if (row['can_edit'] == true)
            IconButton(
                tooltip: 'ویرایش پیش‌نویس', onPressed: loading ? null : () => edit(row),
                icon: const Icon(Icons.edit_outlined),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = data;
    if (snapshot == null) {
      return Column(children: [
        if (loading) const LinearProgressIndicator(),
        if (failure != null && widget.repository.client.isAuthenticated && generation == 1)
          ExpansionTile(title: const Text('سوابق تخصیص حقوق'), children: widget.historyEntries),
        if (failure != null) TextButton.icon(
          onPressed: () => load(), icon: const Icon(Icons.refresh),
          label: Text('${failureMessage(failure!)} · تلاش دوباره'),
        ),
      ]);
    }
    final structure = rows(snapshot['structure_components']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (structure.isNotEmpty)
        _CategoryCard(
          title: 'مؤلفه‌های ساختار حقوق',
          icon: Icons.list_alt_outlined,
          color: const Color(0xFFF2485B),
          values: {
            for (final (index, row) in structure.indexed)
              '${row['type'] == 'Deduction' ? 'کسور' : 'دریافتی'} '
                  '${toPersianDigits(index + 1)} ـ ${capText(row['salary_component'])}':
                  _amount(row),
          },
        ),
      if (snapshot['fixed_total'] != null)
        Text('جمع اقلام ثابت ساختار: ${toPersianDigits('${snapshot['fixed_total']}')} ${snapshot['currency'] ?? ''}'),
      const SizedBox(height: 10),
      if (snapshot['can_edit_fixed'] == true)
        OutlinedButton.icon(onPressed: loading ? null : () => edit(null, true),
          icon: const Icon(Icons.edit_calendar_outlined), label: const Text('تغییر اقلام ثابت با تاریخ مؤثر')),
      const Text('مزایا و کسورات موردی'),
      TextField(decoration: const InputDecoration(labelText: 'جست‌وجوی قلم حقوق'),
        onSubmitted: (value) { search = value; load(); }),
      if (records.isEmpty) Text(snapshot['records_state'] == 'not_permitted'
        ? 'مجوز مشاهدهٔ اقلام موردی را ندارید.' : 'قلم جداگانه‌ای ثبت نشده است.'),
      if (snapshot['can_edit'] == true)
        OutlinedButton.icon(onPressed: loading ? null : () => edit(), icon: const Icon(Icons.add),
          label: const Text('ثبت پیش‌نویس قلم حقوق')),
      ...records.where((r) => r['docstatus'] != 0).map(_record),
      ExpansionTile(title: const Text('پیش‌نویس‌ها و تغییرات آینده'), children: [
        for (final draft in rows(snapshot['fixed_drafts']))
          ListTile(title: Text(draft['draft_kind'] == 'initial' ? 'پیش‌نویس تخصیص اولیه' : 'پیش‌نویس تغییر حقوق ثابت'),
            subtitle: Text(capDate(draft['from_date'])), trailing: Wrap(children: [
              if (draft['can_edit'] == true) IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'ویرایش پیش‌نویس',
                onPressed: loading ? null : () => edit(draft, true)),
              if (draft['draft_kind'] == 'initial' && draft['can_submit'] == true)
                TextButton(onPressed: loading ? null : () => transition(draft, 'assignment', 'submit'), child: const Text('تأیید اولیه')),
            ])),
        for (final future in rows(snapshot['future_assignments']))
          ListTile(title: const Text('تخصیص تأییدشدهٔ آینده'),
            subtitle: Text('${capDate(future['from_date'])} · پایه: ${toPersianDigits('${future['base'] ?? capEmpty}')} ${future['currency'] ?? ''}')),
        ...records.where((r) => r['docstatus'] == 0).map(_record),
      ]),
      if (snapshot['next_start'] case final int next)
        TextButton(onPressed: loading ? null : () => load(start: next), child: const Text('سوابق بیشتر')),
      ExpansionTile(title: const Text('سوابق تغییر حقوق و احکام مرتبط'), children: [
        ...widget.historyEntries,
        if (snapshot['fixed_history_next_start'] case final int next)
          TextButton(onPressed: loading ? null : () => loadHistory(next), child: const Text('رویدادهای قدیمی‌تر حقوق')),
        for (final event in rows(snapshot['fixed_history'])) ListTile(
          title: Text(capText(event['reason'])),
          subtitle: Text([
            'تاریخ اثر: ${capDate(event['effective_date'])}',
            'ثبت‌کننده: ${capText(event['by'])}',
            if (event['approved_by'] != null) 'تأییدکننده: ${capText(event['approved_by'])}',
            for (final change in (event['changes'] as List? ?? const []).whereType<List>())
              if (change.length == 3 && const {'base', 'variable', 'from_date'}.contains(change[0]))
                '${change[0] == 'base' ? 'حقوق پایه' : change[0] == 'variable' ? 'مبلغ متغیر' : 'تاریخ اثر'}: ${toPersianDigits('${change[1] ?? capEmpty}')} ← ${toPersianDigits('${change[2] ?? capEmpty}')}',
            for (final change in (event['components'] as List? ?? const []).whereType<List>())
              if (change.length == 3) '${capText(change[0])}: ${toPersianDigits('${change[1] ?? capEmpty}')} ← ${toPersianDigits('${change[2] ?? capEmpty}')}',
            if (event['reference'] is Map) 'مرجع: حکم تغییر حقوق',
          ].join('\n')),
        ),
      ]),
      if (failure != null) Text(failureMessage(failure!)),
      if (loading) const LinearProgressIndicator(),
    ]);
  }
}

class _CompensationDraft extends StatefulWidget {
  const _CompensationDraft({
    required this.repository, required this.company, required this.employee,
    required this.row, required this.components, required this.references,
    required this.currency, this.fixed = false, this.initialFixed = const {},
  });

  final PersonnelCompensationRepository repository;
  final String company, employee, currency;
  final bool fixed;
  final Map<String, dynamic> initialFixed;
  final Map<String, dynamic>? row;
  final List<Map<String, dynamic>> components, references;

  @override
  State<_CompensationDraft> createState() => _CompensationDraftState();
}

class _CompensationDraftState extends State<_CompensationDraft> {
  late final amount = TextEditingController(text: '${widget.row?['amount'] ?? ''}');
  late final start = TextEditingController(
    text: '${widget.row?['from_date'] ?? widget.row?['payroll_date'] ?? ''}',
  );
  late final end = TextEditingController(text: '${widget.row?['to_date'] ?? ''}');
  late String? component = widget.row?['salary_component'] as String?;
  late bool recurring = widget.row?['is_recurring'] == 1 || widget.row?['is_recurring'] == true;
  late Map<String, dynamic>? reference = widget.row?['reference'] is Map
      ? Map<String, dynamic>.from(widget.row!['reference'] as Map) : null;
  final keys = <String, String>{};
  String? failure;
  bool busy = false;
  bool referenceChanged = false;
  StreamSubscription<bool>? session;
  final reason = TextEditingController();
  late final base = TextEditingController(text: '${widget.row?['base'] ?? widget.initialFixed['base'] ?? ''}');
  late final variable = TextEditingController(text: '${widget.row?['variable'] ?? widget.initialFixed['variable'] ?? ''}');
  late final fixedAmounts = <String, TextEditingController>{
    for (final row in ((widget.row?['components'] ?? widget.initialFixed['components']) as List? ?? const []).whereType<Map>())
      if (row['variable'] != true && row['amount'] != null)
        '${row['salary_component']}': TextEditingController(text: '${row['amount']}'),
  };

  bool loadingFixed = false;
  int fixedLoad = 0;
  String? loadedDate, sourceRevision;
  String originalBase = '', originalVariable = '';
  Map<String, String> originalAmounts = {};
  void rememberFixed() {
    originalBase = base.text;
    originalVariable = variable.text;
    originalAmounts = {for (final entry in fixedAmounts.entries) entry.key: entry.value.text};
  }

  @override
  void initState() {
    super.initState();
    session = widget.repository.client.authenticationChanges.listen((_) {
      if (mounted) Navigator.pop(context);
    });
    if (widget.fixed) rememberFixed();
    if (widget.fixed && widget.row == null) start.addListener(_loadEffective);
  }

  Future<void> _loadEffective() async {
    final date = start.text;
    final request = ++fixedLoad;
    if (DateTime.tryParse(date) == null) { setState(() { loadedDate = null; loadingFixed = false; }); return; }
    setState(() { loadingFixed = true; loadedDate = null; failure = null; });
    try {
      final data = await widget.repository.list(widget.company, widget.employee, effectiveDate: date);
      if (!mounted || request != fixedLoad) return;
      if (data['assignment'] is! Map || data['can_edit_fixed'] != true) {
        setState(() => failure = 'در این تاریخ تخصیص معتبر یا مجوز تغییر حقوق وجود ندارد.');
        return;
      }
      final assignment = data['assignment'] as Map;
      setState(() {
        base.text = '${assignment['base'] ?? ''}';
        variable.text = '${assignment['variable'] ?? ''}';
        for (final controller in fixedAmounts.values) { controller.dispose(); }
        fixedAmounts.clear();
        for (final row in (data['structure_components'] as List? ?? const []).whereType<Map>()) {
          if (row['variable'] != true && row['amount'] != null) {
            fixedAmounts['${row['salary_component']}'] = TextEditingController(text: '${row['amount']}');
          }
        }
        rememberFixed();
        loadedDate = date;
        sourceRevision = data['fixed_source_revision'] as String?;
      });
    } catch (error) {
      if (mounted && request == fixedLoad) setState(() => failure = failureMessage(error));
    } finally {
      if (mounted && request == fixedLoad) setState(() => loadingFixed = false);
    }
  }

  @override
  void dispose() {
    fixedLoad++;
    session?.cancel();
    start.removeListener(_loadEffective);
    base.dispose();
    variable.dispose();
    for (final controller in fixedAmounts.values) { controller.dispose(); }
    amount.dispose();
    start.dispose();
    end.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || loadingFixed || widget.fixed && widget.row == null && loadedDate != start.text) return;
    final normalized = toLatinDigits(amount.text.trim()).replaceAll(RegExp(r'[,٬]'), '');
    if (reason.text.trim().isEmpty || reason.text.length > 500) {
      setState(() => failure = 'دلیل ثبت یا تغییر مبلغ را وارد کنید.');
      return;
    }
    if (!widget.fixed && (component == null || !RegExp(r'^\d{1,14}(?:\.\d{1,6})?$').hasMatch(normalized) ||
        start.text.isEmpty || recurring && end.text.isEmpty)) {
      setState(() => failure = 'مؤلفه، مبلغ و تاریخ‌های دورهٔ پرداخت را کامل کنید.');
      return;
    }
    String number(String text) => toLatinDigits(text.trim()).replaceAll(RegExp(r'[,٬]'), '');
    if (widget.fixed && (start.text.isEmpty ||
        [if (base.text != originalBase) base.text, if (variable.text != originalVariable) variable.text,
          for (final entry in fixedAmounts.entries) if (entry.value.text != originalAmounts[entry.key]) entry.value.text]
          .any((v) => !RegExp(r'^\d{1,14}(?:\.\d{1,6})?$').hasMatch(number(v))))) {
      setState(() => failure = 'تاریخ مؤثر و مبالغ را کامل کنید؛ مبلغ صفر مجاز است.');
      return;
    }
    final values = widget.fixed ? <String, dynamic>{
      'record_type': 'fixed', 'from_date': start.text,
      if (sourceRevision != null && widget.row == null) 'source_revision': sourceRevision,
      if (base.text != originalBase) 'base': number(base.text),
      if (variable.text != originalVariable) 'variable': number(variable.text),
      'components': [for (final item in fixedAmounts.entries)
        if (item.value.text != originalAmounts[item.key])
          {'salary_component': item.key, 'amount': number(item.value.text)}],
    } : <String, dynamic>{
      'salary_component': component, 'amount': normalized,
      'is_recurring': recurring,
      if (recurring) ...{'from_date': start.text, 'to_date': end.text}
      else 'payroll_date': start.text,
      if (widget.currency.isNotEmpty) 'currency': widget.currency,
      if (referenceChanged) ...{
        'ref_doctype': reference?['doctype'], 'ref_docname': reference?['name'],
      },
    };
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      await widget.repository.save(
        company: widget.company, employee: widget.employee,
        values: values, reason: reason.text.trim(),
        requestId: keys.putIfAbsent(jsonEncode([values, reason.text.trim()]), newIdentityRequestId),
        name: widget.row?['name'] as String?, revision: widget.row?['revision'] as String?,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => failure = failureDetail(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Map<String, dynamic>?> _pick(String title, List<Map<String, dynamic>> rows, String key) =>
      showDialog<Map<String, dynamic>>(
        context: context, builder: (context) => SimpleDialog(
          title: Text(title),
          children: [for (final row in rows) SimpleDialogOption(
            onPressed: () => Navigator.pop(context, row),
            child: Text(capText(row[key])),
          )],
        ),
      );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.fixed ? 'تغییر حقوق ثابت — پیش‌نویس' : 'پیش‌نویس قلم موردی'),
          if (loadingFixed) const LinearProgressIndicator(),
          if (widget.fixed) ...[
            AsoudFormDateField(controller: start, required: true, label: 'تاریخ مؤثر', enabled: !busy),
            if (widget.row == null) const Text('ابتدا تاریخ مؤثر را انتخاب کنید؛ مبالغ همان تاریخ بارگذاری می‌شوند. تغییر تاریخ، مبالغ را بازخوانی می‌کند.'),
            const Text('تغییر پس از تأیید اسناد استاندارد حقوق مؤثر می‌شود. اقلام فرمولی در تنظیمات حقوق مدیریت می‌شوند.'),
            AppTextField(label: 'حقوق پایه', controller: base, enabled: !busy && !loadingFixed,
              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            AppTextField(label: 'مبلغ متغیر تخصیص', controller: variable, enabled: !busy && !loadingFixed,
              keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            for (final item in fixedAmounts.entries)
              AppTextField(label: item.key, controller: item.value, enabled: !busy && !loadingFixed,
                keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            TextButton.icon(icon: const Icon(Icons.add), label: const Text('افزودن مزایا یا کسور ثابت'),
              onPressed: busy ? null : () async {
                final row = await pickSalaryComponent(context, widget.repository, widget.company);
                if (mounted && row != null) {
                  setState(() => fixedAmounts.putIfAbsent('${row['name']}', TextEditingController.new));
                }
              }),
          ] else ...[
          AppSelectField(
            label: 'مؤلفه', value: component, enabled: !busy,
            onChanged: (value) => setState(() => component = value),
            onPick: () async => (await pickSalaryComponent(context, widget.repository, widget.company))?['name'] as String?,
          ),
          AppTextField(
            label: widget.currency.isEmpty ? 'مبلغ' : 'مبلغ (${widget.currency})',
            controller: amount, enabled: !busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          ],
          AppTextField(label: 'دلیل ثبت یا تغییر', controller: reason,
              enabled: !busy, required: true, maxLines: 3),
          if (!widget.fixed) SwitchListTile(
            value: recurring, title: const Text('پرداخت تکرارشونده'),
            onChanged: busy ? null : (value) => setState(() => recurring = value),
          ),
          if (!widget.fixed) AsoudFormDateField(controller: start, required: true,
            label: recurring ? 'شروع اعتبار' : 'تاریخ پرداخت', enabled: !busy),
          if (!widget.fixed && recurring)
            AsoudFormDateField(controller: end, required: true, label: 'پایان اعتبار', enabled: !busy),
          if (!widget.fixed && (widget.references.isNotEmpty || reference != null))
            AppSelectField(
              label: 'قرارداد یا حکم مرتبط', value: reference?['label'] as String?,
              enabled: !busy, onChanged: (_) {},
              onPick: () async {
                final item = await _pick('قرارداد یا حکم مرتبط',
                    [{'label': 'بدون مرجع'}, ...widget.references], 'label');
                if (mounted && item != null) {
                  setState(() {
                    reference = item['name'] == null ? null : item;
                    referenceChanged = true;
                  });
                }
                return item?['label'] as String?;
              },
            ),
          if (failure != null) Text(failure!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(onPressed: busy || loadingFixed || widget.fixed && widget.row == null && loadedDate != start.text ? null : submit,
            child: Text(busy ? 'در حال ذخیره...' : 'ذخیره پیش‌نویس')),
        ]),
      ),
    ),
  );
}
