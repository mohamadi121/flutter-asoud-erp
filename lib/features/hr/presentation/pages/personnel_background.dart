part of 'personnel_page.dart';

const _backgroundFields = {
  _PersonnelBackground.education: {
    'qualification': 'مقطع تحصیلی',
    'school': 'دانشگاه یا مرکز آموزشی',
    'major': 'رشته',
    'year_of_passing': 'سال فراغت از تحصیل',
    'start_year': 'سال شمسی شروع',
    'study_status': 'وضعیت تحصیل',
    'grade': 'معدل یا نمره',
    'grade_scale': 'مقیاس نمره',
    'document_id': 'مدرک پرونده',
  },
  _PersonnelBackground.work: {
    'company': 'محل کار',
    'designation': 'عنوان شغلی',
    'experience': 'مدت همکاری',
    'address': 'نشانی محل کار',
    'contact': 'تماس محل کار',
  },
  _PersonnelBackground.family: {
    'first_name': 'نام', 'last_name': 'نام خانوادگی', 'relationship': 'نسبت',
    'national_id': 'کد ملی', 'birth_date': 'تاریخ تولد', 'gender': 'جنسیت',
    'dependent': 'تحت تکفل', 'supplementary_status': 'وضعیت بیمه تکمیلی', 'notes': 'توضیحات',
  },
  _PersonnelBackground.supplementary: {
    'provider_id': 'بیمه‌گر', 'policy_number': 'شماره بیمه‌نامه', 'plan': 'طرح',
    'status': 'وضعیت', 'start_date': 'آغاز پوشش', 'end_date': 'پایان پوشش',
    'status_reason': 'دلیل تعلیق یا پایان', 'family_ids': 'افراد تحت پوشش',
  },
};

const _newEducationFields = {'start_year', 'study_status', 'grade_scale', 'document_id'};
const _studyStatuses = {'In Progress': 'در حال تحصیل', 'Completed': 'تکمیل‌شده', 'Discontinued': 'ناتمام'};

Map<String, String> _availableBackgroundFields(_PersonnelBackground section, PersonnelBackground data) => {
  for (final entry in _backgroundFields[section]!.entries)
    if (section != _PersonnelBackground.education || data.extended || !_newEducationFields.contains(entry.key))
      entry.key: entry.value,
};

String _backgroundText(BackgroundRow row, String key, PersonnelBackground data) {
  final value = row.text(key);
  switch (key) {
    case 'relationship': return capText(_relationships[value]);
    case 'gender': return capText(_genderOptions[value]);
    case 'supplementary_status': return capText(_supplementaryStatuses[value]);
    case 'study_status': return capText(_studyStatuses[value]);
    case 'status': return capText(_coverageStatuses[value]);
    case 'dependent': return row.values[key] == null ? capEmpty : value == '1' || value == 'true' ? 'بله' : 'خیر';
    case 'birth_date': case 'start_date': case 'end_date': return capDate(value);
    case 'provider_id': return capText(row.text('provider_label'), fallback: capText(value));
    case 'document_id':
      if (value.isEmpty) return capEmpty;
      return capText(data.documents.where((doc) => doc.id == value).firstOrNull?.text('label'), fallback: 'مدرک پرونده پیوند دارد');
    case 'family_ids':
      final ids = (row.values[key] as List? ?? const []).whereType<String>();
      return capText(data.members.where((member) => ids.contains(member.id)).map((item) => item.text('label')).join('، '));
    case 'year_of_passing':
      return capText(value.isNotEmpty && row.text('passing_year_basis').isEmpty
          ? '${toPersianDigits(value)} · تقویم سابقه مشخص نیست' : toPersianDigits(value));
    case 'start_year': case 'grade': case 'grade_scale': return capText(toPersianDigits(value));
    default: return capText(value);
  }
}

String _educationLevel(String value) => switch (value) {
      'Under Graduate' => 'پیش از کارشناسی',
      'Graduate' => 'کارشناسی',
      'Post Graduate' => 'تحصیلات تکمیلی',
      _ => capText(value),
    };

class _PersonnelBackgroundEditorPage extends StatefulWidget {
  const _PersonnelBackgroundEditorPage(
      {required this.personnelId,
      required this.section,
      required this.repository,
      required this.canEdit,
      this.employeeId,
      this.companyId});

