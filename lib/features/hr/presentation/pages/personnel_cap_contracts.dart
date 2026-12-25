part of 'personnel_page.dart';

/// Capability (A): Contracts & Promotion.
class PersonnelContractsSlot extends StatelessWidget {
  const PersonnelContractsSlot({
    required this.file,
    required this.profileId,
    required this.canEdit,
    this.repository,
    this.onRefresh,
    this.profile,
    this.personnel,
    super.key,
  });

  final PersonnelFile? file;
  final String profileId;
  final bool canEdit;
  final PersonnelFileRepository? repository;
  final Future<void> Function()? onRefresh;
  final Map<String, dynamic>? profile;
  final PersonnelRepository? personnel;

  @override
  Widget build(BuildContext context) {
    final file = this.file;
    if (file == null) return const SizedBox.shrink();
    final section = file.sectionStates['contracts'];
    if (!file.contractsVisible || section == 'forbidden') {
      return const Text('مجوز مشاهدهٔ قرارداد در این دفتر وجود ندارد.');
    }
    if (section == 'error' || section == 'unavailable' && file.header.linked) {
      return Column(children: [
        const Text('اطلاعات قرارداد در دسترس نیست.'),
        if (onRefresh != null)
          TextButton(onPressed: onRefresh, child: const Text('تلاش دوباره')),
      ]);
    }
    final missing = file.employment.missingFields;
    final blocked = missing.any((field) => field.blocking);
    final people = personnel;

    final current = currentContract(file);
    final history = file.contracts.where((c) => c != current && c.state != 'addendum').toList();
    final repo = repository;
    final company = file.reference.companyId ?? profile?['company']?.toString();
    final employeeId = file.reference.employeeId;
    final staff = employeeId == null ? null : EmployeeOption(
      id: employeeId, name: profile?['display_name']?.toString() ?? '',
      code: file.reference.displayPersonnelNumber ?? '',
      unit: profile?['department_label']?.toString() ?? '',
      jobTitle: profile?['job_title_label']?.toString() ?? '',
    );
    Widget card(ContractSummary contract) => _CapContractCard(
        contract: contract, repository: repo,
        renewals: file.contracts.where((row) => row.renewedFrom == contract.name).toList(),
        addenda: file.contracts.where((row) => row.addendumOf == contract.name).toList(),
        parentNumber: file.contracts.where((row) => row.name == contract.renewedFrom).firstOrNull?.number,
        overlapping: [
          for (final row in file.contracts)
            if (contract.overlaps.contains(row.name))
              row.number.isNotEmpty ? row.number : capDate(row.startDate),
        ],
        onEdit: !canEdit || repo == null || people == null || company == null ||
                !contract.externalRecord || contract.docstatus != 0 ? null : () async {
          try {
            final detail = await ServerHrContractsRepository(people.client)
                .getContract(company: company, id: contract.name);
            if (!context.mounted) return;
            if (detail.externalTerms == null || detail.staffId != employeeId) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('مجوز ویرایش این پیش‌نویس در دسترس نیست.')));
              return;
            }
            final saved = await Navigator.push<bool>(context, MaterialPageRoute(
              builder: (_) => ContractFormPage(profileId: profileId, repository: repo, profile: profile,
                existingContract: contract, existingTerms: detail.externalTerms, existingRevision: detail.externalRevision),
            ));
            if (saved == true && context.mounted && onRefresh != null) await onRefresh!();
          } catch (error) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(capError(error))));
            }
          }
        },
        onRenew: !canEdit || !contract.canRenew || personnel == null || company == null
            ? null : () async {
                final client = personnel!.client;
                if (!client.isAuthenticated) return;
                final contracts = ServerHrContractsRepository(client);
                try {
                  final parent = await contracts.getContract(company: company, id: contract.name);
                  if (!context.mounted) return;
                  final saved = await Navigator.push<bool>(context, MaterialPageRoute(
                    builder: (_) => HrContractIssuePage(company: company, repository: contracts,
                        templateRepository: ServerHrContractTemplateRepository(client), renewalOf: parent),
                  ));
                  if (saved == true && context.mounted && onRefresh != null) await onRefresh!();
                } catch (error) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(capError(error))));
                }
              });

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // An older server names no field, so the reason is still given in words.
      if (missing.isEmpty && profile?['needs_employee_details'] == true)
        const Text('قراردادی ثبت نشده است. برای ثبت قرارداد، ابتدا اطلاعات استخدامی را تکمیل کنید.'),
      if (missing.isNotEmpty)
        PersonnelMissingFields(
          fields: missing,
          // An unlinked person has no edit rights yet; the opener checks them.
          onOpen: people == null || !(canEdit || blocked)
              ? null
              : (field) async {
                  final saved = await openPersonnelSection(context, field,
                      profileId: profileId, repository: people,
                      fileRepository: repo);
                  if (saved && onRefresh != null) await onRefresh!();
                },
        ),
      capSectionTitle('قرارداد فعلی'),
      Wrap(spacing: 8, runSpacing: 4, children: [
        if (company != null && staff != null && people?.client.isAuthenticated == true)
          OutlinedButton.icon(
            onPressed: () async {
              final client = people!.client;
              await Navigator.push<void>(context, MaterialPageRoute(
                builder: (_) => HrContractsPage(company: company,
                  repository: ServerHrContractsRepository(client),
                  templateRepository: ServerHrContractTemplateRepository(client),
                  scopedEmployee: staff, canIssue: canEdit && !blocked),
              ));
              if (context.mounted && onRefresh != null) await onRefresh!();
            },
            icon: const Icon(Icons.manage_search),
            label: const Text('فهرست و صدور قرارداد'),
          ),
        if (canEdit && !blocked && repo != null)
          OutlinedButton.icon(
            onPressed: () async {
              final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ContractFormPage(
                          profileId: profileId,
                          repository: repo,
                          profile: profile,
                          personnel: personnel,
                          existing: {for (final row in file.contracts) row.name})));
              if (saved == true && onRefresh != null) await onRefresh!();
            },
            icon: const Icon(Icons.add, size: 18),
            label: const Text('ثبت قرارداد خارجی موجود'),
          ),
      ]),
      if (current == null)
        const Text(capEmpty)
      else
        card(current),
      capSectionTitle('سوابق قراردادها'),
      if (history.isEmpty)
        const Text(capEmpty)
      else
        for (final contract in history)
          card(contract),
      const SizedBox(height: 12),
    ]);
  }
}

