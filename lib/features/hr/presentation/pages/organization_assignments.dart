part of 'organization_page.dart';

class PersonnelOrganizationAssignmentPage extends StatelessWidget {
  const PersonnelOrganizationAssignmentPage({
    required this.company, required this.employeeId, this.repository, super.key,
  });

  final String company, employeeId;
  final OrganizationRepository? repository;

  @override
  Widget build(BuildContext context) => FutureBuilder<Capabilities>(
    future: capabilitiesOf(context),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.data?.canManageOrganization != true) return const AccessDeniedScaffold();
      return BlocProvider(
        key: ValueKey('$company:$employeeId'),
        create: (_) => OrganizationCubit(
          repository ?? OrganizationRepository(context.read<FrappeApiClient>()), company)..load(),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: _OrganizationSessionGuard(
            child: _PersonnelAssignmentEditor(employee: 'employee:$employeeId'),
          ),
        ),
      );
    },
  );
}

Set<String> _assignmentUnitIds(Map<String, dynamic> data) => {
  for (final unit in (data['units'] as List? ?? const []).whereType<Map>())
    if (unit['disabled'] != 1 && unit['disabled'] != true) '${unit['name']}',
};

// Personnel dossiers and chart actions use the same movement/reporting form and save.
Future<bool> _editOrganizationAssignment(BuildContext context, OrgPosition selected,
    String employee, {List<OrganizationEmployee>? employees}) async {
  final cubit = context.read<OrganizationCubit>();
  final snapshot = cubit.state.snapshot;
  if (cubit.state.busy || snapshot.pending || snapshot.rejected || cubit.state.sessionChanged) return false;
  final current = snapshot.rows.where((row) => row.code == selected.code).firstOrNull;
  if (current == null || jsonEncode(current.toJson()) != jsonEncode(selected.toJson())) {
    throw const FormatException('اطلاعات جایگاه تغییر کرده؛ دوباره بررسی کنید.');
  }
  final source = snapshot.rows.where((row) => row.activeEmployees.contains(employee)).firstOrNull;
  final adding = source?.code != selected.code;
  if (adding) {
    final units = await cubit.repository.units(cubit.company);
    if (!context.mounted) return false;
    if (units['can_manage'] != true) throw const ApiException(kind: ApiFailureKind.forbidden, message: forbiddenFailureMessage);
    if (!_assignmentUnitIds(units).contains(selected.departmentId) ||
        selected.activeEmployees.length >= selected.capacity) {
      throw const FormatException('واحد غیرفعال است یا جایگاه ظرفیت خالی ندارد.');
    }
  }
  final people = employees ?? await cubit.repository.employees(cubit.company);
  if (!context.mounted) return false;
  if (adding && !people.any((row) => row.id == employee)) {
    throw const FormatException('این پرونده در میان پرسنل فعال این دفتر نیست.');
  }
  final movement = source != null && adding
      ? await showDialog<Map<String, dynamic>>(context: context,
          builder: (_) => _OrganizationMovementDialog(destination: selected.displayTitle))
      : null;
  if (!context.mounted || (source != null && adding && movement == null)) return false;
  final parent = snapshot.rows.where((row) => row.code == selected.parent).firstOrNull;
  final managers = people.where((row) => row.id != employee &&
      (parent?.activeEmployees.contains(row.id) ?? false)).toList();
  final reporting = await showDialog<Map<String, dynamic>>(context: context,
      builder: (_) => _OrganizationReportingDialog(employee: employee, employees: people,
          adding: adding, suggestion: managers.length == 1
              ? managers.single.displayName : 'مدیر معتبر یکتا وجود ندارد',
          effectiveDate: movement?['effective_date'] as String?));
  if (!context.mounted || reporting == null) return false;
  if (cubit.state.snapshot != snapshot || cubit.state.sessionChanged) {
    throw const FormatException('ساختار تغییر کرده است. دوباره جایگاه را انتخاب کنید.');
  }
  final rows = [
    for (final row in snapshot.rows)
      if (row.code == selected.code)
        row.copyWith(occupants: [...row.activeEmployees, if (adding) employee],
            reportingChanges: [reporting], assignmentChanges: [if (adding) {
              'employee': employee, 'kind': 'assign',
              'effective_date': reporting['effective_date'],
              'reason': (reporting['reason'] as String).isEmpty ? 'انتصاب به جایگاه' : reporting['reason'],
              ...?movement,
            }])
      else if (adding && row.code == source?.code)
        row.copyWith(occupants: row.activeEmployees.where((id) => id != employee).toList())
      else row,
  ];
  validateOrganization(rows);
  final saved = await cubit.save(rows);
  if (!saved && context.mounted) _orgMessage(context, cubit.state.error ?? 'ثبت تغییرات تأیید نشد.');
  return saved;
}

