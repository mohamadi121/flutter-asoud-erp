part of 'organization_page.dart';

class _OrganizationInlineEditor extends StatefulWidget {
  const _OrganizationInlineEditor(
      {super.key,
      required this.action,
      required this.unit,
      required this.units,
      this.position,
      this.root = false,
      this.rootPosition,
      this.detailsMode = false,
      this.standalone = false,
      this.initialParent,
      this.background,
      required this.onBusy,
      required this.onCancel,
      required this.onSaved});
  final _OrgEdit action;
  final Map<String, dynamic> unit;
  final List<Map<String, dynamic>> units;
  final OrgPosition? position;
  final bool root;
  final OrgPosition? rootPosition;
  final bool detailsMode;
  final bool standalone;
  final String? initialParent;
  final Color? background;
  final ValueChanged<bool> onBusy;
  final Future<void> Function() onCancel;
  final Future<void> Function(String?, String?) onSaved;
  @override
  State<_OrganizationInlineEditor> createState() =>
      _OrganizationInlineEditorState();
}

class _OrganizationInlineEditorState extends State<_OrganizationInlineEditor> {
  final form = GlobalKey<FormState>();
  late final sourceUnit = Map<String, dynamic>.of(widget.unit);
  late final title = TextEditingController(
      text: widget.position?.displayTitle ??
          (widget.action == _OrgEdit.addUnit ||
                  widget.action == _OrgEdit.addPosition
              ? ''
              : organizationUnitLabel(sourceUnit)));
  late final capacity =
      TextEditingController(text: '${widget.position?.capacity ?? 1}');
  late final duties =
      TextEditingController(text: widget.position?.duties ?? '');
  late final description = TextEditingController(text: widget.action == _OrgEdit.addUnit ? '' : '${sourceUnit['description'] ?? ''}');
  late String parent = isPosition
      ? widget.position?.parent ?? widget.initialParent ?? (cubit.state.snapshot.rows.where((r) => r.parent.isEmpty).length == 1
          ? cubit.state.snapshot.rows.singleWhere((r) => r.parent.isEmpty).code : '')
      : '${sourceUnit['parent_department'] ?? ''}';
  late String destination =
      widget.position?.departmentId ?? (widget.root ? widget.rootPosition?.departmentId ?? '' : '${sourceUnit['name']}');
  late String? designationId = widget.position?.designationId;
  Map<String, String> designations = {};
  List<Map<String, dynamic>> legacyDesignations = [];
  List<String> designationTemplates = const [];
  bool loadingDesignations = false, canAddDesignation = false;
  String? designationError;
  late bool group = widget.action == _OrgEdit.addUnit || sourceUnit['is_group'] == 1;
  late final String initial = fingerprint;
  late final int revision = cubit.state.snapshot.revision;
  late final String code = widget.position?.code ??
      'POS-${List.generate(16, (_) => math.Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  bool saving = false;
  String? error;
  Future<Map<String, dynamic>>? review;
  bool get isPosition => widget.action.index >= _OrgEdit.addPosition.index;
  bool get editingRootPosition =>
      widget.root && widget.position?.parent.isEmpty == true;
  bool get deleting =>
      widget.action == _OrgEdit.deleteUnit ||
      widget.action == _OrgEdit.deletePosition;
  bool get moving =>
      widget.action == _OrgEdit.moveUnit ||
      widget.action == _OrgEdit.movePosition;
  bool get adding =>
      widget.action == _OrgEdit.addUnit ||
      widget.action == _OrgEdit.addPosition;
  String get sourceTitle => widget.root ? widget.rootPosition?.displayTitle ?? 'ریشه ساختار سازمانی' : organizationUnitLabel(sourceUnit);
  String get fingerprint => jsonEncode(
      [title.text, capacity.text, duties.text, description.text, parent, destination, designationId, group]);
  bool get dirty => !deleting && fingerprint != initial;
  OrganizationCubit get cubit => context.read<OrganizationCubit>();
  OrganizationUnitNavigation get nav =>
      OrganizationUnitNavigation(widget.units);
  static const labels = {
    _OrgEdit.addUnit: 'زیرواحد جدید',
    _OrgEdit.editUnit: 'ویرایش مشخصات واحد',
    _OrgEdit.moveUnit: 'جابه‌جایی واحد',
    _OrgEdit.deleteUnit: 'حذف ایمن واحد',
    _OrgEdit.addPosition: 'جایگاه جدید',
    _OrgEdit.editPosition: 'ویرایش جایگاه سازمانی',
    _OrgEdit.movePosition: 'جابه‌جایی جایگاه',
    _OrgEdit.deletePosition: 'حذف ایمن جایگاه',
  };
  @override
  void initState() {
    super.initState();
    initial;
    revision;
    code;
    if (deleting) {
      review = _review();
    }
    if (isPosition && !deleting && !moving) _loadDesignations();
  }