/// The missing employment values by name, each with a way to its section.
class PersonnelMissingFields extends StatelessWidget {
  const PersonnelMissingFields({required this.fields, this.onOpen, super.key});
  final List<MissingField> fields;
  final Future<void> Function(String field)? onOpen;

  @override
  Widget build(BuildContext context) => Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
                fields.any((field) => field.blocking)
                    ? 'برای ثبت قرارداد، ابتدا این موارد را تکمیل کنید:'
                    : 'اطلاعات استخدامی ناقص:',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            for (final field in fields)
              Row(children: [
                Expanded(child: Text(field.label, style: const TextStyle(fontSize: 12))),
                if (onOpen != null)
                  TextButton(
                      key: ValueKey('missing-${field.field}'),
                      onPressed: () => onOpen!(field.field),
                      child: const Text('تکمیل')),
              ]),
          ]),
        ),
      );
}

class _CapContractCard extends StatelessWidget {
  const _CapContractCard({required this.contract, this.repository,
    required this.renewals, required this.addenda, this.parentNumber, this.onRenew, this.onEdit,
    this.overlapping = const []});
  final List<String> overlapping;
  final ContractSummary contract;
  final PersonnelFileRepository? repository;
  final List<ContractSummary> renewals;
  final List<ContractSummary> addenda;
  final String? parentNumber;
  final VoidCallback? onRenew;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: CapChip(contractStateLabel(contract),
                color: contractStateColor(contract))),
        const SizedBox(height: 6),
        CapRows(values: {
          'شماره قرارداد': capText(contract.number),
          'نوع قرارداد': capText(contract.contractType),
          if (contract.renewedFrom.isNotEmpty) 'تمدید قرارداد': capText(parentNumber),
          'تاریخ شروع': capDate(contract.startDate),
          'تاریخ پایان': capDate(contract.endDate),
          if (contract.signedOn.isNotEmpty) 'تاریخ واقعی امضا': capDate(contract.signedOn.split(' ').first),
          if (contract.signatureMethod == 'physical') 'روش امضا': 'امضای فیزیکی ثبت‌شده',
          'زمان باقی‌مانده': daysRemainingLabel(contract),
          if (contract.file == null) 'فایل قرارداد': 'پیوست نشده',
        }),
        if (overlapping.isNotEmpty)
          Text('هم‌پوشانی بازه با قرارداد: ${overlapping.join('، ')}',
              style: const TextStyle(fontSize: 11, color: AsoudColors.warning)),
        if (renewals.isNotEmpty) ...[
          capSectionTitle('تمدیدهای مرتبط'),
          for (final renewal in renewals)
            CapRows(values: {
              'شماره سند': capText(renewal.number),
              'تاریخ ثبت': capDate(renewal.registeredOn),
              'وضعیت': capText(renewal.renewalStatus, fallback: contractStateLabel(renewal)),
              'تاریخ اثر': capDate(renewal.startDate),
            }),
        ],
        if (addenda.isNotEmpty) ...[
          capSectionTitle('الحاقیه‌های مرتبط'),
          for (final item in addenda)
            CapRows(values: {
              'شماره سند': capText(item.number),
              'تاریخ ثبت': capDate(item.registeredOn),
              'وضعیت': capText(item.renewalStatus,
                fallback: item.docstatus == 1 ? 'نهایی' : 'پیش‌نویس'),
              'تاریخ اثر': capDate(item.startDate),
            }),
        ],
        if (onRenew != null)
          OutlinedButton(onPressed: onRenew, child: const Text('تمدید قرارداد')),
        if (onEdit != null)
          OutlinedButton(onPressed: onEdit, child: const Text('ادامهٔ پیش‌نویس موجود')),
        if (contract.file != null && repository != null)
          OutlinedButton.icon(
              onPressed: () => savePersonnelFileAttachment(
                  context, () => repository!.contractFile(contract.name)),
              icon: const Icon(Icons.download_outlined),
              label: const Text('مشاهده فایل')),
      ]));
}