class _PersonnelAssignmentEditor extends StatefulWidget {
  const _PersonnelAssignmentEditor({required this.employee});
  final String employee;

  @override
  State<_PersonnelAssignmentEditor> createState() => _PersonnelAssignmentEditorState();
}

class _PersonnelAssignmentEditorState extends State<_PersonnelAssignmentEditor> {
  String _query = '';
  String _unit = '';
  bool _choosing = false;

  Set<String> _activeUnits = {};
  bool _loadingUnits = true;
  String? _unitsError;

  @override
  void initState() {
    super.initState();
    _loadUnits();
  }

  Future<void> _loadUnits() async {
    setState(() { _loadingUnits = true; _unitsError = null; });
    try {
      final cubit = context.read<OrganizationCubit>();
      final data = await cubit.repository.units(cubit.company);
      if (!mounted) return;
      if (data['can_manage'] != true) {
        throw const ApiException(kind: ApiFailureKind.forbidden, message: forbiddenFailureMessage);
      }
      setState(() => _activeUnits = _assignmentUnitIds(data));
    } catch (error) {
      if (mounted) setState(() => _unitsError = failureMessage(error));
    } finally {
      if (mounted) setState(() => _loadingUnits = false);
    }
  }

  Future<void> _select(OrgPosition selected) async {
    if (_choosing) return;
    setState(() => _choosing = true);
    try {
      final saved = await _editOrganizationAssignment(context, selected, widget.employee);
      if (!mounted || !saved) return;
      final cubit = context.read<OrganizationCubit>();
      if (cubit.state.snapshot.pending) {
        _orgMessage(context, 'انتصاب در انتظار همگام‌سازی است.');
      } else {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) _orgMessage(context, error is FormatException ? error.message : failureMessage(error));
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<OrganizationCubit, OrganizationState>(
    builder: (context, state) {
      final blocked = state.busy || _choosing || _loadingUnits || _unitsError != null || state.error != null || state.snapshot.pending || state.snapshot.rejected;
      final eligible = state.snapshot.rows.where((row) =>
        row.activeEmployees.contains(widget.employee) ||
        (_unitsError == null && _activeUnits.contains(row.departmentId) && row.activeEmployees.length < row.capacity)).toList();
      final units = {
        for (final row in eligible)
          if (row.departmentId.isNotEmpty) row.departmentId: row.displayDepartment,
      };
      final rows = eligible.where((row) =>
        (_unit.isEmpty || row.departmentId == _unit) &&
        '${row.displayTitle} ${row.displayDepartment} ${row.code}'.contains(_query)).toList();
      return Scaffold(
        appBar: AppBar(title: const Text('انتخاب جایگاه سازمانی')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          AppSelectField(
            label: 'واحد سازمانی', value: _unit,
            displayValue: units[_unit] ?? 'همهٔ واحدها',
            enabled: !blocked && units.isNotEmpty,
            onPick: () => showAppOptionSheet(context, title: 'واحد سازمانی', searchable: true,
              current: _unit, options: [
                const AppOption('', 'همهٔ واحدها'),
                for (final row in units.entries) AppOption(row.key, row.value),
              ]),
            onChanged: (value) => setState(() => _unit = value),
          ),
          TextField(
            decoration: const InputDecoration(labelText: 'جست‌وجوی واحد یا جایگاه',
                prefixIcon: Icon(Icons.search)),
            onChanged: (value) => setState(() => _query = value.trim()),
          ),
          if (state.busy || _choosing || _loadingUnits) const LinearProgressIndicator(),
          if (_unitsError case final error?) ...[
            Text(error),
            TextButton(onPressed: _loadingUnits ? null : _loadUnits, child: const Text('دریافت دوباره واحدها')),
          ],
          if (state.error case final error?) ...[
            Text(error),
            TextButton(onPressed: state.busy ? null : context.read<OrganizationCubit>().load,
                child: const Text('دریافت دوباره ساختار')),
          ],
          if (!blocked && rows.isEmpty) const Text('جایگاه دارای ظرفیت خالی پیدا نشد.'),
          for (final row in rows)
            ListTile(
              title: Text(row.displayTitle),
              subtitle: Text(row.displayDepartment),
              trailing: Icon(row.activeEmployees.contains(widget.employee) ? Icons.check : Icons.chevron_left),
              onTap: blocked ? null : () => _select(row),
            ),
        ]),
      );
    },
  );
}

class _OrganizationAssignments extends StatefulWidget {
  const _OrganizationAssignments({super.key, required this.code, required this.canManage,
    this.embedded = false, this.onClose, this.onBusy, this.initialHistory = false});
  final String code;
  final bool canManage;
  final bool embedded;
  final bool initialHistory;
  final VoidCallback? onClose;
  final ValueChanged<bool>? onBusy;
  @override
  State<_OrganizationAssignments> createState() =>
      _OrganizationAssignmentsState();
}

class _OrganizationAssignmentsState extends State<_OrganizationAssignments> {
  late String code = widget.code;
  late Future<List<OrganizationEmployee>> people;
  late bool history = widget.initialHistory;
  bool saving = false;
  Set<String> activeUnits = {};
  bool loadingUnits = true;
  String? unitsError;
  @override
  void initState() {
    super.initState();
    _loadPeople();
    _loadUnits();
  }