  Future<void> _loadDesignations() async {
    setState(() { loadingDesignations = true; designationError = null; });
    try {
      final values = await cubit.repository.designationOptions(cubit.company);
      if (mounted) {
        setState(() {
          designations = {
            for (final row in (values['designations'] as List? ?? const []).whereType<Map>())
              if (row['name'] is String && row['designation_name'] is String)
                row['name'] as String: row['designation_name'] as String,
          };
          designationTemplates = (values['templates'] as List? ?? const []).whereType<String>().toList();
          canAddDesignation = values['can_add'] == true;
          legacyDesignations = (values['legacy'] as List? ?? const []).whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row)).toList();
        });
      }
    } catch (e) {
      if (mounted) setState(() => designationError = failureMessage(e));
    } finally {
      if (mounted) setState(() => loadingDesignations = false);
    }
  }

  Future<void> _addDesignation() async {
    if (saving) return;
    final value = await showDialog<String>(context: context,
        builder: (_) => _OrganizationDesignationDialog(templates: designationTemplates));
    if (!mounted || value == null) return;
    setState(() { saving = true; error = null; });
    widget.onBusy(true);
    try {
      final (id, label) = await cubit.repository.addDesignation(cubit.company, value);
      if (!mounted) return;
      setState(() { designations[id] = label; designationId = id; });
      await _loadDesignations();
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => saving = false);
      widget.onBusy(false);
    }
  }

  Future<Map<String, dynamic>> _review() => isPosition
      ? cubit.repository.previewDeletePosition(cubit.company, code, revision)
      : cubit.repository.previewDeleteUnit(cubit.company,
          '${sourceUnit['name']}', '${sourceUnit['modified']}');

  @override
  void dispose() {
    title.dispose();
    capacity.dispose();
    duties.dispose();
    description.dispose();
    super.dispose();
  }

  Future<bool> submit() async {
    if (saving || cubit.state.busy) return false;
    if (widget.action == _OrgEdit.addUnit && !widget.root && sourceUnit['is_group'] != 1) {
      setState(() => error = 'ابتدا پذیرش زیرواحد را در مشخصات واحد بالادستی فعال کنید.');
      return false;
    }
    if (!deleting && !(form.currentState?.validate() ?? false)) return false;
    setState(() {
      saving = true;
      error = null;
    });
    widget.onBusy(true);
    try {
      if (deleting) {
        final result = await _review();
        if (!mounted) return false;
        if (result['can_delete'] != true) {
          throw FormatException(
              (result['blockers'] as List? ?? ['حذف مجاز نیست.']).join('\n'));
        }
        final yes = await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
                  title:
                      Text(isPosition ? 'تأیید حذف جایگاه' : 'تأیید حذف واحد'),
                  content: Text(
                      '«${widget.position?.displayTitle ?? organizationUnitLabel(sourceUnit)}» حذف شود؟ سوابق مرتبط حذف نمی‌شوند.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('انصراف')),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: AsoudColors.danger),
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const Text('تأیید حذف'))
                  ],
                ));
        if (yes != true || !mounted) return false;
      }
      String? newId;
      if (isPosition) {
        if (cubit.state.snapshot.revision != revision ||
            cubit.state.snapshot.server != null) {
          throw const FormatException(
              'ساختار تغییر کرده است؛ فرم را با اطلاعات تازه باز کنید.');
        }
        final rows = cubit.state.snapshot.rows;
        final existing = rows.where((r) => r.code == code).firstOrNull;
        if (!adding && existing == null) {
          throw const FormatException('این جایگاه دیگر در دسترس نیست.');
        }
        if (widget.position != null &&
            existing != null &&
            jsonEncode(existing.toJson()) !=
                jsonEncode(widget.position!.toJson()) &&
            !cubit.state.snapshot.rejected) {
          throw const FormatException(
              'جایگاه هم‌زمان تغییر کرده است؛ دوباره بررسی کنید.');
        }
        final base = widget.position ??
            OrgPosition(
                code: code,
                title: '',
                departmentId: widget.root ? '' : '${sourceUnit['name']}',
                department: widget.root ? '' : '${sourceUnit['department_name']}',
                occupants: const []);
        final updated = base.copyWith(
          title: organizationEditedTitle(title.text, widget.position?.title ?? ''),
          parent: parent,
          capacity: int.parse(toLatinDigits(capacity.text.trim())),
          duties: duties.text.trim(),
          departmentId: moving || widget.root ? destination : base.departmentId,
          designationId: designationId,
          department: moving || widget.root
              ? (destination == base.departmentId ? base.department :
                  '${nav.byId(destination)?['department_name'] ?? ''}')
              : base.department,
          occupants: base.activeEmployees,
        );
        final next = [
          for (final row in rows)
            if (row.code != code) row else if (!deleting) updated,
          if (adding && existing == null) updated
        ];
        validateOrganization(next);
        if (!await cubit.save(next)) {
          throw FormatException(cubit.state.error ?? 'ذخیره تأیید نشد.');
        }
      } else if (deleting) {
        await cubit.repository.deleteUnit(cubit.company,
            '${sourceUnit['name']}', '${sourceUnit['modified']}');
      } else {
        final saved = await cubit.repository.saveUnit(cubit.company, {
          if (!adding) 'name': sourceUnit['name'],
          if (!adding) 'modified': sourceUnit['modified'],
          'title': organizationEditedTitle(title.text, adding ? '' : '${sourceUnit['department_name']}'),
          if (!moving && description.text.trim() !=
              (adding ? '' : '${sourceUnit['description'] ?? ''}'.trim()))
            'description': description.text.trim(),
          'parent': adding
              ? (widget.standalone ? parent : widget.root ? '' : sourceUnit['name'])
              : moving
                  ? parent
                  : sourceUnit['parent_department'] ?? '',
          'is_group': adding && !widget.standalone ? true : group,
        });
        if (adding) newId = saved['name']?.toString();
      }
      if (!isPosition) await cubit.load();
      if (!mounted) return true;
      _orgMessage(
          context,
          cubit.state.snapshot.pending
              ? 'تغییرات محلی ذخیره شد؛ تأیید سرور در انتظار است.'
              : 'تغییرات ذخیره شد.');
      await widget.onSaved(
          newId,
          deleting && !isPosition
              ? sourceUnit['parent_department'] as String?
              : null);
      return true;
    } catch (e) {
      if (mounted) {
        setState(
            () => error = e is FormatException ? e.message : failureMessage(e));
      }
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
      widget.onBusy(false);
    }
  }

  Set<String> get excludedPositions {
    final result = <String>{code};
    var changed = true;
    while (changed) {
      final size = result.length;
      for (final row in cubit.state.snapshot.rows) {
        if (result.contains(row.parent)) result.add(row.code);
      }
      changed = result.length != size;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => _OrgPanel(form: true, background: widget.background, children: [
        Row(children: [
          const AsoudIconBox(icon: Icons.edit_outlined, size: 34, color: Color(0xff448fff)),
          const SizedBox(width: 8),
          Expanded(
              child: Text(widget.action == _OrgEdit.addUnit ? 'ایجاد زیرواحد' : widget.action == _OrgEdit.addPosition ? 'افزودن جایگاه' : labels[widget.action]!,
                  style: const TextStyle(fontWeight: FontWeight.bold))),
          IconButton(
              tooltip: 'بستن فرم',
              onPressed: saving ? null : widget.onCancel,
              icon: const Icon(Icons.close, size: 18)),
        ]),
        Text(widget.position?.displayTitle ?? sourceTitle,
            style: const TextStyle(fontSize: 12, color: Color(0xff7d8798))),
        const SizedBox(height: 14),
        if (deleting)
          FutureBuilder<Map<String, dynamic>>(
              future: review,
              builder: (context, snapshot) => Column(children: [
                    if (snapshot.connectionState != ConnectionState.done)
                      const LinearProgressIndicator(),
                    if (snapshot.hasError) ...[
                      Text(failureMessage(snapshot.error)),
                      TextButton(
                          onPressed: saving
                              ? null
                              : () => setState(() => review = _review()),
                          child: const Text('بررسی دوباره'))
                    ],
                    if (snapshot.hasData) ...[
                      Text(snapshot.data!['can_delete'] == true
                          ? 'وابستگی مسدودکننده پیدا نشد؛ هنگام حذف دوباره بررسی می‌شود.'
                          : (snapshot.data!['blockers'] as List? ?? [])
                              .join('\n')),
                      const SizedBox(height: 12),
                      FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: AsoudColors.danger),
                          onPressed:
                              saving || snapshot.data!['can_delete'] != true
                                  ? null
                                  : submit,
                          child: const Text('حذف با تأیید نهایی')),
                    ],
                  ]))
        else
          Form(
              key: form,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!moving) ...[
                      AppTextField(
                          key: const ValueKey('focus-editor-title'),
                          controller: title,
                          hintLocales: const [Locale('fa')],
                          rounded: true,
                          hint: 'عنوان را وارد کنید',
                          enabled: !saving,
                          label: isPosition ? 'عنوان جایگاه' : 'عنوان واحد',
                          required: true,
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'عنوان الزامی است.'
                              : null),
                      const SizedBox(height: 14),
                    ],
                    if (isPosition) ...[
                      if (!moving) ...[
                        if (loadingDesignations) const LinearProgressIndicator(),
                        if (designationError != null) ...[
                          Text(designationError!),
                          TextButton(onPressed: saving || loadingDesignations ? null : _loadDesignations,
                              child: const Text('بازخوانی سمت‌ها')),
                        ],
                        AppSelectField(
                          label: 'سمت (عنوان شغلی)',
                          value: designationId ?? '',
                          displayValue: designations[designationId] ??
                              ((designationId ?? '').isEmpty ? 'بدون سمت' : 'سمت فعلی (حفظ می‌شود)'),
                          enabled: !saving && !loadingDesignations && designationError == null,
                          onPick: () => showAppOptionSheet(context, title: 'سمت (عنوان شغلی)',
                            current: designationId ?? '', searchable: true, options: [
                              const AppOption('', 'بدون عنوان پایه'),
                              for (final item in designations.entries) AppOption(item.key, item.value),
                            ]),
                          onChanged: (value) => setState(() => designationId = value),
                        ),
                        if (!loadingDesignations && designationError == null && designations.isEmpty)
                          const Text('هنوز سمتی برای این دفتر ثبت نشده است.'),
                        if (canAddDesignation)
                          TextButton.icon(onPressed: saving || loadingDesignations ? null : _addDesignation,
                              icon: const Icon(Icons.add), label: const Text('تعریف عنوان شغلی')),
                        if (legacyDesignations.isNotEmpty)
                          TextButton(onPressed: saving || loadingDesignations ? null : () async {
                            final saved = await showDialog<bool>(context: context, builder: (_) =>
                              _LegacyDesignationReview(rows: legacyDesignations, titles: designations,
                                save: (changes, token) => cubit.repository.correctDesignations(
                                  cubit.company, changes, previewToken: token)));
                            if (mounted && saved == true) await _loadDesignations();
                          }, child: const Text('بررسی و اصلاح عناوین قدیمی')),
                      ],
                      if (moving) ...[
                        _fixed('واحد مبدأ', organizationUnitLabel(sourceUnit)),
                        const SizedBox(height: 14),
                      ],
                      if (moving || widget.root)
                        AppSelectField(
                            key: const ValueKey('focus-editor-unit'),
                            rounded: true,
                            value: destination,
                            label: moving ? 'واحد مقصد' : 'واحد سازمانی مربوط',
                            hint: !adding && widget.position?.parent.isEmpty == true
                                ? 'ریشه ساختار سازمانی (بدون واحد مستقل)'
                                : 'انتخاب واحد سازمانی',
                            displayValue: _nullableOrgUnitLabel(nav.byId(destination)) ??
                                (destination.isEmpty ? 'ریشه ساختار سازمانی (بدون ارتباط با واحد)' : 'واحد در دسترس نیست'),
                            enabled: !saving,
                            onPick: () => _pickOrganizationBranch(context,
                                title: moving ? 'واحد مقصد' : 'واحد سازمانی مربوط',
                                current: destination,
                                emptyLabel: !moving && widget.position?.parent.isEmpty == true
                                    ? 'ریشه ساختار سازمانی (بدون واحد مستقل)' : null,
                                nodes: [
                                  ...widget.units
                                    .where((u) => u['disabled'] != 1)
                                    .map((u) => _OrgBranchOption(
                                        '${u['name']}',
                                        '${u['parent_department'] ?? ''}',
                                        organizationUnitLabel(u)))
                                    ]),
                            validator: (value) => adding && nav.byId(value) == null ? 'واحد سازمانی مربوط را انتخاب کنید.' : null,
                            onChanged: (v) => setState(() => destination = v))
                      else
                        _fixed('واحد سازمانی مربوط',
                            organizationUnitLabel(sourceUnit)),
                      const SizedBox(height: 14),
                      if (!adding || widget.detailsMode || widget.root) AppSelectField(
                          key: const ValueKey('focus-editor-parent'),
                          rounded: true,
                          value: parent,
                          label: 'جایگاه بالادستی',
                          hint: 'جایگاه اصلی / بدون بالادست',
                          enabled: !saving && !editingRootPosition,
                          displayValue: cubit.state.snapshot.rows
                                  .where((r) => r.code == parent)
                                  .firstOrNull
                                  ?.displayTitle ??
                              (parent.isEmpty
                                  ? 'جایگاه اصلی / بدون بالادست'
                                  : 'جایگاه در دسترس نیست'),
                          onPick: () => _pickOrganizationBranch(context,
                                  title: 'جایگاه بالادستی',
                                  current: parent,
                                  emptyLabel: 'جایگاه اصلی / بدون بالادست',
                                  nodes: [
                                    ...cubit.state.snapshot.rows
                                        .where((r) =>
                                            !excludedPositions.contains(r.code))
                                        .map((r) => _OrgBranchOption(r.code,
                                            r.parent, r.displayTitle, r.displayDepartment)),
                                  ]),
                          onChanged: (v) => setState(() => parent = v)),
                      if (moving)
                        const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                                'انتساب‌ها و سوابق حفظ می‌شوند. بالادست جایگاه فقط طبق انتخاب همین فرم تغییر می‌کند؛ واحد جابه‌جا نمی‌شود.')),
                      if (!moving) ...[
                        const SizedBox(height: 14),
                        AppTextField(
                            key: const ValueKey('focus-editor-capacity'),
                            controller: capacity,
                            hintLocales: const [Locale('en')],
                            rounded: true,
                            enabled: !saving,
                            keyboardType: TextInputType.number,
                            label: 'ظرفیت جایگاه',
                            required: true,
                            validator: (v) {
                              final n =
                                  int.tryParse(toLatinDigits(v?.trim() ?? ''));
                              return n == null || n < 1
                                  ? 'ظرفیت باید عدد صحیح مثبت باشد.'
                                  : n <
                                          (widget.position?.activeEmployees
                                                  .length ??
                                              0)
                                      ? 'ظرفیت کمتر از تعداد متصدیان فعال مجاز نیست.'
                                      : null;
                            }),
                        const SizedBox(height: 14),
                        AppTextField(
                            key: const ValueKey('focus-editor-duties'),
                            controller: duties,
                            labelOutside: true,
                            hintLocales: const [Locale('fa')],
                            enabled: !saving,
                            minLines: 3,
                            maxLines: 5,
                            label: 'توضیحات یا شرح وظایف (اختیاری)',
                            hint: !adding && duties.text.isEmpty ? 'شرح وظایفی ثبت نشده است' : 'توضیحات را وارد کنید'),
                      ],
                    ] else if (moving) ...[
                      _fixed(
                          'واحد بالادستی فعلی',
                          _nullableOrgUnitLabel(nav.byId(sourceUnit['parent_department']
                                      as String?)) ??
                              'ریشه بالادستی'),
                      const SizedBox(height: 14),
                      AppSelectField(
                          value: parent,
                          label: 'واحد بالادستی جدید',
                          enabled: !saving,
                          displayValue: _nullableOrgUnitLabel(nav.byId(parent)) ??
                              (parent.isEmpty
                                  ? 'سطح اصلی سازمان'
                                  : 'ریشه بالادستی'),
                          onPick: () => showAppOptionSheet(context,
                                  title: 'انتقال زیرشاخه به',
                                  current: parent,
                                  searchable: true,
                                  options: [
                                    const AppOption('', 'سطح اصلی سازمان'),
                                    ...widget.units
                                        .where((u) =>
                                            !nav
                                                .subtree(
                                                    '${sourceUnit['name']}')
                                                .contains(u['name']) &&
                                            u['disabled'] != 1 &&
                                            u['is_group'] == 1)
                                        .map((u) => AppOption(
                                            '${u['name']}',
                                            nav
                                                .path('${u['name']}')
                                                .map((v) => organizationUnitLabel(v))
                                                .join(' / '))),
                                  ]),
                          onChanged: (v) => setState(() => parent = v)),
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                              'کل زیرشاخه همراه واحد منتقل می‌شود. جایگاه‌ها، انتساب‌ها و سوابق حفظ می‌شوند و روابط گزارش‌دهی جایگاه‌ها تغییر نمی‌کند.')),
                    ] else ...[
                      if (adding && widget.standalone)
                        AppSelectField(
                          value: parent, label: 'واحد بالادستی', enabled: !saving,
                          displayValue: _nullableOrgUnitLabel(nav.byId(parent)) ?? 'سطح اصلی سازمان',
                          onPick: () => showAppOptionSheet(context, title: 'واحد بالادستی',
                            current: parent, searchable: true, options: [
                              const AppOption('', 'سطح اصلی سازمان'),
                              for (final u in widget.units.where((u) => u['disabled'] != 1 && u['is_group'] == 1))
                                AppOption('${u['name']}', organizationUnitLabel(u)),
                            ]),
                          onChanged: (value) => setState(() => parent = value),
                        )
                      else _fixed(
                          'واحد بالادستی',
                          adding
                              ? sourceTitle
                              : _nullableOrgUnitLabel(nav.byId(parent)) ??
                                  'ریشه بالادستی'),
                      if ((adding && widget.standalone) || (!adding && (!widget.detailsMode || sourceUnit['is_group'] != 1)))
                        Material(type: MaterialType.transparency, child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: group,
                            title: const Text('پذیرش زیرواحد'),
                            onChanged: saving ||
                                    nav
                                        .children('${sourceUnit['name']}')
                                        .isNotEmpty
                                ? null
                                : (v) => setState(() => group = v))),
                      if (adding && !widget.root && sourceUnit['is_group'] != 1)
                        const Text(
                            'برای افزودن زیرواحد، ابتدا پذیرش زیرواحد را در مشخصات واحد بالادستی فعال کنید.'),
                      const SizedBox(height: 14),
                      AppTextField(key: const ValueKey('focus-editor-description'),
                        labelOutside: true,
                        hintLocales: const [Locale('fa')],
                        controller: description, enabled: !saving, label: 'توضیحات واحد',
                        hint: 'توضیحات را وارد کنید', minLines: 3, maxLines: 5,
                        validator: (value) => (value ?? '').runes.length > 2000 ? 'توضیحات واحد حداکثر ۲۰۰۰ نویسه است.' : null),
                    ],
                    const SizedBox(height: 16),
                    Row(children: [
                      Expanded(
                          child: FilledButton.icon(
                              key: const ValueKey('focus-editor-save'),
                              onPressed: saving ? null : submit,
                              style: FilledButton.styleFrom(backgroundColor: const Color(0xff111111),
                                  minimumSize: const Size(0, 44), shape: const StadiumBorder()),
                              icon: const Icon(Icons.check, size: 17),
                              label: Text(saving
                                  ? 'در حال ذخیره…'
                                  : adding
                                      ? (isPosition ? 'ثبت جدید' : 'ذخیره')
                                      : 'ذخیره تغییرات'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: OutlinedButton(
                              onPressed: saving ? null : widget.onCancel,
                              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), shape: const StadiumBorder()),
                              child: const Text('انصراف')))
                    ]),
                  ])),
        if (error != null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!,
                  style: const TextStyle(color: AsoudColors.danger))),
      ]);

  Widget _fixed(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xff7d8798))),
        const SizedBox(height: 6),
        Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(color: const Color(0xfff2f5fa), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
            const Icon(Icons.lock_outline, size: 14, color: Color(0xff9facbf))])),
      ]);
}