  final String personnelId;
  final String? employeeId, companyId;
  final _PersonnelBackground section;
  final PersonnelFileRepository repository;
  final bool canEdit;

  @override
  State<_PersonnelBackgroundEditorPage> createState() =>
      _PersonnelBackgroundEditorPageState();
}

class _PersonnelBackgroundEditorPageState
    extends State<_PersonnelBackgroundEditorPage> {
  late final initialScope = widget.repository.sessionScope;
  late Future<PersonnelBackground> load = _read();
  bool opening = false;

  Future<PersonnelBackground> _read() async {
    if (initialScope != widget.repository.sessionScope) {
      throw FrappeClient.queueContextChanged;
    }
    final result = await widget.repository
        .background(widget.personnelId, widget.section.key);
    if ((widget.employeeId != null && widget.employeeId != result.employeeId) ||
        (widget.companyId != null && widget.companyId != result.companyId)) {
      throw const ApiException.protocol();
    }
    return result;
  }

  void _reload() {
    final request = _read();
    setState(() {
      load = request;
    });
  }

  Future<void> _edit(PersonnelBackground data, [BackgroundRow? row]) async {
    if (opening || initialScope != widget.repository.sessionScope) return;
    opening = true;
    try {
      final saved = await _openDossierPage<PersonnelBackground>(
        context,
        _BackgroundRowEditor(
                  dossier: widget,
                  data: data,
                  row: row,
                  scope: initialScope,
                ),
      );
      if (mounted && saved != null) {
        setState(() {
          load = Future.value(saved);
        });
      }
    } finally {
      opening = false;
    }
  }

  Future<void> _familySettings(PersonnelBackground data) async {
    if (initialScope != widget.repository.sessionScope) return;
    final saved = await _openDossierPage<PersonnelBackground>(context,
      _PersonnelFamilySettings(dossier: widget, data: data, scope: initialScope));
    if (mounted && saved != null) setState(() => load = Future.value(saved));
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: FutureBuilder<PersonnelBackground>(
            future: load,
            builder: (context, snapshot) {
              final sameScope = initialScope == widget.repository.sessionScope;
              final data = snapshot.data;
              final ready = sameScope &&
                  snapshot.connectionState == ConnectionState.done &&
                  !snapshot.hasError;
              final editable = ready && widget.canEdit && data?.canEdit == true;
              return Scaffold(
                backgroundColor: _canvas,
                appBar: _personnelHeader(context, widget.section.title),
                bottomNavigationBar: editable
                    ? _HrActionBar(
                        label: widget.section == _PersonnelBackground.family ? 'افزودن عضو خانواده' : 'افزودن سابقه',
                        icon: Icons.add,
                        onPressed: () => _edit(data!),
                      )
                    : null,
                body: !sameScope
                    ? const Center(
                        child: ErrorState(
                            failure: FrappeClient.queueContextChanged))
                    : snapshot.connectionState != ConnectionState.done
                        ? const Center(child: CircularProgressIndicator())
                        : snapshot.hasError
                            ? Center(
                                child: ErrorState(
                                    failure: snapshot.error!, onRetry: _reload))
                            : data == null || !data.available
                                ? EmptyState(
                                    icon: Icons.folder_open_outlined,
                                    title: widget.section.title,
                                    description: 'جدول این بخش برای پرونده در دسترس نیست.')
                                : ListView.builder(
                                    padding: const EdgeInsets.all(16),
                                    itemCount: data.rows.length + 1,
                                    itemBuilder: (_, index) {
                                      if (index == 0) {
                                        return Column(children: [
                                        if (widget.section == _PersonnelBackground.family)
                                          _PersonnelFamilySummary(data: data, onEdit: editable ? () => _familySettings(data) : null),
                                        if (widget.section == _PersonnelBackground.education && data.extended)
                                          CapRows(values: {'بالاترین مدرک تکمیل‌شده': capText(data.highest?.text('qualification'))}),
                                        if (data.rows.isEmpty) const Text('سابقه‌ای ثبت نشده است.'),
                                        ]);
                                      }
                                      final row = data.rows[index - 1];
                                      return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            CapRows(values: {
                                              for (final entry in _availableBackgroundFields(widget.section, data).entries)
                                                entry.value: _backgroundText(row, entry.key, data),
                                            }),
                                            if (editable)
                                              Align(
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerEnd,
                                                  child: TextButton.icon(
                                                      onPressed: () =>
                                                          _edit(data, row),
                                                      label: const Text(
                                                          'ویرایش یا حذف سابقه'),
                                                      icon: const Icon(Icons
                                                          .edit_outlined))),
                                          ]);
                                    }),
              );
            }),
      );
}

