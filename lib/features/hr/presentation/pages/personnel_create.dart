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
  late final _onboarding = HrOnboardingRepository(widget.repository.client);
  ({int session, int office})? initialScope;
  late String company = widget.company;
  String identityRequestId = newIdentityRequestId();
  final fields = {
    for (final key in const [
      'first',
      'last',
      'national',
      'mobile',
      'email',
      'gender',
      'birth',
      'joining',
      'personnelNumber',
      'manualPersonCode',
    ])
      key: TextEditingController()
  };
  PersonnelRegistrationOptions? options;
  List<Office> offices = const [];
  PersonnelIdentityCandidate? candidate;
  PersonnelRegistration? registration;
  String? branchId, employmentType, accountFeedback;
  String? error, birthError;
  Object? optionsFailure, officesFailure;
  bool saving = false, searching = false, leaving = false, loadingOptions = false;
  bool openingFile = false, openingAccount = false;

  bool get modern => options?.supportsRegistration == true;
  bool get registrationReady => optionsFailure == null &&
      (modern || options?.supportsLegacyRegistration == true);
  bool get needsManualCode => modern && candidate == null &&
      options?.requiresManualPersonCode == true;
  bool get additionalEmploymentBlocked => candidate?.hasEmployee == true &&
      options?.canCreateAdditionalEmployment != true;
  bool get dirty => candidate != null || branchId != null || employmentType != null ||
      fields.values.any((field) => field.text.isNotEmpty);
  bool get canSaveInitialProfile => candidate == null && branchId == null &&
      employmentType == null && value('personnelNumber') == null &&
      ['gender', 'birth', 'joining'].any((key) => value(key) == null);
  List<String>? get genders => options?.genders;
  Office? get selectedOffice => offices.where((office) => office.companyId == company).firstOrNull;
  List<String> get branches => selectedOffice?.branches ?? const [];
  String text(String key) => fields[key]!.text.trim();
  String? value(String key) => text(key).isEmpty ? null : text(key);
  String? digits(String key) =>
      text(key).isEmpty ? null : toLatinDigits(text(key));

  @override
  void initState() {
    super.initState();
    initialScope = _onboarding.sessionScope;
    for (final key in ['birth', 'joining', 'personnelNumber']) {
      fields[key]!.addListener(() {
        if (mounted && modern) setState(() {});
      });
    }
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
    final selectedCompany = company;
    setState(() {
      optionsFailure = null;
      options = null;
      loadingOptions = true;
    });
    try {
      final result = await _onboarding.options(selectedCompany);
      if (!mounted || company != selectedCompany) return;
      setState(() => options = result);
      if (result.supportsRegistration && offices.isEmpty) {
        await _loadOffices();
      }
    } catch (failure) {
      if (mounted && company == selectedCompany) setState(() => optionsFailure = failure);
    } finally {
      if (mounted && company == selectedCompany) {
        setState(() => loadingOptions = false);
      }
    }
  }

  Future<void> _loadOffices() async {
    setState(() => officesFailure = null);
    try {
      final result = await _onboarding.offices();
      if (mounted) setState(() => offices = result);
    } catch (failure) {
      if (mounted) setState(() => officesFailure = failure);
    }
  }

  Future<void> _changeCompany(String value) async {
    if (value == company || saving || searching || !_scopeIsCurrent()) return;
    setState(() {
      company = value;
      candidate = null;
      branchId = null;
      employmentType = null;
      options = null;
      identityRequestId = newIdentityRequestId();
      fields['gender']!.clear();
      fields['birth']!.clear();
      fields['personnelNumber']!.clear();
      fields['manualPersonCode']!.clear();
      error = null;
    });
    await loadOptions();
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
    if (registration != null) {
      _leave(true);
      return;
    }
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
    if (!_scopeIsCurrent()) return;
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
      if (!_scopeIsCurrent()) return;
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

  Future<void> save({bool initialProfileOnly = false}) async {
    if (saving || searching || loadingOptions || additionalEmploymentBlocked ||
        !_scopeIsCurrent() || !formKey.currentState!.validate()) {
      return;
    }
    if (initialProfileOnly && !canSaveInitialProfile) return;
    if (!initialProfileOnly && !registrationReady) {
      setState(() => error = optionsFailure != null ? failureMessage(optionsFailure)
        : 'قابلیت ثبت همکاری در این سرور تأیید نشده است؛ تنظیمات را دوباره دریافت کنید.');
      return;
    }
    final birth = DateTime.tryParse(candidate?.birthDate ?? text('birth'));
    if (birth != null && birth.isAfter(DateTime.now())) {
      setState(() => birthError = 'تاریخ تولد نمی‌تواند در آینده باشد.');
      return;
    }
    if (modern && !initialProfileOnly) {
      await _registerEmployment();
      return;
    }
    if (!modern && !initialProfileOnly && company != widget.company) {
      setState(() => error = 'امکان ثبت پرسنل در شرکت انتخاب‌شده تأیید نشد. اطلاعات دفتر را دوباره دریافت کنید.');
      return;
    }
    setState(() {
      saving = true;
      birthError = null;
    });
    final group = await _employeeGroup();
    if (!mounted) return;
    if (!_scopeIsCurrent()) return;
    await _save(
        PartyProfile(
          company: company,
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
          manualPersonCode: needsManualCode ? digits('manualPersonCode')?.toUpperCase() : null,
          detailGroups: {if (group != null) group},
        ),
        groups: {if (group != null) group});
  }

  Future<void> _registerEmployment() async {
    final selected = candidate;
    final gender = selected?.gender ?? value('gender');
    final birth = selected?.birthDate ?? value('birth');
    final joining = value('joining');
    if (gender == null || birth == null || joining == null) {
      setState(() => error = 'برای ثبت همکاری، جنسیت، تاریخ تولد و تاریخ شروع همکاری را تکمیل کنید.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
      birthError = null;
    });
    try {
      final group = selected == null ? await _employeeGroup() : null;
      if (!mounted) return;
      if (!_scopeIsCurrent()) return;
      final result = await _onboarding.register(
        company: company,
        firstName: selected == null
            ? text('first')
            : selected.firstName ?? ((options?.version ?? 1) < 2 ? selected.displayName : null),
        lastName: selected == null ? value('last') : selected.lastName,
        nationalId: selected == null ? digits('national') : null,
        mobile: selected == null ? digits('mobile') : null,
        email: selected == null ? value('email') : null,
        gender: gender,
        birthDate: birth,
        dateOfJoining: joining,
        branchId: branchId,
        employmentType: employmentType,
        personnelNumber: options?.canSetPersonnelNumber == true ? digits('personnelNumber') : null,
        manualPersonCode: needsManualCode ? digits('manualPersonCode')?.toUpperCase() : null,
        detailGroups: [if (group != null) group],
        accountMode: 'none',
        profileId: selected?.profileId,
        newEmployment: selected?.hasEmployee == true,
        identityRequestId: identityRequestId,
      );
      if (!mounted) return;
      if (result.companyId != company ||
          (result.employeeId != null && branchId != null && result.branchId != branchId) ||
          (result.employeeId == null &&
              (!result.identityReviewRequired || result.profileId == null))) {
        throw const ApiException.protocol();
      }
      setState(() => registration = result);
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> search() async {
    if (saving || searching || loadingOptions || !registrationReady || !_scopeIsCurrent()) return;
    final people = context.read<PartyRepository?>();
    if (!modern && people == null) return;
    var query = toLatinDigits(text('national'));
    if (query.isEmpty) {
      final input = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('جست‌وجوی شخص در شرکت انتخاب‌شده'),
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
      if (modern) {
        await _pickVerifiedIdentity(query);
        return;
      }
      final rows = (await people!.list(company: company, search: query))
          .where((person) =>
              person.company == company &&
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

  Future<void> _pickVerifiedIdentity(String query) async {
    final rows = await _onboarding.findVerifiedCandidates(company: company, query: query);
    if (!mounted) return;
    if (rows.isEmpty) {
      setState(() => error = 'هویت تأییدشده‌ای با این مشخصات در شرکت انتخاب‌شده پیدا نشد.');
      return;
    }
    final id = await showAppOptionSheet(context,
      title: 'انتخاب هویت تأییدشده',
      searchable: true,
      options: [for (final row in rows) AppOption(row.profileId,
        row.hasEmployee ? '${row.displayName} · دارای همکاری قبلی' : row.displayName)],
    );
    if (!mounted || id == null) return;
    setState(() {
      candidate = rows.firstWhere((row) => row.profileId == id);
      fields['gender']!.clear();
      fields['birth']!.clear();
      error = null;
    });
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

  AppSelectField _picker(String label, String? value, List<AppOption> choices,
      ValueChanged<String> onChanged, {bool required = false, String? helper}) =>
      AppSelectField(
        label: label,
        labelOutside: true,
        value: value,
        displayValue: choices.where((option) => option.value == value).firstOrNull?.label,
        hint: 'انتخاب کنید',
        helperText: helper,
        required: required,
        enabled: !saving && !searching && !loadingOptions && choices.isNotEmpty,
        onPick: () => showAppOptionSheet(context, title: label,
            current: value, options: choices, searchable: choices.length > 10),
        onChanged: onChanged,
      );

  Widget _employmentOrganization() => AsoudFormSection(
        title: 'شرکت، شعبه و نوع استخدام',
        collapsible: false,
        fieldGap: 12,
        children: [
          _picker('شرکت', company, [
            AppOption(company, organizationLabel(selectedOffice?.name ?? company)),
            for (final office in offices)
              if (office.companyId.isNotEmpty && office.companyId != company)
                AppOption(office.companyId, organizationLabel(office.name)),
          ], _changeCompany, required: true),
          if (officesFailure case final failure?)
            TextButton(onPressed: saving ? null : _loadOffices,
                child: Text('${failureMessage(failure)} · دریافت دوبارهٔ شرکت‌ها و شعبه‌ها')),
          _picker('شعبه', branchId ?? '', [
            if (branches.isNotEmpty) const AppOption('', 'بدون شعبه'),
            for (final branch in branches) AppOption(branch, organizationLabel(branch)),
          ], (value) => setState(() => branchId = value.isEmpty ? null : value),
              helper: branches.isEmpty ? 'شعبه‌ای برای انتخاب در دسترس نیست.' : null),
          _picker('نوع استخدام', employmentType ?? '', [
            if (options!.employmentTypes.isNotEmpty) const AppOption('', 'تعیین نشده'),
            for (final type in options!.employmentTypes)
              AppOption(type, options!.employmentTypeLabels[type] ?? organizationLabel(type)),
          ], (value) => setState(() => employmentType = value.isEmpty ? null : value)),
          if (options?.canSetPersonnelNumber == true)
            _text('personnelNumber', 'شماره پرسنلی اختصاصی', ltr: true,
              check: (value) => RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(toLatinDigits(value))
                ? null : 'شماره پرسنلی باید حداکثر ۴۰ نویسه و شامل حرف لاتین، رقم، خط تیره یا زیرخط باشد.'),
          if (!additionalEmploymentBlocked)
            Text(candidate?.hasEmployee == true && options?.requiresDedicatedAdditionalNumber == true
                ? 'سرور برای همکاری جدید شمارهٔ پرسنلی مستقل اختصاص می‌دهد.'
                : 'شمارهٔ اختصاصی خالی بماند، کد مشترک شخص برای نمایش شمارهٔ پرسنلی به کار می‌رود.',
              style: const TextStyle(fontSize: 12, color: AsoudColors.muted)),
        ],
      );

  Future<void> _openFile(String id, String companyId) async {
    if (saving || openingFile || !_scopeIsCurrent()) return;
    openingFile = true;
    final otherCompany = companyId != widget.company;
    final repository = otherCompany ? widget.repository.scopedFor(companyId) : widget.repository;
    try {
      await Navigator.push<void>(context, MaterialPageRoute(
        builder: (_) => PersonnelDetailPage(
          id: id,
          repository: repository,
          scopeIsCurrent: () => initialScope == _onboarding.sessionScope,
          fileRepository: otherCompany ? PersonnelFileRepository(widget.repository.client,
            store: widget.repository.local, scopedCompany: companyId) : null,
        ),
      ));
    } finally {
      if (otherCompany) repository.dispose();
      openingFile = false;
    }
  }

  Future<void> _account(PersonnelRegistration result, String mode) async {
    if (openingAccount || !_scopeIsCurrent()) return;
    openingAccount = true;
    try {
      final account = await showDialog<PersonnelRegistration>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PersonnelAccountDialog(
          mode: mode,
          company: result.companyId,
          employeeId: result.employeeId!,
          repository: _onboarding,
        ),
      );
      if (!mounted || account == null) return;
      setState(() => accountFeedback = account.accountCreated
          ? 'حساب کاربری ایجاد شد و دعوت‌نامه ارسال شد.' : 'حساب کاربری متصل شد.');
    } finally {
      openingAccount = false;
    }
  }

  bool _scopeIsCurrent() {
    if (initialScope == _onboarding.sessionScope) return true;
    setState(() { saving = false; });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (initialScope != _onboarding.sessionScope) {
      return Scaffold(
        appBar: _personnelHeader(context, 'افزودن پرسنل'),
        body: const Center(child: ErrorState(failure: FrappeClient.queueContextChanged)),
      );
    }
    final result = registration;
    return PopScope<bool>(
      canPop: leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: result != null
          ? _PersonnelRegistrationResultPage(
              result: result,
              companyLabel: selectedOffice?.name ?? company,
              accountFeedback: accountFeedback,
              onOpenFile: () => _openFile(result.employeeId ?? result.profileId!, result.companyId),
              onAccount: (mode) => _account(result, mode),
              onFinish: () => _leave(true),
            )
          : AsoudFormPage(
          title: 'افزودن پرسنل',
          header: _personnelHeader(context, 'افزودن پرسنل'),
          keepSectionsMounted: true,
          formKey: formKey,
          saving: saving,
          saveLabel: modern ? 'ثبت همکاری' : 'ذخیره',
          canSave: registrationReady && !loadingOptions && !searching && !additionalEmploymentBlocked &&
              (!needsManualCode || options?.canAssignManualPersonCode == true),
          error: error,
          onSave: () => save(),
          onCancel: _cancel,
          children: [
            OutlinedButton.icon(
                onPressed: saving || searching || loadingOptions || !registrationReady ? null : search,
                icon: const Icon(Icons.person_search_outlined),
                label: const Text('جست‌وجوی شخص موجود')),
            const SizedBox(height: 10),
            if (candidate case final selected?)
              AsoudFormSection(
                  title: 'هویت تأییدشده', collapsible: false, children: [
                Text(selected.displayName),
                const Text('اطلاعات هویتی از پروندهٔ موجود استفاده می‌شود.'),
                if (additionalEmploymentBlocked)
                  const Text('سیاست شرکت برای این شخص اجازهٔ ثبت همکاری دیگری را نمی‌دهد.'),
                if (selected.hasEmployee)
                  TextButton(onPressed: saving ? null : () =>
                      _openFile(selected.employeeId!, company),
                    child: const Text('بازکردن پروندهٔ همکاری قبلی')),
                TextButton(onPressed: saving ? null : () => setState(() => candidate = null),
                    child: const Text('برداشتن انتخاب شخص')),
              ])
            else
            AsoudFormSection(
                title: 'مشخصات شخص',
                collapsible: false,
                fieldGap: 12,
                children: [
                  _text('first', 'نام', required: true),
                  _text('last', 'نام خانوادگی', required: !modern),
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
                  if (needsManualCode && options!.canAssignManualPersonCode)
                    _text('manualPersonCode', 'کد مشترک دستی', ltr: true, required: true),
                  if (needsManualCode && !options!.canAssignManualPersonCode)
                    const Text('مجوز تخصیص دستی کد مشترک شخص را ندارید.'),
                ]),
            if (candidate == null)
              AsoudFormSection(title: 'اطلاعات اختیاری', collapsible: true, children: [
                _text('email', 'ایمیل شخصی', ltr: true,
                  keyboard: TextInputType.emailAddress, check: IdentityValidators.email),
              ]),
            if (modern) _employmentOrganization(),
            AsoudFormSection(
                title: 'اطلاعات استخدام',
                collapsible: false,
                fieldGap: 12,
                children: [
                  if (!modern) const Text(
                      'با ثبت هر سه مورد، پرونده به اطلاعات استخدامی متصل می‌شود؛ بعداً هم قابل تکمیل است.',
                      style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
                  if (candidate?.gender == null) AppSelectField(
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
                            'تنظیمات ثبت دریافت نشد (${failureMessage(optionsFailure)})؛ تلاش دوباره')),
                  if (!loadingOptions && optionsFailure == null && !registrationReady)
                    const Text('قابلیت ثبت همکاری در این نسخهٔ سرور تأیید نشده است.'),
                  if (candidate?.birthDate == null) AsoudFormDateField(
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
            if (canSaveInitialProfile)
              TextButton(
                  onPressed: saving || searching || loadingOptions ||
                          (needsManualCode && !options!.canAssignManualPersonCode)
                      ? null : () => save(initialProfileOnly: true),
                  child: const Text('ذخیرهٔ پروندهٔ اولیه برای تکمیل بعدی')),
          ]));
  }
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