  Future<void> _loadUnits() async {
    setState(() { loadingUnits = true; unitsError = null; });
    try {
      final c = context.read<OrganizationCubit>();
      final data = await c.repository.units(c.company);
      if (widget.canManage && data['can_manage'] != true) {
        throw const ApiException(kind: ApiFailureKind.forbidden, message: forbiddenFailureMessage);
      }
      if (mounted) setState(() => activeUnits = _assignmentUnitIds(data));
    } catch (error) {
      if (mounted) setState(() => unitsError = failureMessage(error));
    } finally {
      if (mounted) setState(() => loadingUnits = false);
    }
  }

  void _loadPeople() {
    final c = context.read<OrganizationCubit>();
    people = c.repository.employees(c.company);
    people.ignore();
  }

  Future<void> _change(OrgPosition original, List<String> occupants) async {
    final c = context.read<OrganizationCubit>();
    if (saving || c.state.busy || !widget.canManage) return;
    final latest =
        c.state.snapshot.rows.where((r) => r.code == original.code).firstOrNull;
    if (latest == null ||
        jsonEncode(latest.toJson()) != jsonEncode(original.toJson())) {
      _orgMessage(context, 'اطلاعات جایگاه تغییر کرده؛ دوباره بررسی کنید.');
      return;
    }
    final rows = [
      for (final r in c.state.snapshot.rows)
        if (r.code == original.code)
          r.copyWith(occupants: occupants, reportingChanges: const [],
              assignmentChanges: const [])
        else r
    ];
    await _save(c, rows);
  }