class ContractFormPage extends StatefulWidget {
  const ContractFormPage(
      {required this.profileId,
      required this.repository,
      this.profile,
      this.personnel,
      this.existing = const {},
      this.existingContract,
      this.existingTerms,
      this.existingRevision,
      super.key});
  final String profileId;
  final PersonnelFileRepository repository;
  final Map<String, dynamic>? profile;
  final PersonnelRepository? personnel;

  /// Contracts before this save, to tell which row the server added.
  final Set<String> existing;
  final ContractSummary? existingContract;
  final String? existingTerms;
  final String? existingRevision;
  @override
  State<ContractFormPage> createState() => _ContractFormPageState();
}

class _ContractFormPageState extends State<ContractFormPage> {
  final formKey = GlobalKey<FormState>();
  final start = TextEditingController(),
      end = TextEditingController(),
      terms = TextEditingController(),
      externalNumber = TextEditingController(),
      signedOn = TextEditingController();
  bool signed = false, submit = false, saving = false, confirming = false;
  PlatformFile? attachment;
  String? error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingContract;
    if (existing == null) return;
    start.text = existing.startDate;
    end.text = existing.endDate;
    externalNumber.text = existing.number;
    terms.text = widget.existingTerms ?? '';
    signed = existing.isSigned;
    signedOn.text = existing.signedOn.split(' ').first;
  }

  FrappeApiClient? get _contractClient {
    try {
      final client = widget.personnel?.client;
      return client?.isAuthenticated == true ? client : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    start.dispose();
    end.dispose();
    terms.dispose();
    externalNumber.dispose();
    signedOn.dispose();
    super.dispose();
  }

  Future<void> pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
          withData: true,
          type: FileType.custom,
          allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png']);
      if (result == null || !mounted) return;
      final file = result.files.single;
      if (file.bytes == null ||
          file.bytes!.isEmpty ||
          file.size > 5 * 1024 * 1024 ||
          file.bytes!.length > 5 * 1024 * 1024 ||
          !['pdf', 'jpg', 'jpeg', 'png']
              .contains(file.extension?.toLowerCase())) {
        setState(() => error = 'فایل معتبر تا ۵ مگابایت انتخاب کنید.');
        return;
      }
      setState(() {
        attachment = file;
        error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => error = 'انتخاب فایل انجام نشد؛ دوباره تلاش کنید.');
      }
    }
  }

  Future<void> save() async {
    if (saving || confirming) return;
    if (widget.profile?['needs_employee_details'] == true) {
      setState(() => error = 'ابتدا پرونده پرسنلی را تکمیل کنید؛ سپس قرارداد را ثبت کنید.');
      return;
    }
    if (!formKey.currentState!.validate()) {
      setState(() => error = 'فیلدهای مشخص‌شده در بخش‌های فرم را بررسی کنید.');
      return;
    }
    final startText = start.text.trim();
    final endText = end.text.trim();
    final actualSignature = DateTime.tryParse(signedOn.text);
    final now = DateTime.now();
    if (signed && (actualSignature == null || actualSignature.isAfter(DateTime(now.year, now.month, now.day)))) {
      setState(() => error = 'تاریخ واقعی امضای فیزیکی را وارد کنید.');
      return;
    }
    if (startText.isNotEmpty && endText.isNotEmpty) {
      try {
        if (DateTime.parse(endText).isBefore(DateTime.parse(startText))) {
          setState(() => error = 'تاریخ پایان نباید پیش از تاریخ شروع باشد.');
          return;
        }
      } catch (_) {}
    }
    if (submit) {
      confirming = true;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('ثبت نهایی قرارداد؟'),
          content: const Text('پس از ثبت نهایی، قرارداد از این فرم قابل ویرایش نیست.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false),
                child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true),
                child: const Text('ثبت نهایی')),
          ],
        ),
      );
      confirming = false;
      if (!mounted || confirmed != true || saving) return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final contracts = await widget.repository.saveContract(
          profileId: widget.profileId,
          startDate: startText,
          endDate: endText.isEmpty ? null : endText,
          terms: terms.text.trim(),
          contract: widget.existingContract?.name,
          externalRevision: widget.existingRevision,
          isSigned: signed,
          externalNumber: externalNumber.text.trim().isEmpty ? null : externalNumber.text.trim(),
          signedOn: signed ? signedOn.text : null,
          submit: submit,
          filename: attachment?.name,
          fileBase64:
              attachment == null ? null : base64Encode(attachment!.bytes!));
      if (!mounted) return;
      if (contracts.any((row) =>
          !widget.existing.contains(row.name) && row.overlaps.isNotEmpty)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('ثبت شد. بازهٔ این قرارداد با قرارداد دیگری هم‌پوشانی دارد.')));
      }
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = capError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AsoudFormPage(
          title: 'افزودن قرارداد',
          header: _personnelHeader(context, 'افزودن قرارداد'),
          keepSectionsMounted: true,
          subtitle: 'پرونده پرسنلی',
          formKey: formKey,
          saving: saving,
          error: error,
          onSave: save,
          children: [
            if (widget.profile != null && widget.personnel != null)
              _PersonnelEditorHeading(widget.profile!, widget.personnel!),
            AsoudFormSection(
                title: 'اطلاعات قرارداد',
                collapsible: false,
                fieldGap: 6,
                children: [
                  AsoudFormDateField(
                      controller: start,
                      label: 'تاریخ شروع',
                      labelOutside: true,
                      required: true,
                      enabled: !saving),
                  AsoudFormDateField(
                      controller: end,
                      label: 'تاریخ پایان',
                      labelOutside: true,
                      clearable: true,
                      enabled: !saving),
                  const Text(
                      'اینجا قرارداد موجود را در پرونده ثبت می‌کنید. در شرح، موضوع یا شمارهٔ قرارداد را بنویسید و در صورت وجود، فایل را پیوست کنید. برای ساخت و چاپ متن رسمی از «صدور سند قرارداد کار» استفاده کنید.'),
                if (_contractClient != null &&
                      (widget.profile?['company'] as String?)?.isNotEmpty ==
                          true &&
                      widget.profile?['needs_employee_details'] != true)
                    OutlinedButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                            final client = _contractClient;
                            if (client == null) return;
                              final issued = await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => HrContractIssuePage(
                                            company: widget.profile!['company']
                                                as String,
                                            initialEmployeeId:
                                                widget.profile!['employee_code']
                                                    as String?,
                                            repository:
                                                ServerHrContractsRepository(
                                                    client),
                                            templateRepository:
                                                ServerHrContractTemplateRepository(
                                                    client),
                                          )));
                              if (issued == true && context.mounted) {
                                Navigator.pop(context, true);
                              }
                            },
                      icon: const Icon(Icons.description_outlined),
                      label: const Text('صدور سند قرارداد کار'),
                    ),
                  AppTextField(controller: externalNumber, label: 'شماره قرارداد خارجی',
                    labelOutside: true, enabled: !saving, ltr: true),
                  AppTextField(
                      controller: terms,
                      label: 'شرح قرارداد',
                      labelOutside: true,
                      required: true,
                      maxLines: 4,
                      keyboardType: TextInputType.multiline,
                      enabled: !saving,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                              ? 'شرح قرارداد الزامی است.'
                              : null),
                  SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('امضا شده'),
                      subtitle: const Text('فقط وضعیت امضای قرارداد موجود را ثبت می‌کند؛ امضای دیجیتال نیست.'),
                      value: signed,
                      onChanged: saving
                          ? null
                          : (value) => setState(() => signed = value)),
                  if (signed) AsoudFormDateField(controller: signedOn,
                    label: 'تاریخ واقعی امضای فیزیکی', required: true, enabled: !saving),
                  SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('ثبت نهایی'),
                      subtitle: const Text('خاموش: ذخیره به‌صورت پیش‌نویس. روشن: ثبت و قفل برای ویرایش.'),
                      value: submit,
                      onChanged: saving
                          ? null
                          : (value) => setState(() => submit = value)),
                ]),
            AsoudFormSection(
                title: 'پیوست قرارداد',
                collapsible: false,
                children: [
                  if (attachment != null) Text(attachment!.name),
                  OutlinedButton.icon(
                      onPressed: saving ? null : pickFile,
                      icon: const Icon(Icons.attach_file),
                      label: const Text('انتخاب فایل')),
                  const Text('سند یا تصویر، حداکثر ۵ مگابایت',
                      style: TextStyle(fontSize: 11)),
                ]),
          ]);
}

