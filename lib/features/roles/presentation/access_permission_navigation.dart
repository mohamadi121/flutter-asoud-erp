part of 'access_profiles_page.dart';

/// A focused view of the existing catalog. Its selections never grant rights.
class _AccessPermissionNavigator extends StatefulWidget {
  const _AccessPermissionNavigator({required this.matrix});
  final AccessPermissionMatrix matrix;
  @override
  State<_AccessPermissionNavigator> createState() => _AccessPermissionNavigatorState();
}

class _AccessPermissionNavigatorState extends State<_AccessPermissionNavigator> {
  final search = TextEditingController();
  String? module, section, resource;
  String query = '';
  String? openedGroup;
  int searchSelection = 0;
  AccessPermissionMatrix get matrix => widget.matrix;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<AccessMap> get resources {
    final native = {for (final row in matrix.catalog) 'native:${row['doctype']}': row};
    final configured = <String>{};
    final rows = <AccessMap>[];
    for (final module in accessRows(matrix.layout?['modules'])) {
      for (final item in accessRows(module['children'])) {
        final id = '${item['id']}';
        final row = native[id];
        if (row?['inactive'] == true) continue;
        configured.add(id);
        rows.add({'id': id, 'module': '${module['id']}', 'module_title': module['title'],
          'section': '${module['id']}::${row?['group'] ?? 'documents'}',
          'section_title': row?['group'] ?? 'اسناد',
          'title': item['title'], 'native': row, 'display_details': accessRows(item['children'])});
      }
    }
    for (final row in matrix.catalog.where((row) => row['inactive'] != true)) {
      final id = 'native:${row['doctype']}';
      if (configured.contains(id)) continue;
      if (matrix.layout != null && !matrix.grants.entries.any((entry) =>
          (entry.key == row['doctype'] || entry.key.startsWith('${row['doctype']}::')) && entry.value.isNotEmpty)) continue;
      rows.add({'id': id, 'module': row['module'], 'module_title': row['module'],
        'section': '${row['group'] ?? ''}'.isEmpty ? row['module'] : row['group'],
        'section_title': '${row['group'] ?? ''}'.isEmpty ? row['module'] : row['group'],
        'title': row['title'], 'native': row});
    }
    return [...rows,
    for (final group in matrix.actionGroups)
      if (accessRows(group['permissions']).isNotEmpty)
        {'id': 'action:${group['key']}', 'module': group['module_title'] ?? group['title'],
          'section': group['section_title'] ?? group['title'],
          'module_title': group['module_title'] ?? group['title'],
          'section_title': group['section_title'] ?? group['title'],
          'title': group['title'], 'action_group': group},
    ];
  }

