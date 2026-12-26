part of 'personnel_page.dart';

const _coverageStatuses = {'Active': 'فعال', 'Suspended': 'معلق', 'Ended': 'پایان‌یافته'};

class PersonnelInsurancePage extends StatefulWidget {
  const PersonnelInsurancePage(
      {super.key,
      required this.personnelId,
      required this.repository,
      this.fileRepository,
      required this.canEdit});

  final String personnelId;
  final PersonnelInsuranceRepository repository;
  final PersonnelFileRepository? fileRepository;
  final bool canEdit;

  @override
  State<PersonnelInsurancePage> createState() => _PersonnelInsurancePageState();
}

class _PersonnelInsurancePageState extends State<PersonnelInsurancePage> {
  late Future<PersonnelInsurance> load =
      widget.repository.read(widget.personnelId);
  ({int session, int office})? initialScope;

  @override
  void initState() {
    super.initState();
    initialScope = widget.repository.sessionScope;
  }

  void _reload() {
    final next = widget.repository.read(widget.personnelId);
    setState(() {
      load = next;
    });
  }

  Future<void> _edit(PersonnelInsurance record) async {
    if (initialScope != widget.repository.sessionScope) {
      setState(() {});
      return;
    }
    final saved = await _openDossierPage<PersonnelInsurance>(
        context, _PersonnelInsuranceEditor(
                  personnelId: widget.personnelId,
                  repository: widget.repository,
                  record: record,
                ));
    if (mounted && saved != null) {
      setState(() {
        load = Future.value(saved);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: FutureBuilder<PersonnelInsurance>(
          future: load,
          builder: (context, snapshot) {
            if (initialScope != widget.repository.sessionScope) {
              return Scaffold(
                  appBar: _personnelHeader(context, 'بیمه'),
                  body: const Center(
                      child: ErrorState(
                          failure: FrappeClient.queueContextChanged)));
            }
            final record = snapshot.data;
            return Scaffold(
              backgroundColor: _canvas,
              appBar: _personnelHeader(context, 'بیمه',
                  onEdit: widget.canEdit &&
                          snapshot.connectionState == ConnectionState.done &&
                          !snapshot.hasError &&
                          record?.canEdit == true
                      ? () => _edit(record!)
                      : null),
              body: snapshot.connectionState != ConnectionState.done
                  ? const Center(child: CircularProgressIndicator())
                  : snapshot.hasError
                      ? Center(
                          child: ErrorState(
                              failure: snapshot.error!, onRetry: _reload))
                      : ListView(padding: const EdgeInsets.all(16), children: [
                          capSectionTitle('بیمه پایه'),
                          CapRows(values: {
                            'بیمه‌گر': capText(record?.providerLabel),
                            if (record?.providerId != null && record?.providerActive == false)
                              'وضعیت بیمه‌گر': 'غیرفعال؛ در سابقه حفظ شده است',
                            if (record?.providerId != null && record?.providerActive == true &&
                                record?.providerAssignable == false)
                              'وضعیت بیمه‌گر': 'برای تخصیص در این دفتر مجاز نیست',
                            'شماره بیمه': capText(record?.number),
                            if (record?.coverage != null) ...{
                              'نوع بیمه': capText(record?.coverageText('coverage_type')),
                              'وضعیت پوشش': capText(_coverageStatuses[record?.coverageText('coverage_status')]),
                              'آغاز پوشش': capDate(record?.coverageText('coverage_start') ?? ''),
                              'پایان پوشش': capDate(record?.coverageText('coverage_end') ?? ''),
                              if (record?.coverageText('coverage_reason') case final String reason)
                                'دلیل تغییر وضعیت': reason,
                            },
                          }),
                          if (record?.workplace case final workplace?) ...[
                            capSectionTitle('کارگاه بیمه'),
                            CapRows(values: {
                              'مرجع کارگاه': '${workplace.scope == 'branch' ? 'شعبه' : 'شرکت'} · ${workplace.label}',
                              'کد کارگاه بیمه': capText(workplace.workshopCode),
                              'کد شعبه بیمه': capText(workplace.branchCode),
                            }),
                          ],
                          if (record?.supplementaryAvailable == true && widget.fileRepository != null) ...[
                            capSectionTitle('بیمه تکمیلی'),
                            OutlinedButton.icon(
                              onPressed: () => _openDossierPage<void>(context,
                                _PersonnelBackgroundEditorPage(
                                  personnelId: widget.personnelId,
                                  employeeId: record!.employeeId, companyId: record.companyId,
                                  section: _PersonnelBackground.supplementary,
                                  repository: widget.fileRepository!, canEdit: widget.canEdit && record.canEdit)),
                              icon: const Icon(Icons.health_and_safety_outlined),
                              label: const Text('پوشش‌ها و افراد تحت پوشش')),
                          ],
                          if (record?.coverageHistory.isNotEmpty == true) ...[
                            capSectionTitle('سابقهٔ وضعیت پوشش'),
                            for (final change in record!.coverageHistory)
                              CapRows(values: {
                                'تاریخ': capDate('${change['date'] ?? ''}'.split(' ').first),
                                'وضعیت قبل': capText(_coverageStatuses[change['from_status']]),
                                'وضعیت جدید': capText(_coverageStatuses[change['to_status']]),
                              }),
                          ],
                        ]),
            );
          },
        ),
      );
}

class _PersonnelInsuranceEditor extends StatefulWidget {
  const _PersonnelInsuranceEditor(
      {required this.personnelId,
      required this.repository,
      required this.record});

  final String personnelId;
  final PersonnelInsuranceRepository repository;
  final PersonnelInsurance record;

  @override
  State<_PersonnelInsuranceEditor> createState() =>
      _PersonnelInsuranceEditorState();
}

class _PersonnelInsuranceEditorState extends State<_PersonnelInsuranceEditor> {
  final form = GlobalKey<FormState>();
  late var record = widget.record;
  late String? providerId = record.providerId;
  String? selectedProviderLabel;
  late final number = TextEditingController(text: record.number ?? '');
  late final coverageType = TextEditingController(text: record.coverageText('coverage_type') ?? '');
  late final coverageStart = TextEditingController(text: record.coverageText('coverage_start') ?? '');
  late final coverageEnd = TextEditingController(text: record.coverageText('coverage_end') ?? '');
  late final coverageReason = TextEditingController(text: record.coverageText('coverage_reason') ?? '');
  late String? coverageStatus = record.coverageText('coverage_status');
  Map<String, String?>? attemptedValues;
  String? requestId, error;
  bool busy = false, stale = false;
  ({int session, int office})? initialScope;

  @override
  void initState() {
    super.initState();
    initialScope = widget.repository.sessionScope;
  }

  @override
  void dispose() {
    for (final controller in [number, coverageType, coverageStart, coverageEnd, coverageReason]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? get numberValue {
    final text = toLatinDigits(number.text.trim());
    return text.isEmpty ? null : text;
  }

  String? _text(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  Future<void> _save() async {
    if (busy || stale || !form.currentState!.validate()) return;
    final values = <String, String?>{
        if (providerId != record.providerId) 'provider_id': providerId,
        if (numberValue != record.number) 'insurance_number': numberValue,
        if (record.coverage != null) ...{
          if (_text(coverageType) != record.coverageText('coverage_type')) 'coverage_type': _text(coverageType),
          if (coverageStatus != record.coverageText('coverage_status')) 'coverage_status': coverageStatus,
          if (_text(coverageStart) != record.coverageText('coverage_start')) 'coverage_start': _text(coverageStart),
          if (_text(coverageEnd) != record.coverageText('coverage_end')) 'coverage_end': _text(coverageEnd),
          if (record.coverage!.containsKey('coverage_reason') &&
              _text(coverageReason) != record.coverageText('coverage_reason'))
            'coverage_reason': _text(coverageReason),
        },
      };
    if (values.isEmpty) {
      Navigator.pop(context);
      return;
    }
    if (attemptedValues == null ||
        jsonEncode(attemptedValues) != jsonEncode(values)) {
      attemptedValues = values;
      requestId = newIdentityRequestId();
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (initialScope != widget.repository.sessionScope) {
        throw FrappeClient.queueContextChanged;
      }
      final saved = await widget.repository.save(widget.personnelId,
        values: values, revision: record.revision, requestId: requestId!);
      if (!mounted) return;
      if (saved.employeeId != record.employeeId ||
          saved.companyId != record.companyId) {
        throw const ApiException.protocol();
      }
      Navigator.pop(context, saved);
    } catch (failure) {
      if (!mounted) return;
      stale =
          failure is ApiException && failure.kind == ApiFailureKind.conflict;
      setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _readFresh() async {
    setState(() => busy = true);
    try {
      if (initialScope != widget.repository.sessionScope) {
        throw FrappeClient.queueContextChanged;
      }
      final next = await widget.repository.read(widget.personnelId);
      if (!mounted) return;
      if (!next.canEdit ||
          (record.coverage != null && next.coverage == null) ||
          next.employeeId != record.employeeId ||
          next.companyId != record.companyId) {
        throw const ApiException(
            kind: ApiFailureKind.forbidden,
            message: 'امکان ویرایش بیمهٔ این رابطهٔ استخدامی وجود ندارد.');
      }
      setState(() {
        if (providerId == record.providerId) {
          providerId = next.providerId;
          selectedProviderLabel = null;
        }
        if (numberValue == record.number) number.text = next.number ?? '';
        if (_text(coverageType) == record.coverageText('coverage_type')) {
          coverageType.text = next.coverageText('coverage_type') ?? '';
        }
        if (_text(coverageStart) == record.coverageText('coverage_start')) {
          coverageStart.text = next.coverageText('coverage_start') ?? '';
        }
        if (_text(coverageEnd) == record.coverageText('coverage_end')) {
          coverageEnd.text = next.coverageText('coverage_end') ?? '';
        }
        if (_text(coverageReason) == record.coverageText('coverage_reason')) {
          coverageReason.text = next.coverageText('coverage_reason') ?? '';
        }
        if (coverageStatus == record.coverageText('coverage_status')) {
          coverageStatus = next.coverageText('coverage_status');
        }
        record = next;
        attemptedValues = null;
        stale = false;
        error = 'اطلاعات تازه دریافت شد؛ تغییرات را بررسی و دوباره ذخیره کنید.';
      });
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (initialScope != widget.repository.sessionScope) {
      return Scaffold(
          appBar: _personnelHeader(context, 'ویرایش بیمه'),
          body: const Center(
              child: ErrorState(failure: FrappeClient.queueContextChanged)));
    }
    const title = 'ویرایش بیمه';
    return AsoudFormPage(
      title: title,
      header: _personnelHeader(context, title),
      formKey: form,
      onSave: _save,
      onCancel: () => Navigator.pop(context),
      saving: busy,
      canSave: !stale,
      error: error,
      children: [
        if (stale)
          TextButton(
              onPressed: busy ? null : _readFresh,
              child: const Text('دریافت نسخهٔ تازه')),
        AppSelectField(
          label: 'بیمه‌گر',
          labelOutside: true,
          value: providerId,
          displayValue: providerId == null ? null : selectedProviderLabel ??
              record.providers[providerId] ?? record.providerLabel,
          enabled: !busy && record.providerAccess != 'forbidden',
          helperText: record.providerAccess == 'forbidden'
              ? 'مجوز مشاهدهٔ فهرست بیمه‌گران وجود ندارد.'
              : record.providerAccess == 'empty'
                  ? 'دفتر بیمه‌گر فعال و مجاز ندارد.'
                  : null,
          hint: 'انتخاب کنید',
          onPick: () async {
            if (record.providerAccess != null) {
              final selected = await _pickDossierOption(context, widget.repository.client,
                record.companyId, 'insurance_provider', clearable: true);
              if (!mounted || selected == null) return null;
              selectedProviderLabel = selected['label']?.toString();
              return selected['id']?.toString();
            }
            return showAppOptionSheet(context,
              title: 'بیمه‌گر',
              current: providerId,
              options: [
                const AppOption('', 'بدون بیمه‌گر'),
                for (final option in record.providers.entries)
                  AppOption(option.key, option.value)
              ]);
          },
          onChanged: (value) =>
              setState(() => providerId = value.isEmpty ? null : value),
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'شماره بیمه',
          labelOutside: true,
          ltr: true,
          enabled: !busy,
          controller: number,
          validator: (value) => (value ?? '').trim().length > 140
              ? 'شماره بیمه باید حداکثر ۱۴۰ نویسه باشد.'
              : null,
        ),
        if (record.coverage != null) ...[
          const SizedBox(height: 12),
          if (record.providerAccess == null)
            AppTextField(label: 'نوع بیمه', labelOutside: true, controller: coverageType, enabled: !busy,
              validator: (value) => (value ?? '').trim().length > 140 ? 'نوع بیمه باید حداکثر ۱۴۰ نویسه باشد.' : null),
          if (record.providerAccess != null)
            AppSelectField(label: 'نوع بیمه', labelOutside: true,
              value: coverageType.text.isEmpty ? null : coverageType.text, enabled: !busy,
              onPick: () async => (await _pickDossierOption(context, widget.repository.client,
                record.companyId, 'insurance_type', clearable: true))?['label']?.toString(),
              onChanged: (value) => setState(() => coverageType.text = value)),
          const SizedBox(height: 12),
          AppSelectField(label: 'وضعیت پوشش', labelOutside: true, value: coverageStatus,
            displayValue: _coverageStatuses[coverageStatus], enabled: !busy,
            onPick: () => showAppOptionSheet(context, title: 'وضعیت پوشش', current: coverageStatus,
              options: [const AppOption('', 'ثبت نشده'),
                for (final entry in _coverageStatuses.entries) AppOption(entry.key, entry.value)]),
            onChanged: (value) => setState(() { coverageStatus = value.isEmpty ? null : value; })),
          const SizedBox(height: 12),
          AsoudFormDateField(controller: coverageStart, label: 'آغاز پوشش', labelOutside: true,
              enabled: !busy, clearable: true),
          const SizedBox(height: 12),
          AsoudFormDateField(controller: coverageEnd, label: 'پایان پوشش', labelOutside: true,
              enabled: !busy, clearable: true),
          if (record.coverage!.containsKey('coverage_reason'))
            AppTextField(label: 'دلیل تغییر وضعیت', labelOutside: true, enabled: !busy,
              controller: coverageReason, maxLines: 2),
        ],
      ],
    );
  }
}