  Future<void> _save(OrganizationCubit c, List<OrgPosition> rows) async {
    try {
      validateOrganization(rows);
    } on FormatException catch (e) {
      _orgMessage(context, e.message);
      return;
    }
    setState(() => saving = true);
    widget.onBusy?.call(true);
    final saved = await c.save(rows);
    widget.onBusy?.call(false);
    if (!mounted) return;
    setState(() => saving = false);
    _orgMessage(
        context,
        saved
            ? (c.state.snapshot.pending
                ? 'تغییرات محلی است و هنوز با سرور همگام نشده.'
                : 'تغییرات انتساب ثبت شد.')
            : (c.state.error ?? 'ثبت تغییرات تأیید نشد.'));
  }

  Future<void> _report(OrgPosition row, String id, List<OrganizationEmployee> employees) async {
    if (saving || !widget.canManage) return;
    setState(() => saving = true);
    widget.onBusy?.call(true);
    try {
      final saved = await _editOrganizationAssignment(context, row, id, employees: employees);
      if (!mounted || !saved) return;
      final c = context.read<OrganizationCubit>();
      _orgMessage(context, c.state.snapshot.pending
          ? 'تغییرات محلی است و هنوز با سرور همگام نشده.' : 'تغییرات انتساب ثبت شد.');
    } catch (error) {
      if (mounted) _orgMessage(context, error is FormatException ? error.message : failureMessage(error));
    } finally {
      widget.onBusy?.call(false);
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _move(OrgPosition source, String employee, List<OrganizationEmployee> employees) async {
    if (saving || !widget.canManage) return;
    final cubit = context.read<OrganizationCubit>();
    final snapshot = cubit.state.snapshot;
    setState(() => saving = true);
    try {
      final units = await cubit.repository.units(cubit.company);
      if (!mounted) return;
      if (units['can_manage'] != true) {
        throw const ApiException(kind: ApiFailureKind.forbidden, message: forbiddenFailureMessage);
      }
      final activeUnits = _assignmentUnitIds(units);
      final destinations = snapshot.rows.where((row) => row.code != source.code &&
          activeUnits.contains(row.departmentId) && row.activeEmployees.length < row.capacity).toList();
      if (destinations.isEmpty) {
        _orgMessage(context, 'جایگاه دارای ظرفیت خالی برای انتخاب وجود ندارد.');
        return;
      }
      final selected = await showAppOptionSheet(context, title: 'جایگاه مقصد',
          searchable: true, options: [
            for (final row in destinations)
              AppOption(row.code, [row.displayTitle, row.displayDepartment]
                  .where((part) => part.isNotEmpty).join(' · ')),
          ]);
      if (!mounted || selected == null) return;
      if (cubit.state.snapshot != snapshot) {
        throw const FormatException('ساختار تغییر کرده است؛ جایگاه مقصد را دوباره انتخاب کنید.');
      }
      setState(() => saving = false);
      await _report(destinations.firstWhere((row) => row.code == selected), employee, employees);
    } catch (error) {
      if (mounted) _orgMessage(context, error is FormatException ? error.message : failureMessage(error));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _end(OrgPosition row, String employee) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('پایان انتساب'),
                content: const Text(
                    'انتساب این پرسنل پایان یابد؟ پرونده پرسنل و سوابق حذف نمی‌شوند.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('انصراف')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('تأیید پایان انتساب'))
                ]));
    if (yes == true && mounted) {
      await _change(
          row, row.activeEmployees.where((id) => id != employee).toList());
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<OrganizationCubit, OrganizationState>(
          builder: (context, state) {
        final row =
            state.snapshot.rows.where((r) => r.code == code).firstOrNull;
        final body = row == null
                  ? Center(child: Text('جایگاه در دسترس نیست.'))
                  : FutureBuilder<List<OrganizationEmployee>>(
                      future: people,
                      builder: (context, snapshot) {
                        final employees = snapshot.data ?? [];
                        String name(String id) =>
                            employees
                                .where((p) => p.id == id)
                                .map((p) => p.displayName)
                                .firstOrNull ??
                            'پرسنل منتسب';
                        String personnelCode(String id) =>
                            employees
                                .where((p) => p.id == id)
                                .map((p) => p.personnelCode)
                                .firstOrNull ??
                            id.replaceFirst('employee:', '');
                        final blocked = saving ||
                            state.busy ||
                            state.snapshot.pending ||
                            state.snapshot.rejected;
                        return ListView(
                            shrinkWrap: widget.embedded,
                            physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
                            padding: const EdgeInsets.all(16),
                            children: [
                              Container(
                                  decoration: _orgWhiteCard(),
                                  padding: const EdgeInsets.all(16),
                                  child: Column(children: [
                                    _OrgDetailIdentity(
                                        title: row.displayTitle,
                                        subtitle: row.displayDepartment,
                                        position: true),
                                    AppSelectField(
                                        label: 'جایگاه سازمانی',
                                        value: code,
                                        displayValue: row.displayTitle,
                                        enabled: !saving && !widget.embedded,
                                        onPick: () => showAppOptionSheet(
                                                context,
                                                title: 'انتخاب جایگاه',
                                                searchable: true,
                                                current: code,
                                                options: [
                                                  for (final r
                                                      in state.snapshot.rows)
                                                    AppOption(r.code, r.displayTitle)
                                                ]),
                                        onChanged: (v) =>
                                            setState(() => code = v)),
                                    const SizedBox(height: 16),
                                    Row(children: [
                                      for (final item in [
                                        (row.capacity, 'ظرفیت کل', 0),
                                        (
                                          row.activeEmployees.length,
                                          'منتسب‌شده',
                                          2
                                        ),
                                        (
                                          row.capacity -
                                              row.activeEmployees.length,
                                          'ظرفیت خالی',
                                          3
                                        )
                                      ])
                                        Expanded(
                                            child: Container(
                                                margin:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 3),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 14,
                                                        horizontal: 4),
                                                decoration: BoxDecoration(
                                                    color: _orgTints[item.$3],
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14)),
                                                child: Column(children: [
                                                  Text(formatNumber(item.$1),
                                                      style: TextStyle(
                                                          fontSize: 21,
                                                          color: _orgAccents[
                                                              item.$3])),
                                                  const SizedBox(height: 8),
                                                  Text(item.$2,
                                                      style: const TextStyle(
                                                          fontSize: 10),
                                                      textAlign:
                                                          TextAlign.center)
                                                ]))),
                                    ]),
                                  ])),
                              const SizedBox(height: 14),
                              _OrgNotice(
                                  icon: Icons.verified_user_outlined,
                                  color: _orgAccents[0],
                                  text: widget.canManage
                                      ? 'دسترسی مدیریت منابع انسانی؛ تغییرات با مجوز واقعی حساب شما ثبت می‌شوند.'
                                      : 'فقط مشاهده؛ اجازه تغییر انتساب‌ها را ندارید.'),
                              const _OrganizationStatus(),
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting)
                                const LinearProgressIndicator(),
                              if (snapshot.hasError) ...[
                                Text(failureMessage(snapshot.error)),
                                TextButton(
                                    onPressed: () => setState(_loadPeople),
                                    child: const Text(
                                        'دریافت پرسنل ناموفق بود؛ تلاش دوباره')),
                              ],
                              if (loadingUnits) const LinearProgressIndicator(),
                              if (unitsError case final error?) ...[
                                Text(error),
                                TextButton(onPressed: loadingUnits ? null : _loadUnits,
                                    child: const Text('دریافت دوباره واحدها')),
                              ],
                              const SizedBox(height: 12),
                              Row(children: [
                                for (final item in [
                                  (false, 'پرسنل فعلی'),
                                  (true, 'سوابق انتساب')
                                ])
                                  Expanded(
                                      child: TextButton(
                                          style: TextButton.styleFrom(
                                              backgroundColor:
                                                  history == item.$1
                                                      ? const Color(0xffeeeeef)
                                                      : Colors.transparent),
                                          onPressed: () =>
                                              setState(() => history = item.$1),
                                          child: Text(item.$2)))
                              ]),
                              const SizedBox(height: 12),
                              Container(
                                  decoration: _orgWhiteCard(),
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                            history
                                                ? 'سوابق انتساب'
                                                : 'پرسنل این جایگاه',
                                            style: const TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.bold)),
                                        const SizedBox(height: 14),
                                        if (history && row.history.isEmpty)
                                          const Text('سابقه‌ای ثبت نشده است.'),
                                        if (!history &&
                                            row.activeEmployees.isEmpty)
                                          const Text(
                                              'هنوز پرسنلی به این جایگاه منتسب نشده است.'),
                                        if (history)
                                          for (final h in row.history)
                                            Container(
                                                margin: const EdgeInsets.only(
                                                    bottom: 12),
                                                padding:
                                                    const EdgeInsets.all(16),
                                                decoration: BoxDecoration(
                                                    color: _orgTints[1],
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            16)),
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                          name(
                                                              '${h['employee']}'),
                                                          style: const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold)),
                                                      Text(
                                                          'کد پرسنلی: ${personnelCode('${h['employee']}')}'),
                                                      const SizedBox(
                                                          height: 12),
                                                      Text(
                                                          'شروع: ${_assignmentDate(h['effective_start'] ?? h['started_at'])}'),
                                                      Text(
                                                          'پایان: ${h['ended_at'] == null ? 'فعال' : _assignmentDate(h['effective_end'] ?? h['ended_at'])}'),
                                                      for (final movement in [h['start_movement'], h['end_movement']].whereType<Map>())
                                                        Text('${_movementLabels[movement['movement_kind']] ?? 'تغییر انتساب'} · ${movement['movement_reason']}'),
                                                      if (h['reporting_history'] is List)
                                                        for (final event in (h['reporting_history'] as List).whereType<Map>())
                                                          ListTile(
                                                            dense: true,
                                                            contentPadding: EdgeInsets.zero,
                                                            title: Text(event['status'] == 'planned'
                                                                ? 'پیش‌نویس تغییر مدیر' : 'تغییر مدیر مستقیم'),
                                                            subtitle: Text([
                                                              _assignmentDate(event['effective_date']),
                                                              '${event['reason'] ?? ''}',
                                                              if (event['manager'] is String)
                                                                'مدیر: ${name("employee:${event['manager']}")}',
                                                            ].join(' · ')),
                                                          ),
                                                    ])),
                                        if (!history) ...[
                                          for (final id in row.activeEmployees)
                                            Container(
                                                margin: const EdgeInsets.only(
                                                    bottom: 12),
                                                padding:
                                                    const EdgeInsets.all(14),
                                                decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xfff2f7fa),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            16)),
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .stretch,
                                                    children: [
                                                      ListTile(
                                                          contentPadding:
                                                              EdgeInsets.zero,
                                                          leading: AsoudIconBox(
                                                              icon: Icons
                                                                  .person_outline,
                                                              color:
                                                                  _orgAccents[
                                                                      0],
                                                              size: 40),
                                                          title: Text(name(id)),
                                                          subtitle: Text(
                                                              'کد پرسنلی: ${personnelCode(id)}')),
                                                      Text(
                                                          state.snapshot.pending
                                                              ? 'انتساب محلی؛ در انتظار تأیید سرور'
                                                              : 'انتساب فعال',
                                                          style: TextStyle(
                                                              color:
                                                                  _orgAccents[
                                                                      2],
                                                              fontSize: 12)),
                                                      for (final entry in row.history.where((entry) =>
                                                          entry['employee'] == id && entry['ended_at'] == null))
                                                        Text(switch ((entry['reporting_policy'] as Map?)?['mode']) {
                                                          'automatic' => 'مدیر مستقیم: خودکار از چارت',
                                                          'manual' => 'مدیر مستقیم: انتخاب دستی',
                                                          _ => 'روش تعیین مدیر: ثبت نشده',
                                                        }),
                                                      if (widget.canManage)
                                                        TextButton.icon(
                                                          onPressed: blocked || !snapshot.hasData || snapshot.hasError ? null
                                                              : () => _report(row, id, employees),
                                                          icon: const Icon(Icons.manage_accounts_outlined),
                                                          label: const Text('تنظیم مدیر مستقیم'),
                                                        ),
                                                      if (widget.canManage)
                                                        TextButton.icon(
                                                          onPressed: blocked || !snapshot.hasData || snapshot.hasError ? null : () => _move(row, id, employees),
                                                          icon: const Icon(Icons.swap_horiz),
                                                          label: const Text('انتقال یا ارتقا'),
                                                        ),
                                                      if (widget.canManage)
                                                        OutlinedButton.icon(
                                                            onPressed: blocked
                                                                ? null
                                                                : () => _end(
                                                                    row, id),
                                                            icon: const Icon(
                                                                Icons
                                                                    .event_busy_outlined,
                                                                size: 18),
                                                            label: const Text(
                                                                'پایان انتساب')),
                                                    ])),
                                          if (widget.canManage)
                                            FilledButton.icon(
                                                onPressed: blocked ||
                                                        loadingUnits || unitsError != null ||
                                                        !activeUnits.contains(row.departmentId) ||
                                                        !snapshot.hasData ||
                                                        snapshot.hasError ||
                                                        row.activeEmployees
                                                                .length >=
                                                            row.capacity
                                                    ? null
                                                    : () async {
                                                        final id = await _pickOrganizationEmployee(
                                                            context,
                                                            employees
                                                                .where((p) => !row
                                                                    .activeEmployees
                                                                    .contains(
                                                                        p.id))
                                                                .toList());
                                                        if (!mounted ||
                                                            id == null ||
                                                            id.isEmpty) {
                                                          return;
                                                        }
                                                        await _report(row, id, employees);
                                                      },
                                                icon: const Icon(
                                                    Icons.person_add_alt_1,
                                                    size: 19),
                                                label: const Text(
                                                    'انتساب پرسنل جدید')),
                                          if (row.activeEmployees.length >=
                                              row.capacity)
                                            const Text(
                                                'ظرفیت جایگاه تکمیل است.',
                                                style: TextStyle(fontSize: 12)),
                                        ],
                                      ])),
                              if (widget.embedded) ...[
                                const Text('تاریخ شروع هنگام ثبت و تاریخ پایان هنگام پایان انتساب در سوابق نگهداری می‌شود.',
                                  style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
                                OutlinedButton(onPressed: saving ? null : widget.onClose, child: const Text('بستن انتساب')),
                              ] else const _OrgTabFooter(),
                            ]);
                      });
        if (widget.embedded) return body;
        return PopScope(canPop: !saving, child: _OrgSheetTheme(child: Scaffold(
          backgroundColor: _orgCanvas,
          appBar: const _OrganizationReferenceHeader(title: 'انتساب پرسنل', form: true),
          body: body)));
      });
}