  Widget picker(String label, String? value, List<String> options, ValueChanged<String?> changed) =>
      DropdownButtonFormField<String>(
        key: ValueKey('$label:${options.join('|')}:$value'),
        initialValue: value, isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final item in options) DropdownMenuItem(value: item,
          child: Text(pickerLabel(label, item),
            maxLines: 1, overflow: TextOverflow.ellipsis))],
        onChanged: options.length > 1 ? changed : null,
      );

  String pickerLabel(String label, String value) {
    final isModule = label == 'ماژول';
    final configured = isModule ? accessRows(matrix.layout?['modules'])
        .where((row) => row['id'] == value).firstOrNull : null;
    final row = resources.where((row) => row[isModule ? 'module' : 'section'] == value).firstOrNull;
    return '${configured?['title'] ?? row?[isModule ? 'module_title' : 'section_title'] ?? value}';
  }

  bool sensitive(AccessMap row) => row['sensitive'] == true || row['kind'] == 'sensitive';

  Widget actions(List<AccessMap> rows) => Column(children: [
    for (final row in rows)
      for (final key in actionPermissionKeys(row['action_keys']))
        CheckboxListTile(
          key: ValueKey('focused-action:$key'),
          value: matrix.selectedActions.contains(key),
          title: Text(_actionLabel(row, key), style: const TextStyle(fontSize: 12)),
          subtitle: Text('${row['status'] ?? 'تابع مجوز رکورد و شرایط عملیات'}',
              style: const TextStyle(fontSize: 10)),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          onChanged: !matrix.enabled || !matrix.actionsEnabled ||
              (matrix.selectedActions.contains(key) ? row['revocable'] != true && !mayAddAction(row) : !mayAddAction(row))
              ? null : (value) => updateActionSelection(context, key, value == true,
                  matrix.actionGroups, matrix.selectedActions, matrix.catalog, matrix.grants, matrix.onChanged),
        ),
  ]);

  @override
  Widget build(BuildContext context) {
    final all = resources;
    final modules = {for (final row in accessRows(matrix.layout?['modules'])) '${row['id']}',
      ...all.map((r) => '${r['module']}')}.toList();
    final selectedModule = modules.contains(module) ? module : modules.length == 1 ? modules.single : null;
    final sections = all.where((r) => r['module'] == selectedModule).map((r) => '${r['section']}').toSet().toList();
    final selectedSection = sections.contains(section) ? section : sections.length == 1 ? sections.single : null;
    final choices = all.where((r) => r['module'] == selectedModule && r['section'] == selectedSection).toList();
    final selected = choices.where((r) => r['id'] == resource).firstOrNull ??
        (choices.length == 1 ? choices.single : null);
    final native = selected?['native'] as AccessMap?;
    final group = selected?['action_group'] as AccessMap?;
    final nativeKey = '${native?['doctype'] ?? ''}';
    final displayDetails = accessRows(selected?['display_details']);
    final details = [for (final detail in accessRows(native?['details']))
      {...detail, 'title': displayDetails.where((row) => row['id'] == '$nativeKey::${detail['level']}')
        .firstOrNull?['title'] ?? detail['title']}];
    final displayOnlyDetails = displayDetails.where((row) =>
        !details.any((detail) => row['id'] == '$nativeKey::${detail['level']}')).toList();
    final allowed = actionPermissionKeys(native?['actions']);
    final extra = allowed.difference(AccessPermissionMatrix.actions.keys.toSet());
    final permissionRows = accessRows(group?['permissions']);
    final special = permissionRows.where((r) => !sensitive(r)).toList();
    final sensitiveRows = permissionRows.where(sensitive).toList();
    final matches = query.isEmpty ? const <AccessMap>[] : all.where((row) {
      final item = row['native'] as AccessMap?;
      final actionGroup = row['action_group'] as AccessMap?;
      return '${row['module_title']} ${row['section_title']} ${row['title']} '
          '${accessRows(item?['details']).map((d) => d['title']).join(' ')} '
          '${accessRows(actionGroup?['permissions']).map((p) => p['title']).join(' ')} '
          '${accessRows(row['display_details']).map((p) => p['title']).join(' ')}'
          .toLowerCase().contains(query.toLowerCase());
    }).toList();
    final specialKeys = {for (final r in special) ...actionPermissionKeys(r['action_keys'])};
    final sensitiveKeys = {for (final r in sensitiveRows) ...actionPermissionKeys(r['action_keys'])};
    final specialSelected = specialKeys.intersection(matrix.selectedActions).length +
        extra.where((a) => matrix.grants[nativeKey]?.contains(a) == true).length;
    final detailCount = details.fold<int>(0, (n, d) => n + actionPermissionKeys(d['actions']).length);
    final detailSelected = details.fold<int>(0, (n, d) => n +
        (matrix.grants['$nativeKey::${d['level']}'] ?? []).length);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: search,
        decoration: const InputDecoration(labelText: 'جست‌وجوی بخش، صفحه، سند یا مجوز', prefixIcon: Icon(Icons.search)),
        onChanged: (value) => setState(() => query = value.trim())),
      if (query.isNotEmpty) ...[
        if (matches.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('مجوزی با این عبارت پیدا نشد.')),
        for (final row in matches) ListTile(
          title: Text('${row['title']}'), subtitle: Text('${row['module_title']} · ${row['section_title']}'),
          onTap: () => setState(() {
            module = '${row['module']}'; section = '${row['section']}'; resource = '${row['id']}';
            final nativeDetails = accessRows((row['native'] as Map?)?['details']);
            final matchedSensitive = [...nativeDetails, ...accessRows(row['display_details'])]
                .any((d) => '${d['title']}'.toLowerCase().contains(query.toLowerCase())) ||
                accessRows((row['action_group'] as Map?)?['permissions'])
                  .any((p) => sensitive(p) && '${p['title']}'.toLowerCase().contains(query.toLowerCase()));
            openedGroup = matchedSensitive ? 'sensitive' : 'special';
            searchSelection++;
            query = ''; search.clear();
          })),
      ],
      _profilePanel(Column(children: [
        picker('ماژول', selectedModule, modules, (value) => setState(() { module = value; section = null; resource = null; openedGroup = null; })),
        picker('بخش', selectedSection, sections, (value) => setState(() { section = value; resource = null; openedGroup = null; })),
        DropdownButtonFormField<String>(
          key: ValueKey('permission-resource:${selectedModule ?? ''}:${selectedSection ?? ''}:${selected?['id']}'),
          initialValue: selected?['id'] as String?, isExpanded: true,
          decoration: const InputDecoration(labelText: 'صفحه، فرم یا سند'),
          items: [for (final row in choices) DropdownMenuItem(value: '${row['id']}',
            child: Text('${row['title']}', maxLines: 1, overflow: TextOverflow.ellipsis))],
          onChanged: choices.length > 1 ? (value) => setState(() { resource = value; openedGroup = null; }) : null),
      ])),
      if (all.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('مجوز عملیاتی برای نمایش موجود نیست.')),
      if (selected != null) ...[
        const SizedBox(height: 8),
        _profilePanel(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${selected['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(children: [for (final action in AccessPermissionMatrix.actions.entries)
            Expanded(child: Tooltip(
              message: allowed.contains(action.key) ? matrix._restriction(nativeKey, action.key) ?? action.value :
                  '${(native?['unsupported_reasons'] as Map?)?[action.key] ?? 'این عملیات برای این مورد قابل واگذاری نیست.'}',
              child: InkWell(
                onTap: matrix._editable(nativeKey, action.key) && allowed.contains(action.key)
                    ? () => matrix._toggle(context, nativeKey, action.key,
                        matrix.grants[nativeKey]?.contains(action.key) != true) : null,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 72),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8),
                    color: matrix.grants[nativeKey]?.contains(action.key) == true
                        ? AsoudColors.primary.withValues(alpha: .09) : null),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(action.value, style: const TextStyle(fontSize: 11)),
                    if (!allowed.contains(action.key)) const SizedBox(height: 36, child: Center(child: Text('—')))
                    else IgnorePointer(child: Checkbox(key: ValueKey('grant:$nativeKey:${action.key}'),
                      value: matrix.grants[nativeKey]?.contains(action.key) == true,
                      onChanged: matrix._editable(nativeKey, action.key) ? (_) {} : null,
                      activeColor: AsoudColors.primary, visualDensity: VisualDensity.compact)),
                  ]),
                ),
              ),
            )),
          ]),
          const SizedBox(height: 6),
          const Text('هر مجوز مستقل است؛ شرایط رکورد و گردش کار همچنان کنترل می‌شوند.', style: TextStyle(fontSize: 10, color: AsoudColors.muted)),
          for (final action in AccessPermissionMatrix.actions.entries)
            if (matrix._restriction(nativeKey, action.key) case final reason?)
              Text('${action.value}: $reason', style: const TextStyle(fontSize: 10, color: AsoudColors.muted)),
          if (AccessPermissionMatrix.actions.keys.any((key) => !allowed.contains(key)))
            const Text('خط تیره: این عملیات برای مورد انتخاب‌شده قابل واگذاری نیست.', style: TextStyle(fontSize: 10, color: AsoudColors.muted)),
          for (final condition in (native?['operation_conditions'] is Map
              ? (native!['operation_conditions'] as Map).entries : const <MapEntry<dynamic, dynamic>>[]))
            if (AccessPermissionMatrix.actions.containsKey(condition.key))
              Text('${AccessPermissionMatrix.actions[condition.key]}: ${condition.value}',
                style: const TextStyle(fontSize: 10, color: AsoudColors.muted)),
        ])),
        if (special.isNotEmpty || extra.isNotEmpty) ExpansionTile(
          key: ValueKey('special:${selected['id']}:$searchSelection'), initiallyExpanded: openedGroup == 'special',
          title: Text('عملیات تخصصی · ${toPersianDigits(specialSelected)} از ${toPersianDigits(specialKeys.length + extra.length)}'),
          children: [
            for (final action in extra) CheckboxListTile(
              title: Text(actionLabelsFor(native)[action] ?? 'عملیات تخصصی'),
              value: matrix.grants[nativeKey]?.contains(action) == true,
              onChanged: matrix._editable(nativeKey, action) ? (value) => matrix._toggle(context, nativeKey, action, value == true) : null),
            actions(special),
          ]),
        if (details.isNotEmpty || sensitiveRows.isNotEmpty || displayOnlyDetails.isNotEmpty) ExpansionTile(
          key: ValueKey('sensitive:${selected['id']}:$searchSelection'), initiallyExpanded: openedGroup == 'sensitive',
          title: Text('اطلاعات حساس · ${toPersianDigits(detailSelected + sensitiveKeys.intersection(matrix.selectedActions).length)} از ${toPersianDigits(detailCount + sensitiveKeys.length)}'),
          children: [
            for (final detail in details) matrix.permissionRow(context,
              '$nativeKey::${detail['level']}', '${detail['title']}', detail['actions'] as List? ?? const []),
            actions(sensitiveRows),
            for (final detail in displayOnlyDetails)
              ListTile(dense: true, title: Text('${detail['title']}'),
                subtitle: const Text('عنوان نمایشی چیدمان؛ مجوز مستقل ایجاد نمی‌کند.')),
          ]),
      ],
    ]);
  }
}

