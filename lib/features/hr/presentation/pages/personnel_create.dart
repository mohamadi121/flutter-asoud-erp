part of 'personnel_page.dart';

/// Registers a new person of the personnel list. It only creates (or gives an
/// existing person the employee role); everything is edited in the file.
class PersonnelCreatePage extends StatefulWidget {
  const PersonnelCreatePage(
      {required this.company, required this.repository, super.key});
  final String company;
  final PersonnelRepository repository;
  @override
  State<PersonnelCreatePage> createState() => _PersonnelCreatePageState();
}

class _PersonnelCreatePageState extends State<PersonnelCreatePage> {
  final formKey = GlobalKey<FormState>();
  final identityRequestId = newIdentityRequestId();
  final fields = {
    for (final key in const [
      'first',
      'last',
      'national',
      'mobile',
      'email',
      'gender',
      'birth',
      'joining'
    ])
      key: TextEditingController()
  };
  List<String>? genders;
  String? error, birthError;
  Object? optionsFailure;
  bool saving = false, searching = false, leaving = false;

  bool get dirty => fields.values.any((field) => field.text.isNotEmpty);
  String text(String key) => fields[key]!.text.trim();
  String? value(String key) => text(key).isEmpty ? null : text(key);
  String? digits(String key) =>
      text(key).isEmpty ? null : toLatinDigits(text(key));

  @override
  void initState() {
    super.initState();
    loadOptions();
  }

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> loadOptions() async {
    setState(() => optionsFailure = null);
    try {
      final result = await widget.repository.client.callAsoudMethod(
          'asoud_erp.api.v1.party.get_form_options',
          data: {'company': widget.company});
      if (result is! Map) throw const ApiException.protocol();
      if (mounted) {
        setState(() => genders = [
              for (final id in result['gender'] as List? ?? const []) '$id'
            ]);
      }
    } catch (failure) {
      if (mounted) setState(() => optionsFailure = failure);
    }
  }

  Future<String?> _employeeGroup() async {
    final repository = context.read<DetailGroupRepository?>();
    if (repository == null) return null;
    try {
      return (await repository.getGroups())
          .where((group) => !group.disabled && group.partyRole == 'Employee')
          .firstOrNull
          ?.id;
    } catch (_) {
      // Without a group the server still registers a person of the personnel list.
      return null;
    }
  }