const _movementLabels = {
  'assign': 'شروع انتساب', 'end': 'پایان انتساب',
  'transfer': 'انتقال', 'promotion': 'ارتقا',
};

class _OrganizationMovementDialog extends StatefulWidget {
  const _OrganizationMovementDialog({required this.destination});
  final String destination;

  @override
  State<_OrganizationMovementDialog> createState() => _OrganizationMovementDialogState();
}

class _OrganizationMovementDialogState extends State<_OrganizationMovementDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  final _today = DateTime.now().toIso8601String().substring(0, 10);
  late final _date = TextEditingController(text: _today);
  String _kind = 'transfer';
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    _date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('انتقال یا ارتقای پرسنل'),
    content: SingleChildScrollView(
      child: Form(key: _form, child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('جایگاه مقصد: ${widget.destination}'),
          DropdownButtonFormField<String>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'نوع تغییر'),
            items: [
              for (final option in ['transfer', 'promotion'])
                DropdownMenuItem(value: option, child: Text(_movementLabels[option]!)),
            ],
            onChanged: (value) => setState(() => _kind = value ?? 'transfer'),
          ),
          AsoudFormDateField(controller: _date, label: 'تاریخ مؤثر انتساب', required: true),
          AppTextField(controller: _reason, label: 'دلیل تغییر', maxLines: 2),
          if (_error case final message?)
            Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      )),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: () {
        if (!_form.currentState!.validate()) return;
        if (_date.text.compareTo(_today) > 0 || _reason.text.trim().isEmpty) {
          setState(() => _error = 'دلیل تغییر و تاریخ امروز یا پیش از آن را مشخص کنید.');
          return;
        }
        Navigator.pop(context, <String, dynamic>{
          'kind': _kind, 'effective_date': _date.text, 'reason': _reason.text.trim(),
        });
      }, child: const Text('ثبت تغییر انتساب')),
    ],
  );
}