class _ProfileUserPreview extends StatefulWidget {
  const _ProfileUserPreview({required this.initial, required this.load,
    required this.catalog, required this.groups});
  final AccessMap initial;
  final Future<AccessMap> Function([String? user]) load;
  final List<AccessMap> catalog, groups;
  @override
  State<_ProfileUserPreview> createState() => _ProfileUserPreviewState();
}

class _ProfileUserPreviewState extends State<_ProfileUserPreview> {
  late AccessMap data = widget.initial;
  late final users = accessRows(widget.initial['affected_users']);
  String user = '';
  bool busy = false;
  String? error;

  Future<void> reload(String next) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      final result = await widget.load(next.isEmpty ? null : next);
      if (mounted) setState(() { user = next; data = result; });
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl,
    child: SizedBox(height: MediaQuery.sizeOf(context).height * .9,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          const Expanded(child: Text('نمای کاربر', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          IconButton(onPressed: () => Navigator.pop(context), tooltip: 'بستن', icon: const Icon(Icons.close)),
        ]),
        const Text('این پیش‌نمایش هیچ سندی را تغییر نمی‌دهد و به‌جای کاربر وارد نمی‌شود.'),
        if (users.isNotEmpty) DropdownButtonFormField<String>(
          initialValue: user, isExpanded: true,
          decoration: const InputDecoration(labelText: 'نمای پروفایل یا کاربر متصل'),
          items: [const DropdownMenuItem(value: '', child: Text('خود پروفایل')),
            for (final item in users) DropdownMenuItem(value: '${item['user']}',
              child: Text('${item['title'] ?? 'کاربر متصل'}', maxLines: 1, overflow: TextOverflow.ellipsis))],
          onChanged: busy ? null : (value) { if (value != null) unawaited(reload(value)); }),
        if (widget.initial['users_truncated'] == true)
          const Text('انتخاب از میان ۱۰۰ کاربر نخست اتصال زنده است.'),
        if (busy) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!), TextButton(onPressed: busy ? null : () => reload(user), child: const Text('تلاش دوباره')),
        ] else ...[
          Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('${data['scope_notice'] ?? ''}')),
          for (final notice in (data['limitations'] as List? ?? const [])) Text('$notice'),
          for (final decision in accessRows(data['decisions']))
            ListTile(dense: true,
              title: Text('${decision['title'] ?? 'عملیات'} · ${const {'allowed': 'مجاز', 'conditional': 'مشروط', 'denied': 'ممنوع'}[decision['status']] ?? 'نیازمند بازبینی'}'),
              subtitle: Text([
                '${decision['reason'] ?? ''}',
                if (decision['sources'] is List) 'منشأ: ${(decision['sources'] as List).join('، ')}',
              ].join('\n'))),
          if (data['account_eligible'] == false)
            const Text('این حساب در وضعیت فعلی واجد شرایط استفاده از دسترسی دفتر نیست.'),
          if (data['navigation'] is List) ...[
            const Text('عملیات قابل نمایش طبق پیش‌نیازهای سرور'),
            for (final group in widget.groups)
              for (final row in accessRows(group['permissions']))
                for (final key in actionPermissionKeys(row['action_keys']))
                  if ((data['navigation'] as List).contains(key))
                    ListTile(dense: true, title: Text(_fullLabel(group, row, key))),
            if ((data['navigation'] as List).isEmpty)
              const Text('عملیات قابل نمایش برای این وضعیت گزارش نشده است.'),
          ],
          AccessPermissionMatrix(
            key: ValueKey('preview:$user'), focused: true,
            catalog: widget.catalog, actionGroups: widget.groups,
            grants: accessGrants(data['effective_grants']),
            selectedActions: actionPermissionKeys(data['effective_actions']),
            enabled: false, onChanged: () {},
          ),
        ],
      ]),
    ));
}