class _OrganizationDesignationDialog extends StatefulWidget {
  const _OrganizationDesignationDialog({required this.templates});
  final List<String> templates;
  @override
  State<_OrganizationDesignationDialog> createState() => _OrganizationDesignationDialogState();
}

class _OrganizationDesignationDialogState extends State<_OrganizationDesignationDialog> {
  final title = TextEditingController();
  @override
  void dispose() { title.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تعریف عنوان شغلی برای دفتر'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: title, maxLength: 100,
          decoration: const InputDecoration(labelText: 'عنوان فارسی'),
          onChanged: (_) => setState(() {})),
      Wrap(spacing: 4, children: [
        for (final item in widget.templates)
          ChoiceChip(label: Text(item), selected: item == title.text,
              onSelected: (_) => setState(() => title.text = item)),
      ]),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: title.text.trim().isEmpty ? null : () => Navigator.pop(context, title.text.trim()),
          child: const Text('ثبت عنوان')),
    ],
  );
}

class _OrgBranchOption {
  const _OrgBranchOption(this.id, this.parent, this.title, [this.subtitle = '']);
  final String id, parent, title, subtitle;
}

Future<String?> _pickOrganizationBranch(BuildContext context, {
  required String title,
  required String current,
  required List<_OrgBranchOption> nodes,
  String? emptyLabel,
}) {
  final ids = nodes.map((node) => node.id).toSet();
  final path = <_OrgBranchOption>[];
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(builder: (context, update) {
      final branch = path.lastOrNull;
      final children = nodes.where((node) => branch == null
          ? node.parent.isEmpty || !ids.contains(node.parent)
          : node.parent == branch.id && !path.any((step) => step.id == node.id));
      return Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .58,
          child: Column(children: [
            ListTile(
              leading: const AsoudIconBox(icon: Icons.account_tree_outlined, color: AsoudColors.primary, size: 36),
              title: Text(branch?.title ?? title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: branch == null ? null : Text([title, ...path.map((step) => step.title)].join(' / ')),
              trailing: IconButton(
                tooltip: branch == null ? 'بستن' : 'بازگشت به شاخهٔ بالادست',
                icon: Icon(branch == null ? Icons.close : Icons.arrow_back),
                onPressed: () {
                  if (branch == null) {
                    Navigator.pop(sheet);
                  } else {
                    update(() { path.removeLast(); });
                  }
                },
              ),
            ),
            if (branch != null)
              FilledButton(onPressed: () => Navigator.pop(sheet, branch.id),
                child: const Text('انتخاب همین مورد')),
            Expanded(child: ListView(
              key: ValueKey(branch?.id),
              padding: const EdgeInsets.all(12),
              children: [
                if (branch == null && emptyLabel != null)
                  ListTile(title: Text(emptyLabel), key: const ValueKey('option-'),
                    selected: current.isEmpty,
                    onTap: () => Navigator.pop(sheet, '')),
                if (children.isEmpty)
                  const ListTile(title: Text('گزینه‌ای در این شاخه وجود ندارد.')),
                for (final node in children)
                  Card(child: ListTile(
                    key: ValueKey('option-${node.id}'),
                    leading: const Icon(Icons.account_tree_outlined, color: AsoudColors.primary),
                    title: Text(node.title),
                    subtitle: node.subtitle.isEmpty ? null : Text(node.subtitle),
                    selected: node.id == current,
                    trailing: Icon(nodes.any((child) => child.parent == node.id)
                        ? Icons.chevron_left : node.id == current ? Icons.check : Icons.circle_outlined),
                    onTap: () {
                      if (nodes.any((child) => child.parent == node.id)) {
                        update(() => path.add(node));
                      } else {
                        Navigator.pop(sheet, node.id);
                      }
                    },
                  )),
              ],
            )),
          ]),
        )),
      );
    }),
  );
}