  Future<void> _notice(String message) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(content: Text(message), actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('باشه'))
          ]));

  void _leave(bool? result) {
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, result);
    });
  }

  Future<void> _cancel() async {
    if (saving) return;
    if (dirty) {
      final discard = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('خروج بدون ذخیره؟'),
                  content: const Text('تغییرات ثبت‌نشده از بین می‌روند.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('ادامه ویرایش')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('خروج بدون ذخیره')),
                  ]));
      if (discard != true) return;
    }
    if (mounted) _leave(null);
  }

  /// One write path for a new person and for an existing one that gets the role.
  Future<void> _save(PartyProfile profile, {Set<String> groups = const {}}) async {
    final people = context.read<PartyRepository?>();
    if (people == null) {
      setState(() => error = 'ثبت پرونده در این نشست در دسترس نیست.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final saved = await people.save(profile,
          primaryRole: PartyRole.employee, detailGroups: groups);
      if (!mounted) return;
      // No spinner behind the notice.
      setState(() => saving = false);
      if (saved.pendingSync) {
        await _notice('ذخیره روی گوشی انجام شد و هنوز به سرور ارسال نشده است');
      } else if (saved.identityReviewRequired) {
        await _notice(
            'پرونده ذخیره شد؛ تخصیص کد مشترک به بررسی هویت نیاز دارد.');
      }
      if (mounted) _leave(true);
    } on QueuedOfflineException {
      if (!mounted) return;
      setState(() => saving = false);
      await _notice('ذخیره روی گوشی انجام شد و هنوز به سرور ارسال نشده است');
      if (mounted) _leave(true);
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> save() async {
    if (saving || !formKey.currentState!.validate()) return;
    final birth = DateTime.tryParse(text('birth'));
    if (birth != null && birth.isAfter(DateTime.now())) {
      setState(() => birthError = 'تاریخ تولد نمی‌تواند در آینده باشد.');
      return;
    }
    setState(() {
      saving = true;
      birthError = null;
    });
    final group = await _employeeGroup();
    if (!mounted) return;
    await _save(
        PartyProfile(
          company: widget.company,
          kind: PartyKind.individual,
          identityRequestId: identityRequestId,
          displayName: '${text('first')} ${text('last')}',
          firstName: text('first'),
          lastName: text('last'),
          roles: const {PartyRole.employee},
          nationalId: digits('national'),
          mobile: digits('mobile'),
          email: value('email'),
          employeeGender: value('gender'),
          birthDate: value('birth'),
          dateOfJoining: value('joining'),
          detailGroups: {if (group != null) group},
        ),
        groups: {if (group != null) group});
  }

  Future<void> search() async {
    if (saving || searching) return;
    final people = context.read<PartyRepository?>();
    if (people == null) return;
    var query = toLatinDigits(text('national'));
    if (query.isEmpty) {
      final input = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('جست‌وجوی شخص در همین دفتر'),
                  content: TextField(
                      autofocus: true,
                      decoration:
                          const InputDecoration(labelText: 'نام یا کد ملی'),
                      onChanged: (value) => query = value,
                      onSubmitted: (value) => Navigator.pop(context, value)),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('انصراف')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, query),
                        child: const Text('جست‌وجو')),
                  ]));
      query = toLatinDigits(input?.trim() ?? '');
    }
    if (!mounted || query.isEmpty) return;
    setState(() {
      searching = true;
      error = null;
    });
    try {
      final rows = (await people.list(company: widget.company, search: query))
          .where((person) =>
              person.company == widget.company &&
              !person.disabled &&
              person.kind == PartyKind.individual &&
              (person.id?.isNotEmpty ?? false))
          .toList();
      if (!mounted) return;
      if (rows.isEmpty) {
        setState(
            () => error = 'پرونده‌ای با این مشخصات در دفتر فعال پیدا نشد.');
        return;
      }
      final id = await showAppOptionSheet(context,
          title: 'استفاده از شخص موجود',
          searchable: true,
          options: [
            for (final person in rows)
              AppOption(
                  person.id!,
                  [
                    person.displayName,
                    if (person.roles.contains(PartyRole.employee))
                      'دارای پرونده پرسنلی',
                    if ((person.nationalId?.length ?? 0) >= 4)
                      'کد ملی …${person.nationalId!.substring(person.nationalId!.length - 4)}',
                  ].join(' · '))
          ]);
      if (!mounted || id == null) return;
      final person = rows.firstWhere((row) => row.id == id);
      if (person.roles.contains(PartyRole.employee)) {
        await Navigator.push<void>(
            context,
            MaterialPageRoute(
                builder: (_) => PersonnelDetailPage(
                    id: id, repository: widget.repository)));
        if (mounted) _leave(true);
        return;
      }
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  content: Text(
                      'نقش پرسنلی به «${person.displayName}» افزوده شود؟ اطلاعات قبلی او تغییر نمی‌کند.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('انصراف')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('افزودن')),
                  ]));
      if (confirmed == true && mounted) await _save(_withEmployeeRole(person));
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Widget _text(String key, String label,
          {bool required = false,
          bool ltr = false,
          TextInputType? keyboard,
          String? Function(String)? check}) =>
      AppTextField(
          controller: fields[key]!,
          label: label,
          labelOutside: true,
          required: required,
          ltr: ltr,
          enabled: !saving,
          keyboardType: keyboard,
          validator: (input) {
            final value = input?.trim() ?? '';
            if (value.isEmpty) return required ? '$label را وارد کنید.' : null;
            return check?.call(value);
          });

  @override
  Widget build(BuildContext context) => PopScope<bool>(
      canPop: leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: AsoudFormPage(
          title: 'افزودن پرسنل',
          header: _personnelHeader(context, 'افزودن پرسنل'),
          keepSectionsMounted: true,
          formKey: formKey,
          saving: saving,
          error: error,
          onSave: save,
          onCancel: _cancel,
          children: [
            OutlinedButton.icon(
                onPressed: saving || searching ? null : search,
                icon: const Icon(Icons.person_search_outlined),
                label: const Text('جست‌وجوی شخص موجود')),
            const SizedBox(height: 10),
            AsoudFormSection(
                title: 'مشخصات شخص',
                collapsible: false,
                fieldGap: 12,
                children: [
                  _text('first', 'نام', required: true),
                  _text('last', 'نام خانوادگی', required: true),
                  _text('national', 'کد ملی',
                      ltr: true,
                      keyboard: TextInputType.number,
                      check: IdentityValidators.nationalId),
                  _text('mobile', 'موبایل',
                      ltr: true,
                      keyboard: TextInputType.phone,
                      check: (value) =>
                          RegExp(r'^09[0-9]{9}$').hasMatch(toLatinDigits(value))
                              ? null
                              : 'موبایل باید ۱۱ رقم و با ۰۹ شروع شود.'),
                  _text('email', 'ایمیل شخصی',
                      ltr: true,
                      keyboard: TextInputType.emailAddress,
                      check: IdentityValidators.email),
                ]),
            AsoudFormSection(
                title: 'اطلاعات استخدام',
                collapsible: false,
                fieldGap: 12,
                children: [
                  const Text(
                      'با ثبت هر سه مورد، پرونده به اطلاعات استخدامی متصل می‌شود؛ بعداً هم قابل تکمیل است.',
                      style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
                  AppSelectField(
                      key: ValueKey(text('gender')),
                      label: 'جنسیت',
                      labelOutside: true,
                      value: text('gender'),
                      displayValue: _genderOptions[text('gender')],
                      hint: 'انتخاب کنید',
                      helperText: genders?.isEmpty == true
                          ? 'فهرست جنسیت روی سرور تعریف نشده است.'
                          : null,
                      enabled: !saving && (genders?.isNotEmpty ?? false),
                      onPick: () => showAppOptionSheet(context,
                              title: 'جنسیت',
                              current: text('gender'),
                              options: [
                                for (final id in genders ?? const <String>[])
                                  AppOption(id, _genderOptions[id] ?? id)
                              ]),
                      onChanged: (value) =>
                          setState(() => fields['gender']!.text = value)),
                  if (optionsFailure != null)
                    TextButton(
                        onPressed: loadOptions,
                        child: Text(
                            'فهرست جنسیت دریافت نشد (${failureMessage(optionsFailure)})؛ تلاش دوباره')),
                  AsoudFormDateField(
                      controller: fields['birth']!,
                      label: 'تاریخ تولد',
                      labelOutside: true,
                      clearable: true,
                      enabled: !saving,
                      errorText: birthError),
                  AsoudFormDateField(
                      controller: fields['joining']!,
                      label: 'تاریخ شروع همکاری',
                      labelOutside: true,
                      clearable: true,
                      enabled: !saving),
                ]),
          ]));
}

