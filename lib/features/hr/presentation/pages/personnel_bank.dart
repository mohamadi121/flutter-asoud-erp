part of 'personnel_page.dart';

/// The bank section of one personnel file. Numbers live only in this state:
/// leaving the page drops them, and nothing is cached or queued.
class PersonnelBankPage extends StatefulWidget {
  const PersonnelBankPage(
      {required this.profileId,
      required this.repository,
      this.canEdit = false,
      this.personName = '',
      super.key});
  final String profileId, personName;
  final PersonnelRepository repository;

  /// The open file's edit gate; the server's `can_edit` must agree.
  final bool canEdit;

  @override
  State<PersonnelBankPage> createState() => _PersonnelBankPageState();
}

const _bankFieldLabels = {
  'bank_name': 'بانک',
  'account_holder': 'نام صاحب حساب',
  'iban': 'شماره شبا',
  'account_number': 'شماره حساب',
  'card_number': 'شماره کارت',
};

class _PersonnelBankPageState extends State<PersonnelBankPage>
    with WidgetsBindingObserver {
  final form = GlobalKey<FormState>();
  late final bankData = BankRepository(widget.repository.client);
  final fields = {
    for (final key in _bankFieldLabels.keys) key: TextEditingController()
  };
  final cleared = <String>{};
  BankDetails? details, revealed;
  List<BankOption> banks = const [];
  Object? failure;
  String? error;
  bool loading = true, editing = false, busy = false, stale = false;
  int _revealGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    _revealGeneration++;
    if (revealed != null) {
      setState(() => revealed = null);
    }
  }

  Future<List<BankOption>> _banks() async {
    final rows = await bankData.banks();
    if (mounted) setState(() => banks = rows);
    return rows;
  }

  Future<void> load() async {
    _revealGeneration++;
    setState(() {
      loading = true;
      failure = null;
      revealed = null;
    });
    try {
      final value = await bankData.details(widget.profileId);
      if (mounted) setState(() => details = value);
    } catch (e) {
      if (mounted) setState(() => failure = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _edit() {
    final value = details!;
    fields['bank_name']!.text = value.bankName;
    fields['account_holder']!.text = value.accountHolder;
    for (final key in ['iban', 'account_number', 'card_number']) {
      fields[key]!.clear();
    }
    setState(() {
      cleared.clear();
      editing = true;
      revealed = null;
      error = null;
      stale = false;
    });
  }

  Future<void> _reveal() async {
    if (busy) return;
    final requestGeneration = _revealGeneration;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = await bankData.reveal(widget.profileId);
      if (mounted && requestGeneration == _revealGeneration) {
        setState(() => revealed = value);
      }
    } catch (e) {
      if (mounted) setState(() => error = failureDetail(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Only what the user changed; a masked value is never part of it.
  Map<String, String> _changes() {
    final value = details!;
    String typed(String key) => fields[key]!.text.trim();
    return {
      if (typed('bank_name') != value.bankName) 'bank_name': typed('bank_name'),
      if (typed('account_holder') != value.accountHolder)
        'account_holder': typed('account_holder'),
      for (final key in ['iban', 'account_number', 'card_number'])
        if (cleared.contains(key))
          key: ''
        else if (typed(key).isNotEmpty)
          key: key == 'iban' ? 'IR${typed(key)}' : typed(key),
    };
  }

  Future<void> _save() async {
    if (busy) return;
    if (!form.currentState!.validate()) {
      setState(() => error = 'فیلدهای مشخص‌شده را اصلاح کنید.');
      return;
    }
    final changes = _changes();
    if (changes.isEmpty) {
      setState(() => error = 'تغییری برای ذخیره وجود ندارد.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
      stale = false;
    });
    try {
      final value = await bankData.save(
          widget.profileId, changes, details!.revision);
      if (!mounted) return;
      for (final controller in fields.values) {
        controller.clear();
      }
      setState(() {
        details = value;
        editing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اطلاعات بانکی ذخیره شد.')));
    } catch (e) {
      if (!mounted) return;
      final rejected = e is ApiException &&
          (e.kind == ApiFailureKind.validation || e.kind == ApiFailureKind.conflict);
      setState(() {
        stale = e is ApiException &&
            (e.kind == ApiFailureKind.conflict ||
                (rejected && e.message.contains('دوباره بارگذاری')));
        error = rejected
            ? failureDetail(e)
            : '${failureMessage(e)} ذخیره تأیید نشد و برای ارسال بعدی نگه داشته نمی‌شود.';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// A new revision and masked values; what the user typed stays.
  Future<void> _reloadForEdit() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final value = await bankData.details(widget.profileId);
      if (!mounted) return;
      final old = details!;
      if (fields['bank_name']!.text == old.bankName) {
        fields['bank_name']!.text = value.bankName;
      }
      if (fields['account_holder']!.text == old.accountHolder) {
        fields['account_holder']!.text = value.accountHolder;
      }
      setState(() {
        details = value;
        stale = false;
        error = 'اطلاعات تازه دریافت شد؛ بررسی و دوباره ذخیره کنید.';
      });
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _notice(String message, {Color color = AsoudColors.warning}) =>
      Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: color.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: .4))),
          child: Text(message,
              style: const TextStyle(fontSize: 12, color: _ink)));

  List<Widget> _view(BankDetails value) {
    if (value.state == 'not_permitted') {
      return [
        _notice('دسترسی مشاهدهٔ اطلاعات بانکی این شخص برای شما مجاز نیست.')
      ];
    }
    final shown = revealed ?? value;
    final numbers = {
      'bank_name': shown.bankName,
      'account_holder': shown.accountHolder,
      'iban': shown.iban,
      'account_number': shown.accountNumber,
      'card_number': shown.cardNumber,
    };
    final verification = switch (value.verificationState) {
      'valid_format' => 'قالب اطلاعات بانکی معتبر است.',
      'incomplete' => 'اطلاعات بانکی برای پرداخت کامل نیست.',
      'needs_review' => 'اطلاعات بانکی نیازمند بررسی است.',
      _ => null,
    };
    final payment = switch (value.paymentAccountState) {
      'default' => 'حساب پیش‌فرض پرداخت این پرسنل',
      'needs_review' => 'حساب پیش‌فرض به تکمیل یا بررسی نیاز دارد.',
      _ => null,
    };
    return [
      if (value.partyMismatch)
        _notice('اطلاعات بانکی «فرم شخص» با پروندهٔ پرسنلی یکسان نیست '
            '(${value.mismatchFields.map((f) => _bankFieldLabels[f] ?? f).join('، ')}). '
            'چیزی به‌صورت خودکار کپی نمی‌شود.'),
      for (final warning in value.validationIssues.isEmpty
          ? value.warnings : value.validationIssues) _notice(warning.message),
      if (verification != null)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(verification)),
      if (payment != null)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(payment)),
      if (value.state == 'not_recorded')
        const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('اطلاعات بانکی ثبت نشده است.'))
      else
        Card(
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in numbers.entries) ...[
                        Text(_bankFieldLabels[entry.key]!,
                            style: const TextStyle(
                                color: AsoudColors.muted, fontSize: 11)),
                        Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: capValueText(capText(entry.value),
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700))),
                        const SizedBox(height: 10),
                      ],
                    ]))),
      if (value.state == 'ok' && value.canReveal)
        OutlinedButton.icon(
            icon: Icon(revealed == null
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined),
            label: Text(revealed == null ? 'نمایش کامل' : 'پنهان کردن'),
            onPressed: busy
                ? null
                : revealed == null
                    ? _reveal
                    : () => setState(() => revealed = null)),
      if (value.canEdit && widget.canEdit)
        FilledButton.icon(
            icon: const Icon(Icons.edit_outlined),
            label: Text(value.state == 'not_recorded'
                ? 'ثبت اطلاعات بانکی'
                : 'ویرایش اطلاعات بانکی'),
            onPressed: busy ? null : _edit),
    ];
  }

  Widget _secret(String key, String current, Widget field) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        field,
        if (current.isNotEmpty) ...[
          Wrap(spacing: 4, children: [
            const Text('مقدار فعلی:', style: AppFieldStyle.helperStyle),
            Text(current,
                textDirection: TextDirection.ltr,
                style: AppFieldStyle.helperStyle),
          ]),
          CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text('پاک کردن ${_bankFieldLabels[key]}'),
              value: cleared.contains(key),
              onChanged: busy
                  ? null
                  : (value) => setState(() {
                        if (value == true) {
                          cleared.add(key);
                          fields[key]!.clear();
                        } else {
                          cleared.remove(key);
                        }
                      })),
        ],
      ]));

  List<Widget> _form(BankDetails value) {
    final bankId = fields['bank_name']!.text;
    final bank = banks.where((option) => option.id == bankId).firstOrNull;
    final iban = fields['iban']!.text;
    final warnings = bankMismatchWarnings(
        banks: banks,
        bankName: bankId,
        iban: iban.isEmpty ? '' : 'IR$iban',
        cardNumber: fields['card_number']!.text);
    void refresh(String _) => setState(() {});
    bool open(String key) => !busy && !cleared.contains(key);
    return [
      Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: BankPickerField(
              controller: fields['bank_name']!,
              load: _banks,
              enabled: !busy,
              onChanged: refresh)),
      Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: AppTextField(
              controller: fields['account_holder']!,
              label: 'نام صاحب حساب',
              labelOutside: true,
              maxLength: 140,
              counterText: '',
              enabled: !busy)),
      _secret(
          'iban',
          value.iban,
          IbanField(
              controller: fields['iban']!,
              enabled: open('iban'),
              onChanged: refresh)),
      _secret(
          'account_number',
          value.accountNumber,
          AccountNumberField(
              controller: fields['account_number']!,
              bank: bank,
              enabled: open('account_number'),
              onChanged: refresh)),
      _secret(
          'card_number',
          value.cardNumber,
          CardNumberField(
              controller: fields['card_number']!,
              enabled: open('card_number'),
              onChanged: refresh)),
      for (final warning in warnings) _notice(warning.message),
      if (stale)
        OutlinedButton.icon(
            icon: const Icon(Icons.refresh),
            label: const Text('بارگذاری دوباره'),
            onPressed: busy ? null : _reloadForEdit),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final value = details;
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: _canvas,
            appBar: _personnelHeader(context, 'اطلاعات بانکی'),
            bottomNavigationBar: editing
                ? AsoudBottomActions(
                    primaryLabel: busy ? 'در حال ذخیره...' : 'ذخیره',
                    onPrimary: busy ? null : _save,
                    secondaryLabel: 'انصراف',
                    onSecondary: busy
                        ? null
                        : () => setState(() {
                              editing = false;
                              error = null;
                            }),
                  )
                : null,
            body: loading
                ? const Center(child: CircularProgressIndicator())
                : failure != null
                    ? ErrorState(failure: failure!, onRetry: load)
                    : Form(
                        key: form,
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (widget.personName.isNotEmpty)
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: Text(widget.personName,
                                            style: const TextStyle(
                                                color: _ink,
                                                fontWeight: FontWeight.w900))),
                                  ...editing ? _form(value!) : _view(value!),
                                  if (error != null)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Semantics(
                                            liveRegion: true,
                                            child: Text(error!,
                                                style: AppFieldStyle
                                                    .errorStyle))),
                                ])))));
  }
}