class PersonnelPromotionSlot extends StatelessWidget {
  const PersonnelPromotionSlot({
    required this.profileId,
    required this.canEdit,
    required this.personnel,
    this.repository,
    this.onPromoted,
    this.profile,
    this.employmentOnly = false,
    this.changes,
    super.key,
  });

  final String profileId;
  final bool canEdit;
  final PersonnelRepository personnel;
  final PersonnelFileRepository? repository;
  final VoidCallback? onPromoted;
  final Map<String, dynamic>? profile;
  final bool employmentOnly;
  final Iterable<Map<String, dynamic>>? changes;

  @override
  Widget build(BuildContext context) {
    final repo = repository;
    final events = employmentOnly ? changes ?? const <Map<String, dynamic>>[] : const <Map<String, dynamic>>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (events.isNotEmpty) capSectionTitle('سابقهٔ تغییر نوع همکاری'),
      for (final event in events) Card(child: ListTile(
        title: Text([
          capText(event['from']?.toString()), '←', capText(event['to']?.toString()),
        ].join(' ')),
        subtitle: Text([
          capDate(event['effective_date']?.toString() ?? ''),
          switch (event['docstatus']) { 1 => 'اعمال‌شده', 2 => 'لغوشده', _ => 'پیش‌نویس' },
          if (event['by'] != null) event['by'].toString(),
          if (event['reason'] != null) event['reason'].toString(),
        ].join(' · ')),
      )),
      if (canEdit && repo != null) Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Card(
        color: Colors.white,
        child: ListTile(
          leading: const Icon(Icons.trending_up, color: Color(0xFF087B5A)),
          title: Text(employmentOnly ? 'ثبت تغییر نوع همکاری' : 'ثبت تغییرات سازمانی'),
          subtitle: Text(employmentOnly ? 'نوع جدید، تاریخ اثر و دلیل تغییر را ثبت کنید.' : profile?['chart_managed'] == true
              ? 'تغییر انتساب از ساختار سازمانی'
              : 'ارتقا، تغییر جایگاه یا انتقال در همین دفتر'),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () async {
            if (!employmentOnly && profile?['chart_managed'] == true) {
              await Navigator.push<void>(context, MaterialPageRoute(
                builder: (_) => OrganizationPage(company: '${profile!['company']}'),
              ));
              if (context.mounted) onPromoted?.call();
              return;
            }
            final saved = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                    builder: (_) => PromotionFormPage(
                        profileId: profileId,
                        repository: repo,
                        profile: profile,
                        employmentOnly: employmentOnly,
                        personnel: personnel)));
            if (saved == true && context.mounted) onPromoted?.call();
          },
        ),
      ),
      ),
    ]);
  }
}