/// The stored person unchanged, plus the employee role. Bank data is left alone
/// and HR data of an existing Employee is not touched by the server.
PartyProfile _withEmployeeRole(PartyProfile p) => PartyProfile(
      id: p.id,
      revision: p.revision,
      employee: p.employee,
      company: p.company,
      kind: p.kind,
      displayName: p.displayName,
      firstName: p.firstName,
      lastName: p.lastName,
      roles: {...p.roles, PartyRole.employee},
      nationalId: p.nationalId,
      mobile: p.mobile,
      phone: p.phone,
      email: p.email,
      website: p.website,
      province: p.province,
      city: p.city,
      address: p.address,
      postalCode: p.postalCode,
      bankName: p.bankName,
      iban: p.iban,
      accountNumber: p.accountNumber,
      cardNumber: p.cardNumber,
      accountHolder: p.accountHolder,
      bankChanged: false,
      birthDate: p.birthDate,
      employeeGender: p.employeeGender,
      dateOfJoining: p.dateOfJoining,
      fatherName: p.fatherName,
      birthCertificateNumber: p.birthCertificateNumber,
      birthCertificateIssuePlace: p.birthCertificateIssuePlace,
      employmentType: p.employmentType,
      jobTitle: p.jobTitle,
      department: p.department,
      description: p.description,
      aliasName: p.aliasName,
      managerName: p.managerName,
      registrationNumber: p.registrationNumber,
      economicCode: p.economicCode,
      foundingDate: p.foundingDate,
      secondaryPhone: p.secondaryPhone,
      creditLimit: p.creditLimit,
      openingBalance: p.openingBalance,
      balanceType: p.balanceType,
      region: p.region,
      neighborhood: p.neighborhood,
      plaque: p.plaque,
      unit: p.unit,
      latitude: p.latitude,
      longitude: p.longitude,
      employeeRoles: p.employeeRoles,
      detailGroups: p.detailGroups,
    );
