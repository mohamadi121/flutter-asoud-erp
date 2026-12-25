part of 'personnel_page.dart';

const _backgroundFields = {
  _PersonnelBackground.education: {
    'qualification': 'مدرک',
    'school': 'دانشگاه یا مرکز آموزشی',
    'level': 'سطح تحصیلات',
    'major': 'رشته',
    'year_of_passing': 'سال فراغت از تحصیل',
    'grade': 'درجه یا درصد',
  },
  _PersonnelBackground.work: {
    'company': 'محل کار',
    'designation': 'عنوان شغلی',
    'experience': 'مدت همکاری',
    'address': 'نشانی محل کار',
    'contact': 'تماس محل کار',
  },
};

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
      final saved = await Navigator.push<PersonnelBackground>(
        context,
        MaterialPageRoute(
            builder: (_) => _BackgroundRowEditor(
                  dossier: widget,
                  data: data,
                  row: row,
                  scope: initialScope,
                )),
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
              final fields = _backgroundFields[widget.section]!;
              return Scaffold(
                backgroundColor: _canvas,
                appBar: _personnelHeader(context, widget.section.title),
                bottomNavigationBar: editable
                    ? _HrActionBar(
                        label: 'افزودن سابقه',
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
                            : data == null ||
                                    !data.available ||
                                    data.rows.isEmpty
                                ? EmptyState(
                                    icon: Icons.folder_open_outlined,
                                    title: widget.section.title,
                                    description: data?.available == true
                                        ? 'سابقه‌ای ثبت نشده است.'
                                        : 'جدول استاندارد این بخش برای پرونده در دسترس نیست.')
                                : ListView.builder(
                                    padding: const EdgeInsets.all(16),
                                    itemCount: data.rows.length,
                                    itemBuilder: (_, index) {
                                      final row = data.rows[index];
                                      return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            CapRows(values: {
                                              for (final entry
                                                  in fields.entries)
                                                entry.value: entry.key ==
                                                        'level'
                                                    ? _educationLevel(
                                                        row.text(entry.key))
                                                    : capText(entry.key ==
                                                            'year_of_passing'
                                                        ? toPersianDigits(
                                                            row.text(entry.key))
                                                        : row.text(entry.key)),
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
  late final fields = _backgroundFields[widget.dossier.section]!;
  late var data = widget.data;
  late var original = widget.row;
  late final controllers = {
    for (final key in fields.keys)
      key: TextEditingController(text: original?.text(key) ?? ''),
  };
  bool busy = false, stale = false, removed = false;
  String? error, requestId, attempted;
  bool get sameScope => widget.scope == widget.dossier.repository.sessionScope;

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (busy || stale || removed || !form.currentState!.validate()) return;
    final values = <String, String?>{};
    for (final entry in controllers.entries) {
      final text = entry.value.text.trim();
      final value = entry.key == 'contact' || entry.key == 'year_of_passing'
          ? toLatinDigits(text)
          : text;
      if (value != (original?.text(entry.key) ?? '')) {
        values[entry.key] = value.isEmpty ? null : value;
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
            if (controllers[key]!.text == (original?.text(key) ?? '')) {
              controllers[key]!.text = current?.text(key) ?? '';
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
              children: [
                for (final entry in fields.entries)
                  if (entry.key == 'level')
                    AppSelectField(
                      label: entry.value,
                      labelOutside: true,
                      value: controllers['level']!.text,
                      displayValue: _educationLevel(controllers['level']!.text),
                      enabled: !busy && data.levels.isNotEmpty,
                      onPick: () => showAppOptionSheet(context,
                          title: entry.value,
                          current: controllers['level']!.text,
                          options: [
                            const AppOption('', 'ثبت نشده'),
                            for (final level in data.levels)
                              AppOption(level, _educationLevel(level))
                          ]),
                      onChanged: (value) => setState(() {
                        controllers['level']!.text = value;
                      }),
                    )
                  else
                    AppTextField(
                      label: entry.value,
                      labelOutside: true,
                      controller: controllers[entry.key]!,
                      enabled: !busy,
                      keyboardType: entry.key == 'year_of_passing'
                          ? TextInputType.number
                          : TextInputType.text,
                      ltr: entry.key == 'year_of_passing' ||
                          entry.key == 'contact',
                      validator: entry.key == 'year_of_passing'
                          ? (value) {
                              final text = toLatinDigits((value ?? '').trim());
                              if (text.isEmpty ||
                                  RegExp(r'^\d{1,4}$').hasMatch(text) &&
                                      int.parse(text) > 0) {
                                return null;
                              }
                              return 'سال معتبر وارد کنید.';
                            }
                          : null,
                    ),
              ]),
          if (original != null && !removed)
            TextButton(
                onPressed: busy || stale ? null : _remove,
                child: const Text('حذف سابقه')),
        ]);
  }
}