class _OrganizationReportingDialog extends StatefulWidget {
  const _OrganizationReportingDialog({required this.employee, required this.employees,
      required this.adding, required this.suggestion, this.effectiveDate});
  final String employee, suggestion;
  final String? effectiveDate;
  final bool adding;
  final List<OrganizationEmployee> employees;

  @override
  State<_OrganizationReportingDialog> createState() => _OrganizationReportingDialogState();
}

class _OrganizationReportingDialogState extends State<_OrganizationReportingDialog> {
  final form = GlobalKey<FormState>();
  final reason = TextEditingController();
  late final date = TextEditingController(text: widget.effectiveDate ?? DateTime.now().toIso8601String().substring(0, 10));
  String mode = 'automatic', manager = '';
  String? error;

  @override
  void dispose() {
    reason.dispose();
    date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('مدیر مستقیم'),
    content: SingleChildScrollView(child: Form(key: form, child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        Text('پیشنهاد چارت: ${widget.suggestion}'),
        DropdownButtonFormField<String>(
          initialValue: mode,
          items: const [
            DropdownMenuItem(value: 'automatic', child: Text('خودکار از چارت')),
            DropdownMenuItem(value: 'manual', child: Text('انتخاب دستی')),
          ],
          onChanged: (value) => setState(() => mode = value ?? 'automatic'),
        ),
        if (mode == 'manual') ...[
          AppSelectField(
            label: 'مدیر مستقیم', value: manager,
            displayValue: widget.employees.where((p) => p.id == manager).firstOrNull?.displayName,
            onPick: () => showAppOptionSheet(context, title: 'مدیر مستقیم', current: manager,
              searchable: true, options: [
                for (final p in widget.employees.where((p) => p.id != widget.employee))
                  AppOption(p.id, p.displayName),
              ]),
            onChanged: (value) => setState(() => manager = value),
          ),
          AppTextField(controller: reason, label: 'دلیل تغییر', maxLines: 2),
        ],
        if (widget.effectiveDate == null)
          AsoudFormDateField(controller: date, label: 'تاریخ مؤثر تغییر', required: true)
        else
          Text('تاریخ مؤثر تغییر: ${_assignmentDate(widget.effectiveDate)}'),
        if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
    ))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: () {
        if (!form.currentState!.validate()) return;
        if (widget.adding &&
            date.text.compareTo(DateTime.now().toIso8601String().substring(0, 10)) > 0) {
          setState(() => error = 'انتساب جدید با تاریخ آینده از این فرم قابل اعمال نیست.');
          return;
        }
        if (mode == 'manual' && (manager.isEmpty || reason.text.trim().isEmpty)) {
          setState(() => error = 'مدیر و دلیل تغییر را مشخص کنید.');
          return;
        }
        Navigator.pop(context, <String, dynamic>{
          'employee': widget.employee, 'mode': mode, 'effective_date': date.text,
          if (mode == 'manual') 'manager': manager,
          'reason': reason.text.trim(),
        });
      }, child: const Text('ثبت انتساب')),
    ],
  );
}
