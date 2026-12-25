part of 'personnel_page.dart';

const _coverageStatuses = {'Active': 'فعال', 'Suspended': 'معلق', 'Ended': 'پایان‌یافته'};

class PersonnelInsurancePage extends StatefulWidget {
  const PersonnelInsurancePage(
      {super.key,
      required this.personnelId,
      required this.repository,
      required this.canEdit});

  final String personnelId;
  final PersonnelInsuranceRepository repository;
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

  Future<void> _edit(PersonnelInsurance record, [InsuranceWorkplace? workplace]) async {
    if (initialScope != widget.repository.sessionScope) {
      setState(() {});
      return;
    }
    final saved = await Navigator.push<PersonnelInsurance>(
        context,
        MaterialPageRoute(
            builder: (_) => _PersonnelInsuranceEditor(
                  personnelId: widget.personnelId,
                  repository: widget.repository,
                  record: record,
                  workplace: workplace,
                )));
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
                          CapRows(values: {
                            'بیمه‌گر': capText(record?.providerLabel),
                            'شماره بیمه': capText(record?.number),
                            if (record?.coverage != null) ...{
                              'نوع بیمه': capText(record?.coverageText('coverage_type')),
                              'وضعیت پوشش': capText(_coverageStatuses[record?.coverageText('coverage_status')]),
                              'آغاز پوشش': capDate(record?.coverageText('coverage_start') ?? ''),
                              'پایان پوشش': capDate(record?.coverageText('coverage_end') ?? ''),
                            },
                          }),
                          if (record?.workplace case final workplace?)
                            CapRows(values: {
                              'مرجع کارگاه': '${workplace.scope == 'branch' ? 'شعبه' : 'شرکت'} · ${workplace.label}',
                              'کد کارگاه بیمه': capText(workplace.workshopCode),
                              'کد شعبه بیمه': capText(workplace.branchCode),
                            }),
                          if (widget.canEdit && record?.canEdit == true)
                            for (final setting in record!.workplaceSettings)
                              if (setting.revision != null)
                                TextButton(onPressed: () => _edit(record, setting),
                                  child: Text('تنظیمات کارگاه ${setting.scope == 'branch' ? 'شعبه' : 'شرکت'} · ${setting.label}')),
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
      required this.record, this.workplace});

  final String personnelId;
  final PersonnelInsuranceRepository repository;
  final PersonnelInsurance record;
  final InsuranceWorkplace? workplace;

  @override
  State<_PersonnelInsuranceEditor> createState() =>
      _PersonnelInsuranceEditorState();
}