class _LegacyDesignationReview extends StatefulWidget {
  const _LegacyDesignationReview({required this.rows, required this.titles, required this.save});
  final List<Map<String, dynamic>> rows;
  final Map<String, String> titles;
  final Future<Map<String, dynamic>> Function(List<Map<String, dynamic>>, String?) save;
  @override
  State<_LegacyDesignationReview> createState() => _LegacyDesignationReviewState();
}

class _LegacyDesignationReviewState extends State<_LegacyDesignationReview> {
  late final fields = {for (final row in widget.rows) '${row['name']}': TextEditingController()};
  bool confirmed = false, saving = false;
  String? error;
  Map<String, dynamic>? preview;
  void invalidate() => setState(() { preview = null; confirmed = false; });
  @override
  void dispose() { for (final field in fields.values) { field.dispose(); } super.dispose(); }
  Future<void> save() async {
    if (saving || preview != null && !confirmed) return;
    final changes = <Map<String, dynamic>>[for (final row in widget.rows)
      if ((row['can_replace'] == true || row['can_correct'] == true) && fields['${row['name']}']!.text.trim().isNotEmpty)
        {'name': '${row['name']}', 'previous': '${row['designation_name']}',
          'title': fields['${row['name']}']!.text.trim(), 'replace': row['can_replace'] == true}];
    if (changes.isEmpty) { setState(() => error = 'عنوان فارسی حداقل یک ردیف را وارد کنید.'); return; }
    setState(() { saving = true; error = null; });
    try {
      final result = await widget.save(changes, preview?['preview_token'] as String?);
      if (!mounted) return;
      if (preview != null) { Navigator.pop(context, true); }
      else { setState(() => preview = result); }
    } catch (failure) { if (mounted) setState(() { error = failureMessage(failure); preview = null; confirmed = false; }); }
    finally { if (mounted) setState(() => saving = false); }
  }
  @override
  Widget build(BuildContext context) => PopScope(canPop: !saving, child: AlertDialog(
    title: const Text('اصلاح عنوان‌های قدیمی'),
    content: SizedBox(width: 390, child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        const Text('عنوان فارسی موجود را انتخاب یا عنوان جدید وارد کنید. فقط ارجاعات دفتر فعال منتقل می‌شوند؛ عنوان مبدأ و سوابق تاریخی حفظ می‌شوند.'),
        for (final row in widget.rows) Padding(padding: const EdgeInsets.only(top: 12), child:
          row['can_replace'] == true || row['can_correct'] == true ? Column(children: [
            AppTextField(controller: fields['${row['name']}'], enabled: !saving,
              onChanged: (_) => invalidate(), label: '${row['designation_name']}', hint: 'عنوان فارسی تأییدشده'),
            if (widget.titles.isNotEmpty) TextButton(onPressed: saving ? null : () async {
              final selected = await showAppOptionSheet(context, title: 'عنوان فارسی موجود', searchable: true,
                options: [for (final item in widget.titles.entries) AppOption(item.key, item.value)]);
              if (selected != null && mounted) { fields['${row['name']}']!.text = widget.titles[selected]!; invalidate(); }
            }, child: const Text('انتخاب عنوان موجود')),
          ]) : Text('${row['designation_name']}؛ ${row['reason']}')),
        if (preview != null) ...[
          for (final row in (preview!['changes'] as List? ?? const []).whereType<Map>())
            ListTile(title: Text('${row['source']} ← ${row['target']}'),
              subtitle: Text('پرسنل: ${toPersianDigits(row['employees'])} · سمت‌های چارت: ${toPersianDigits(row['positions'])}')),
          CheckboxListTile(value: confirmed, onChanged: saving ? null : (value) => setState(() => confirmed = value == true),
            title: const Text('انتقال ارجاعات این دفتر طبق پیش‌نمایش را تأیید می‌کنم')),
        ],
        if (error != null) Text(error!),
      ]))),
    actions: [TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: saving || preview != null && !confirmed ? null : save,
        child: Text(preview == null ? 'پیش‌نمایش اصلاحات' : 'ثبت اصلاحات'))],
  ));
}