class PromotionFormPage extends StatefulWidget {
  const PromotionFormPage(
      {required this.profileId,
      required this.repository,
      required this.personnel,
      this.profile,
      this.employmentOnly = false,
      super.key});
  final String profileId;
  final PersonnelFileRepository repository;
  final PersonnelRepository personnel;
  final Map<String, dynamic>? profile;
  final bool employmentOnly;
  @override
  State<PromotionFormPage> createState() => _PromotionFormPageState();
}

class _PromotionFormPageState extends State<PromotionFormPage> {
  final formKey = GlobalKey<FormState>();
  final date = TextEditingController(),
      designation = TextEditingController(),
      department = TextEditingController(),
      branch = TextEditingController(),
      employmentType = TextEditingController(),
      position = TextEditingController(),
      manager = TextEditingController(),
      remarks = TextEditingController();
  String managerMode = '';
  Map<String, dynamic> options = {};
  bool loading = true, saving = false, loaded = false;
  String? error;
  String initialDate = '';
  bool _confirming = false;
  Map<String, dynamic> get profile => widget.profile ?? const {};

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final c in [date, designation, department, branch, employmentType, position, manager, remarks]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final value = await widget.personnel.profileOptions(widget.profileId);
      if (mounted) {
        setState(() {
          options = value;
          if (date.text.isEmpty) {
            final now = DateTime.now();
            final today = '${value['office_today'] ?? now.toIso8601String().substring(0, 10)}';
            final joined = '${profile['date_of_joining'] ?? ''}';
            initialDate = joined.compareTo(today) > 0 ? joined : today;
            date.text = initialDate;
          }
          loaded = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = capError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    if (saving || loading || !loaded) return;
    if (!formKey.currentState!.validate()) {
      setState(() => error = 'فیلدهای مشخص‌شده در بخش‌های فرم را بررسی کنید.');
      return;
    }
    final effective = DateTime.tryParse(date.text);
    final joined = DateTime.tryParse('${profile['date_of_joining'] ?? ''}');
    if (effective == null || (joined != null && effective.isBefore(joined))) {
      setState(() => error = 'تاریخ مؤثر معتبر نیست یا پیش از شروع همکاری است.');
      return;
    }
    if (_changes.isEmpty && position.text.isEmpty && managerMode.isEmpty) {
      setState(
          () => error = widget.employmentOnly ? 'نوع همکاری جدید را انتخاب کنید.' : 'حداقل یک تغییر سازمانی انتخاب کنید.');
      return;
    }
    if (remarks.text.trim().isEmpty ||
        managerMode == 'manual' && manager.text.isEmpty) {
      setState(() => error = 'دلیل تغییر را بنویسید و برای حالت دستی یک مدیر انتخاب کنید.');
      return;
    }
    String? selected(TextEditingController c, String key) =>
        c.text.trim().isEmpty || c.text == '${profile[key] ?? ''}' ? null : c.text.trim();
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.addPromotion(
          profileId: widget.profileId,
          promotionDate: date.text.trim(),
          designation: selected(designation, 'job_title'),
          department: selected(department, 'department'),
          branch: selected(branch, 'branch'),
          positionCode: position.text.isEmpty ? null : position.text,
          managerMode: managerMode.isEmpty ? null : managerMode,
          manager: managerMode == 'manual' ? manager.text : null,
          employmentType: selected(employmentType, 'employment_type'),
          remarks: remarks.text.trim().isEmpty ? null : remarks.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = capError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  List<(String, String, String)> get _changes => [
    for (final (controller, key, label) in [
      (department, 'department', 'واحد سازمانی'),
      (designation, 'job_title', 'جایگاه شغلی'),
      (branch, 'branch', 'شعبه'),
      (employmentType, 'employment_type', 'نوع همکاری'),
    ])
      if (controller.text.isNotEmpty && controller.text != '${profile[key] ?? ''}')
        (label, _valueOf(profile, key, capEmpty),
          _personnelLinkOptions(options, key)[controller.text] ?? controller.text),
  ];

  Future<void> _cancel() async {
    if (_confirming || saving) return;
    if (_changes.isNotEmpty || position.text.isNotEmpty || managerMode.isNotEmpty ||
        remarks.text.isNotEmpty || date.text != initialDate) {
      _confirming = true;
      final result = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('خروج بدون ذخیره؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ادامه ویرایش')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('خروج بدون ذخیره')),
          ],
        ),
      );
      _confirming = false;
      if (result != true) return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: AsoudFormPage(
          title: widget.employmentOnly ? 'ثبت تغییر نوع همکاری' : 'ثبت تغییرات سازمانی',
          header: _personnelHeader(context, widget.employmentOnly ? 'ثبت تغییر نوع همکاری' : 'ثبت تغییرات سازمانی'),
          keepSectionsMounted: true,
          subtitle: 'پرونده پرسنلی',
          formKey: formKey,
          saving: saving,
          canSave: loaded && !loading,
          error: error,
          onSave: save,
          onCancel: _cancel,
          children: [
            if (widget.profile != null)
              _PersonnelEditorHeading(widget.profile!, widget.personnel),
            if (widget.employmentOnly)
              _HrInfoCard(title: 'اطلاعات استخدامی فعلی', personal: true,
                  values: {'نوع همکاری': _valueOf(profile, 'employment_type', capEmpty)})
            else _HrInfoCard(title: 'اطلاعات سازمانی فعلی', personal: true, values: {
              'سازمان': capText(profile['organization_label']?.toString()),
              'دفتر کار': capText(profile['office_label']?.toString()),
              'واحد سازمانی': _valueOf(profile, 'department', capEmpty),
              'جایگاه شغلی': _valueOf(profile, 'job_title', capEmpty),
              'مدیر مستقیم': capText(profile['reports_to_label']?.toString(), fallback: 'تخصیص نیافته'),
            }),
            if (loading) const LinearProgressIndicator(),
            if (!loaded && !loading)
              TextButton(onPressed: load, child: const Text('تلاش دوباره')),
            AsoudFormSection(
                title: 'اطلاعات تغییر',
                collapsible: false,
                fieldGap: 12,
                children: [
                  AsoudFormDateField(
                      controller: date,
                      label: 'تاریخ مؤثر تغییر',
                      labelOutside: true,
                      required: true,
                      enabled: !saving),
                  if (widget.employmentOnly)
                    _promotionSelect(employmentType, 'employment_type', 'نوع همکاری جدید')
                  else if (profile['position_id'] != null) ...[
                    _promotionSelect(position, 'organization_positions', 'جایگاه سازمانی مقصد'),
                    if (managerMode.isEmpty && position.text.isEmpty)
                      _promotionSelect(branch, 'branch', 'شعبه جدید'),
                    DropdownButtonFormField<String>(
                      initialValue: managerMode,
                      decoration: const InputDecoration(labelText: 'حالت تعیین مدیر'),
                      items: const [
                        DropdownMenuItem(value: '', child: Text('بدون تغییر مدیر')),
                        DropdownMenuItem(value: 'automatic', child: Text('خودکار از چارت')),
                        DropdownMenuItem(value: 'manual', child: Text('انتخاب دستی')),
                      ],
                      onChanged: saving ? null : (value) => setState(() {
                        managerMode = value ?? '';
                        if (managerMode.isNotEmpty) branch.clear();
                      }),
                    ),
                    Text('مدیر پیشنهادی چارت: $_suggestedManager'),
                    if (managerMode == 'manual')
                      _promotionSelect(manager, 'reports_to', 'مدیر مستقیم جدید'),
                  ] else for (final field in [
                    (position, 'organization_positions', 'اولین جایگاه سازمانی'),
                    if (position.text.isEmpty) ...[
                    (department, 'department', 'واحد جدید'),
                    (designation, 'job_title', 'عنوان شغلی جدید'),
                    (branch, 'branch', 'شعبه جدید')
                    ],
                  ])
                    _promotionSelect(field.$1, field.$2, field.$3),
                  AppTextField(
                      controller: remarks,
                      label: 'دلیل تغییر',
                      maxLines: 4,
                      labelOutside: true,
                      keyboardType: TextInputType.multiline,
                      enabled: !saving),
                ]),
            if (_changes.isNotEmpty)
              _HrInfoCard(title: 'خلاصه تغییرات', personal: true, values: {
                for (final (label, before, after) in _changes) label: '$before ← $after',
              }),
            const Text('تغییر با تاریخ آینده پیش‌نویس می‌ماند و خودکار اعمال نمی‌شود. انتقال بین دفاتر از این فرم انجام نمی‌شود.'),
          ]));

  String get _suggestedManager {
    final selected = position.text.isEmpty ? profile['position_id'] : position.text;
    final raw = options['organization_positions'];
    final row = raw is List ? raw.whereType<Map>().where((entry) => entry['name'] == selected).firstOrNull : null;
    return _personnelLinkOptions(options, 'reports_to')[row?['manager']] ?? 'تخصیص نیافته';
  }

  Widget _promotionSelect(
      TextEditingController controller, String key, String label) {
    final choices = _personnelLinkOptions(options, key);
    if (key == 'reports_to') choices.remove(profile['employee_code']?.toString());
    if (key == 'job_title' && options['job_departments'] is Map) {
      final units = options['job_departments'] as Map;
      final destination = department.text.isNotEmpty ? department.text : profile['department'];
      choices.removeWhere((id, _) =>
          units[id] is List && (units[id] as List).isNotEmpty &&
          !(units[id] as List).contains(destination));
    }
    final current = controller.text;
    final value = choices[current] ?? (current.isEmpty
        ? key == 'organization_positions' ? profile['position_label']?.toString() : _valueOf(profile, key, '')
        : current);
    final enabled = !saving && !loading && loaded && choices.isNotEmpty;
    return AppSelectField(
      label: label,
      labelOutside: true,
      value: current,
      displayValue: value,
      hint:
          choices.isEmpty && loaded ? 'گزینه‌ای تعریف نشده است' : 'انتخاب کنید',
      enabled: enabled,
      onPick: enabled
          ? () => showAppOptionSheet(context,
                  title: label,
                  current: current,
                  searchable: true,
                  options: [
                    if (current.isNotEmpty) const AppOption('', 'بدون تغییر'),
                    for (final option in choices.entries)
                      AppOption(option.key, option.value),
                  ])
          : null,
      onChanged: (selection) => setState(() {
        controller.text = selection;
        if (key == 'organization_positions' && selection.isNotEmpty) {
          branch.clear();
          department.clear();
          designation.clear();
        }
      }),
    );
  }
}