class _BackgroundRowEditor extends StatefulWidget {
  const _BackgroundRowEditor(
      {required this.dossier, required this.data, this.row, this.scope});
  final _PersonnelBackgroundEditorPage dossier;
  final PersonnelBackground data;
  final BackgroundRow? row;
  final ({int office, int session})? scope;

  @override
  State<_BackgroundRowEditor> createState() => _BackgroundRowEditorState();
}

class _BackgroundRowEditorState extends State<_BackgroundRowEditor> {
  final form = GlobalKey<FormState>();
  late final fields = _availableBackgroundFields(widget.dossier.section, widget.data);
  late var data = widget.data;
  late var original = widget.row;
  late final controllers = {
    for (final key in fields.keys)
      key: TextEditingController(text: _originalValue(original, key)),
  };
  bool busy = false, stale = false, removed = false;
  String? error, requestId, attempted;
  String? qualificationOption;
  String? providerLabel;
  bool get sameScope => widget.scope == widget.dossier.repository.sessionScope;

  String _originalValue(BackgroundRow? row, String key) => switch (key) {
    'family_ids' => jsonEncode(row?.values[key] ?? const []),
    'dependent' => row?.values[key] == true ? '1' : row?.text(key) ?? '',
    _ => row?.text(key) ?? '',
  };

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (busy || stale || removed || !form.currentState!.validate()) return;
    final values = <String, dynamic>{};
    for (final entry in controllers.entries) {
      final text = entry.value.text.trim();
      final value = const {'contact', 'year_of_passing', 'start_year', 'national_id', 'policy_number', 'grade'}.contains(entry.key)
          ? toLatinDigits(text)
          : text;
      if (value != _originalValue(original, entry.key)) {
        values[entry.key] = switch (entry.key) {
          'dependent' => value == '1',
          'family_ids' => jsonDecode(value.isEmpty ? '[]' : value),
          _ => value.isEmpty ? null : value,
        };
      }
    }
    if (qualificationOption != null) {
      values.remove('qualification');
      values['qualification_option'] = qualificationOption;
    }
    if (data.extended && values.containsKey('year_of_passing') && values['year_of_passing'] != null) {
      values['passing_year_basis'] = 'Solar Hijri';
    }
    if (widget.dossier.section == _PersonnelBackground.education && data.extended) {
      final failure = _educationValidation(values);
      if (failure != null) {
        setState(() => error = failure);
        return;
      }
    }
    if (values.isEmpty) {
      if (original != null) {
        Navigator.pop(context);
      } else {
        setState(() => error = 'دست‌کم یک فیلد سابقه را تکمیل کنید.');
      }
      return;
    }
    await _write({
      'operation': original == null ? 'create' : 'update',
      if (original != null) 'id': original!.id,
      'values': values,
    });
  }

  String? _educationValidation(Map<String, dynamic> changes) {
    final study = controllers['study_status']?.text;
    final first = int.tryParse(controllers['start_year']?.text ?? '');
    final completion = int.tryParse(controllers['year_of_passing']?.text ?? '');
    final changeDates = changes.keys.any(
      const {'start_year', 'year_of_passing', 'study_status'}.contains,
    );
    if (changeDates && study == 'Completed' && completion == null) {
      return 'برای سابقهٔ تکمیل‌شده سال فراغت را مشخص کنید.';
    }
    if (changeDates && completion != null &&
        (changes['passing_year_basis'] ?? original?.text('passing_year_basis')) == 'Solar Hijri') {
      if (first != null && completion < first) {
        return 'سال فراغت نمی‌تواند قبل از شروع تحصیل باشد.';
      }
      if (study == 'Completed' && completion > JalaliDate.fromDateTime(DateTime.now()).year) {
        return 'سال فراغت سابقهٔ تکمیل‌شده نمی‌تواند در آینده باشد.';
      }
    }
    final scale = num.tryParse(controllers['grade_scale']?.text ?? '');
    final grade = controllers['grade']?.text.trim() ?? '';
    if (grade.isNotEmpty && scale != null &&
        (changes.containsKey('grade') || changes.containsKey('grade_scale'))) {
      final value = num.tryParse(toLatinDigits(grade));
      if (value == null || !value.isFinite || value < 0 || value > scale) {
        return 'نمره را مطابق مقیاس انتخاب‌شده وارد کنید.';
      }
    }
    return null;
  }

  Future<void> _remove() async {
    if (busy || stale || removed || original == null) return;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('حذف این ردیف سابقه؟'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('انصراف')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('حذف ردیف')),
              ],
            ));
    if (mounted && confirmed == true) {
      await _write({'operation': 'delete', 'id': original!.id});
    }
  }

  Future<void> _write(Map<String, dynamic> change) async {
    if (busy || !sameScope) return;
    final digest = jsonEncode([data.revision, change]);
    if (attempted != digest) {
      attempted = digest;
      requestId = newIdentityRequestId();
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await widget.dossier.repository.saveBackground(
        widget.dossier.personnelId,
        widget.dossier.section.key,
        change: change,
        revision: data.revision,
        requestId: requestId!,
      );
      if (!mounted) return;
      if (saved.employeeId != data.employeeId ||
          saved.companyId != data.companyId) {
        throw const ApiException.protocol();
      }
      Navigator.pop(context, saved);
    } catch (failure) {
      if (mounted) {
        setState(() {
          stale = failure is ApiException &&
              failure.kind == ApiFailureKind.conflict;
          error = failureMessage(failure);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _refresh() async {
    if (busy || !sameScope) return;
    setState(() => busy = true);
    try {
      final next = await widget.dossier.repository
          .background(widget.dossier.personnelId, widget.dossier.section.key);
      if (!mounted) return;
      if (!next.canEdit ||
          next.employeeId != data.employeeId ||
          next.companyId != data.companyId) {
        throw const ApiException(
            kind: ApiFailureKind.forbidden,
            message: 'اجازهٔ ویرایش این پرونده تغییر کرده است.');
      }
      final current = original == null
          ? null
          : next.rows.where((row) => row.id == original!.id).firstOrNull;
      setState(() {
        removed = original != null && current == null;
        if (!removed) {
          for (final key in fields.keys) {
            if (controllers[key]!.text == _originalValue(original, key)) {
              controllers[key]!.text = _originalValue(current, key);
            }
          }
          original = current;
        }
        data = next;
        stale = false;
        error = removed
            ? 'این سابقه در نسخهٔ تازه وجود ندارد.'
            : 'نسخهٔ تازه دریافت شد؛ تغییرات را دوباره بررسی کنید.';
      });
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(String key, String label) {
    final controller = controllers[key]!;
    if (key == 'dependent') {
      return CheckboxListTile(value: controller.text == '1', title: Text(label),
        onChanged: busy ? null : (value) => setState(() => controller.text = value == true ? '1' : '0'));
    }
    if (const {'birth_date', 'start_date', 'end_date'}.contains(key)) {
      return AsoudFormDateField(controller: controller, label: label,
        labelOutside: true, clearable: true, enabled: !busy);
    }
    final catalog = switch (key) {
      'qualification' when data.extended => 'qualification',
      'major' when data.extended => 'field_of_study',
      'school' when data.extended => 'institution',
      'provider_id' => 'insurance_provider',
      _ => null,
    };
    if (catalog != null) {
      return AppSelectField(label: label, labelOutside: true, value: controller.text,
        displayValue: key == 'provider_id' ? providerLabel ?? original?.text('provider_label') : controller.text,
        enabled: !busy, onPick: () async {
          final selected = await _pickDossierOption(context, widget.dossier.repository.client, data.companyId, catalog);
          if (!mounted || selected == null) return null;
          if (key == 'qualification') qualificationOption = selected['id']?.toString();
          if (key == 'provider_id') {
            providerLabel = selected['label']?.toString();
            return selected['id']?.toString();
          }
          return selected['label']?.toString();
        }, onChanged: (value) => setState(() => controller.text = value));
    }
    if (key == 'family_ids') {
      final selected = (jsonDecode(controller.text.isEmpty ? '[]' : controller.text) as List).whereType<String>().toSet();
      return OutlinedButton.icon(icon: const Icon(Icons.group_add_outlined),
        label: Text(selected.isEmpty ? label : '$label · ${toPersianDigits('${selected.length}')} نفر'),
        onPressed: busy || data.members.isEmpty ? null : () async {
          final changed = await showDialog<List<String>>(context: context,
            builder: (context) => StatefulBuilder(builder: (context, update) =>
              AlertDialog(title: Text(label), scrollable: true,
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final row in data.members)
                    CheckboxListTile(value: selected.contains(row.id), title: Text(row.text('label')),
                      onChanged: (value) => update(() { if (value == true) { selected.add(row.id); }
                        else { selected.remove(row.id); } })),
                ]), actions: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
                  FilledButton(onPressed: () => Navigator.pop(context, selected.toList()), child: const Text('تأیید')),
                ])));
          if (changed != null && mounted) setState(() => controller.text = jsonEncode(changed));
        });
    }
    final year = JalaliDate.fromDateTime(DateTime.now()).year;
    final choices = switch (key) {
      'relationship' => _relationships,
      'gender' => _genderOptions,
      'supplementary_status' => _supplementaryStatuses,
      'status' => _coverageStatuses,
      'study_status' => _studyStatuses,
      'grade_scale' => {'20': 'از ۲۰', '100': 'از ۱۰۰', '4': 'از ۴'},
      'document_id' => {for (final row in data.documents) row.id: row.text('label')},
      'start_year' => {for (var index = year; index >= year - 120; index--) '$index': toPersianDigits('$index')},
      'year_of_passing' when data.extended => {
        for (var index = year + 10; index >= year - 120; index--) '$index': toPersianDigits('$index')},
      _ => null,
    };
    if (choices != null) {
      final current = choices[controller.text] ??
          (controller.text.isEmpty ? null : key == 'document_id' ? 'مدرک پیونددار' : toPersianDigits(controller.text));
      return AppSelectField(label: label, labelOutside: true, value: controller.text,
        displayValue: current, enabled: !busy,
        onPick: () => showAppOptionSheet(context, title: label, current: controller.text, searchable: choices.length > 10,
          options: [const AppOption('', 'ثبت نشده'), for (final entry in choices.entries) AppOption(entry.key, entry.value)]),
        onChanged: (value) => setState(() => controller.text = value));
    }
    final digits = const {'year_of_passing', 'contact', 'national_id', 'policy_number', 'grade'}.contains(key);
    return AppTextField(label: label, labelOutside: true, controller: controller, enabled: !busy,
      keyboardType: key == 'contact' ? TextInputType.phone
          : digits && key != 'policy_number' ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      ltr: digits, maxLines: const {'notes', 'status_reason'}.contains(key) ? 3 : 1,
      validator: key == 'year_of_passing' ? (value) {
        final text = toLatinDigits((value ?? '').trim());
        return text.isEmpty || RegExp(r'^\d{1,4}$').hasMatch(text) && int.parse(text) > 0
            ? null : 'سال معتبر وارد کنید.';
      } : key == 'national_id' ? (value) => IdentityValidators.nationalId(toLatinDigits(value ?? '')) : null);
  }

  @override
  Widget build(BuildContext context) {
    final title = original == null ? 'افزودن سابقه' : 'ویرایش سابقه';
    if (!sameScope) {
      return Scaffold(
          appBar: _personnelHeader(context, title),
          body: const Center(
              child: ErrorState(failure: FrappeClient.queueContextChanged)));
    }
    return AsoudFormPage(
        title: title,
        header: _personnelHeader(context, title),
        formKey: form,
        onSave: _save,
        onCancel: () => Navigator.pop(context),
        error: error,
        saving: busy,
        canSave: !stale && !removed,
        children: [
          if (stale)
            TextButton(
                onPressed: busy ? null : _refresh,
                child: const Text('دریافت نسخهٔ تازه')),
          AsoudFormSection(
              title: widget.dossier.section.title,
              collapsible: false,
              children: [for (final entry in fields.entries) _field(entry.key, entry.value)]),
          if (original != null && !removed)
            TextButton(
                onPressed: busy || stale ? null : _remove,
                child: const Text('حذف سابقه')),
        ]);
  }
}