class _PersonnelInsuranceEditorState extends State<_PersonnelInsuranceEditor> {
  final form = GlobalKey<FormState>();
  late var record = widget.record;
  late var workplace = widget.workplace;
  late String? providerId = record.providerId;
  late final number = TextEditingController(text: record.number ?? '');
  late final coverageType = TextEditingController(text: record.coverageText('coverage_type') ?? '');
  late final coverageStart = TextEditingController(text: record.coverageText('coverage_start') ?? '');
  late final coverageEnd = TextEditingController(text: record.coverageText('coverage_end') ?? '');
  late String? coverageStatus = record.coverageText('coverage_status');
  late final workshopCode = TextEditingController(text: workplace?.workshopCode ?? '');
  late final branchCode = TextEditingController(text: workplace?.branchCode ?? '');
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
    for (final controller in [number, coverageType, coverageStart, coverageEnd, workshopCode, branchCode]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? get numberValue {
    final text = toLatinDigits(number.text.trim());
    return text.isEmpty ? null : text;
  }

  String? _text(TextEditingController controller, {bool digits = false}) {
    final value = controller.text.trim();
    return value.isEmpty ? null : digits ? toLatinDigits(value) : value;
  }

  Future<void> _save() async {
    if (busy || stale || !form.currentState!.validate()) return;
    final settings = workplace;
    final values = settings == null ? <String, String?>{
        if (providerId != record.providerId) 'provider_id': providerId,
        if (numberValue != record.number) 'insurance_number': numberValue,
        if (record.coverage != null) ...{
          if (_text(coverageType) != record.coverageText('coverage_type')) 'coverage_type': _text(coverageType),
          if (coverageStatus != record.coverageText('coverage_status')) 'coverage_status': coverageStatus,
          if (_text(coverageStart) != record.coverageText('coverage_start')) 'coverage_start': _text(coverageStart),
          if (_text(coverageEnd) != record.coverageText('coverage_end')) 'coverage_end': _text(coverageEnd),
        },
      } : {
        if (_text(workshopCode, digits: true) != settings.workshopCode)
          'workshop_code': _text(workshopCode, digits: true),
        if (_text(branchCode, digits: true) != settings.branchCode)
          'insurance_branch_code': _text(branchCode, digits: true),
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
      final saved = settings == null
          ? await widget.repository.save(widget.personnelId,
              values: values, revision: record.revision, requestId: requestId!)
          : await widget.repository.saveWorkplace(widget.personnelId, settings.scope,
              values: values, revision: settings.revision!, requestId: requestId!);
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
      final previousWorkplace = workplace;
      final nextWorkplace = previousWorkplace == null ? null : next.workplaceSettings.where((item) =>
          item.scope == previousWorkplace.scope && item.targetId == previousWorkplace.targetId).firstOrNull;
      if (!next.canEdit ||
          (previousWorkplace != null && nextWorkplace == null) ||
          (previousWorkplace == null && record.coverage != null && next.coverage == null) ||
          next.employeeId != record.employeeId ||
          next.companyId != record.companyId) {
        throw const ApiException(
            kind: ApiFailureKind.forbidden,
            message: 'امکان ویرایش بیمهٔ این رابطهٔ استخدامی وجود ندارد.');
      }
      setState(() {
        if (providerId == record.providerId) providerId = next.providerId;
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
        if (coverageStatus == record.coverageText('coverage_status')) {
          coverageStatus = next.coverageText('coverage_status');
        }
        if (nextWorkplace != null && previousWorkplace != null) {
          if (_text(workshopCode, digits: true) == previousWorkplace.workshopCode) {
            workshopCode.text = nextWorkplace.workshopCode ?? '';
          }
          if (_text(branchCode, digits: true) == previousWorkplace.branchCode) {
            branchCode.text = nextWorkplace.branchCode ?? '';
          }
          workplace = nextWorkplace;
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
    final settings = workplace;
    final title = settings == null ? 'ویرایش بیمه' : 'تنظیمات کارگاه بیمه';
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
        if (settings != null) ...[
          capSectionTitle(settings.label),
          for (final (label, controller) in [('کد کارگاه بیمه', workshopCode), ('کد شعبه بیمه', branchCode)])
            AppTextField(label: label, labelOutside: true, controller: controller, ltr: true, enabled: !busy,
              validator: (value) => (value ?? '').trim().length > 40 ? 'کد باید حداکثر ۴۰ نویسه باشد.' : null),
        ] else ...[
        AppSelectField(
          label: 'بیمه‌گر',
          labelOutside: true,
          value: providerId,
          displayValue: record.providers[providerId] ?? record.providerLabel,
          enabled: !busy,
          hint: 'انتخاب کنید',
          onPick: () => showAppOptionSheet(context,
              title: 'بیمه‌گر',
              current: providerId,
              options: [
                const AppOption('', 'بدون بیمه‌گر'),
                for (final option in record.providers.entries)
                  AppOption(option.key, option.value)
              ]),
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
          AppTextField(label: 'نوع بیمه', labelOutside: true, controller: coverageType, enabled: !busy,
              validator: (value) => (value ?? '').trim().length > 140 ? 'نوع بیمه باید حداکثر ۱۴۰ نویسه باشد.' : null),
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
        ],
        ],
      ],
    );
  }
}