class _ProfileHistory extends StatefulWidget {
  const _ProfileHistory({required this.repository, required this.company, required this.profile});
  final AccessManagementRepository repository;
  final String company;
  final AccessMap profile;
  @override
  State<_ProfileHistory> createState() => _ProfileHistoryState();
}

class _ProfileHistoryState extends State<_ProfileHistory> {
  final rows = <AccessMap>[];
  int? next = 0;
  bool busy = false;
  String? error;
  @override
  void initState() { super.initState(); unawaited(load()); }

  Future<void> load() async {
    if (busy || next == null) return;
    setState(() { busy = true; error = null; });
    try {
      final result = await widget.repository.call('get_profile', {
        'company': widget.company, 'name': widget.profile['name'], 'history_start': next,
      });
      if (result is! Map || result['history'] is! List) throw const ApiException.protocol();
      if (mounted) setState(() {
        rows.addAll(accessRows(result['history'])); next = result['history_next'] as int?;
      });
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl,
    child: SizedBox(height: MediaQuery.sizeOf(context).height * .75,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('سوابق ${widget.profile['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
        for (final row in rows) ListTile(
          title: Text(row['action'] == 'access.action_template_change' ? 'تغییر مجوزهای تخصصی' : 'ذخیره پروفایل'),
          subtitle: Text(formatJalaliDateTimeIso('${row['occurred_on']}')),
        ),
        if (busy) const LinearProgressIndicator(),
        if (!busy && rows.isEmpty && error == null) const Text('سابقه‌ای ثبت نشده است.'),
        if (error != null) Text(error!),
        if (!busy && next != null) TextButton(onPressed: load,
          child: Text(error == null ? 'دریافت ادامه سوابق' : 'تلاش دوباره')),
      ]),
    ));
}
