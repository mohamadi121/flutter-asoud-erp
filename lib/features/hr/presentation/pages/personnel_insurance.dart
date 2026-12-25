part of 'personnel_page.dart';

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

  Future<void> _edit(PersonnelInsurance record) async {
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
                          }),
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
  late final number = TextEditingController(text: record.number ?? '');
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
    number.dispose();
    super.dispose();
  }

  String? get numberValue {
    final text = toLatinDigits(number.text.trim());
    return text.isEmpty ? null : text;
  }

  Future<void> _save() async {
    if (busy || stale || !form.currentState!.validate()) return;
    final values = <String, String?>{
      if (providerId != record.providerId) 'provider_id': providerId,
      if (numberValue != record.number) 'insurance_number': numberValue,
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
          next.employeeId != record.employeeId ||
          next.companyId != record.companyId) {
        throw const ApiException(
            kind: ApiFailureKind.forbidden,
            message: 'امکان ویرایش بیمهٔ این رابطهٔ استخدامی وجود ندارد.');
      }
      setState(() {
        if (providerId == record.providerId) providerId = next.providerId;
        if (numberValue == record.number) number.text = next.number ?? '';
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
    return AsoudFormPage(
      title: 'ویرایش بیمه',
      header: _personnelHeader(context, 'ویرایش بیمه'),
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
      ],
    );
  }
}
