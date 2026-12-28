import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/auth/personnel_representation.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart'
    show formatJalaliDateTimeIso, toPersianDigits;
import '../../../core/widgets/asoud_ui.dart';
import '../data/access_management_repository.dart';
import 'access_profiles_page.dart';

part 'office_access_layout.dart';
part 'office_account_create.dart';

String _accountEventLabel(String action) => switch (action) {
      'access.account_create' => 'ایجاد حساب',
      'account.office_disable' => 'غیرفعال‌سازی حساب',
      'account.office_enable' => 'فعال‌سازی مجدد حساب',
      'account.office_cancel_invitation' => 'لغو دعوت',
      'account.manual_invitation_issue' => 'صدور دعوت دستی',
      'account.invitation_send' => 'ارسال دعوت',
      'account.office_invitation_attempt' => 'تلاش ارسال یا صدور دعوت',
      'access.account_save' => 'ذخیرهٔ دسترسی‌ها',
      _ => 'تغییر حساب',
    };

class _AccountStateConfirmation extends StatefulWidget {
  const _AccountStateConfirmation({required this.action, required this.label});
  final String action, label;
  @override
  State<_AccountStateConfirmation> createState() =>
      _AccountStateConfirmationState();
}

class _AccountStateConfirmationState extends State<_AccountStateConfirmation> {
  String reason = '';

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(widget.label),
          content: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(switch (widget.action) {
                'disable' =>
                  'ورود این حساب در همهٔ دفترها متوقف می‌شود. سوابق و پروندهٔ پرسنلی حفظ می‌شوند.',
                'enable' =>
                  'ورود این حساب دوباره مجاز می‌شود. دعوت‌های قبلی معتبر نمی‌شوند.',
                _ =>
                  'کد و رمز موقت قبلی باطل می‌شوند. در صورت نیاز می‌توانید دعوت جدید صادر کنید.',
              }),
              const SizedBox(height: 12),
              TextField(
                maxLength: 250,
                decoration: const InputDecoration(
                    labelText: 'دلیل اقدام', hintText: 'رمز یا کد وارد نکنید'),
                onChanged: (value) => setState(() => reason = value.trim()),
              ),
            ],
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: reason.isEmpty
                    ? null
                    : () => Navigator.pop(context, reason),
                child: const Text('تأیید')),
          ],
        ),
      );
}

class OfficeUsersPage extends StatefulWidget {
  const OfficeUsersPage({required this.company, this.repository, this.initialProfile = '', super.key});
  final String company;
  final String initialProfile;
  final AccessManagementRepository? repository;
  @override
  State<OfficeUsersPage> createState() => _OfficeUsersState();
}

class _OfficeUsersState extends State<OfficeUsersPage> {
  late final repo = widget.repository ??
      AccessManagementRepository(context.read<FrappeApiClient>());
  List<AccessMap> people = [];
  final search = TextEditingController();
  String selectedDepartment = '', selectedStatus = '';
  late String selectedProfile = widget.initialProfile;
  int page = 0, loadEpoch = 0;
  bool systemAccounts = false;
  static const pageSize = 50;
  bool busy = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final epoch = ++loadEpoch;
    final company = widget.company;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final rows = accessRows(
          await repo.call('list_accounts', {'company': company,
            'start': page * pageSize, 'page_length': pageSize,
            'search': search.text.trim(), 'status': selectedStatus,
            'kind': systemAccounts ? 'system' : 'personnel',
            if (selectedProfile.isNotEmpty) 'profile': selectedProfile}));
      if (mounted && epoch == loadEpoch) setState(() => people = rows);
    } catch (e) {
      if (mounted && epoch == loadEpoch) setState(() => error = failureMessage(e));
    } finally {
      if (mounted && epoch == loadEpoch) setState(() => busy = false);
    }
  }

  Future<void> open(Widget page) async {
    await Navigator.push(
        context, MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await load();
  }

  @override
  void didUpdateWidget(covariant OfficeUsersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company || oldWidget.initialProfile != widget.initialProfile) {
      page = 0;
      people = [];
      selectedProfile = widget.initialProfile;
      selectedDepartment = selectedStatus = '';
      search.clear();
      load();
    }
  }

  static const _groups = [
    ('', 'همه پرسنل', AsoudColors.primary),
    ('finance', 'مالی و حسابداری', AsoudColors.primary),
    ('hr', 'منابع انسانی', AsoudColors.success),
    ('sales', 'فروش و بازرگانی', AsoudColors.warning),
    ('operations', 'عملیات و انبار', AsoudColors.purple),
    ('it', 'فناوری اطلاعات', AsoudColors.cyan),
  ];
  static const _statusLabels = {
    '': 'همه وضعیت‌ها',
    'no_account': 'بدون حساب',
    'active': 'فعال',
    'pending': 'در انتظار فعال‌سازی',
    'disabled': 'غیرفعال',
    'inactive_personnel': 'پرسنل غیرفعال',
  };

  String _department(AccessMap person) =>
      '${person['department'] ?? ''}'.trim();

  String _group(String department) {
    final value = department.toLowerCase().replaceAll('‌', ' ');
    const keywords = {
      'finance': ['مالی', 'حسابداری', 'finance', 'accounting', 'accounts'],
      'hr': ['منابع انسانی', 'human resource', 'hr'],
      'sales': ['فروش', 'بازرگانی', 'بازاریابی', 'sales', 'marketing'],
      'operations': [
        'انبار',
        'عملیات',
        'تولید',
        'operations',
        'warehouse',
        'production'
      ],
      'it': [
        'فناوری اطلاعات',
        'تکنولوژی اطلاعات',
        'information technology',
        'it'
      ],
    };
    for (final entry in keywords.entries) {
      if (entry.value.any((word) => word.length == 2
          ? value.split(RegExp(r'[^a-z]+')).contains(word)
          : value.contains(word))) {
        return entry.key;
      }
    }
    return department;
  }

  String _status(AccessMap person) =>
      '${person['account_status'] ?? (('${person['user_id'] ?? ''}'.isEmpty) ? 'no_account' : 'active')}';

  bool _matchesUnit(AccessMap person, String unit) =>
      unit.isEmpty ||
      (unit.startsWith('unit:')
          ? _department(person) == unit.substring(5)
          : _group(_department(person)) == unit);

  List<AccessMap> get filteredPeople {
    return people
        .where((p) =>
            _matchesUnit(p, selectedDepartment))
        .toList();
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<(String, String, String)>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _OfficePeopleFilters(
        initial: (selectedDepartment, selectedStatus, selectedProfile),
        statuses: _statusLabels,
        units: {
          '': 'همه واحدها',
          for (final (key, title, _) in _groups.skip(1))
            if (selectedDepartment == key) key: 'گروه $title',
          for (final department
              in people.map(_department).where((d) => d.isNotEmpty).toSet())
            'unit:$department': department,
        },
        loadProfiles: () async {
          final data = await repo
              .call('list_profiles', {'company': widget.company}) as Map;
          return accessRows(data['profiles'])
              .where((p) => p['readonly'] != true)
              .toList();
        },
        profileAvailable: people.isEmpty ||
            people.any((person) => person.containsKey('profile')),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        selectedDepartment = result.$1;
        selectedStatus = result.$2;
        selectedProfile = result.$3;
        page = 0;
      });
      await load();
    }
  }

  Widget _departmentSummary() => _OfficePanel(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('ساختار سازمانی · پرسنل این صفحه',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, constraints) {
            final tileWidth = (constraints.maxWidth - 6) / 2;
            return Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (key, title, color) in _groups)
                SizedBox(
                    width: tileWidth,
                    height: 55,
                    child: Material(
                      key: ValueKey('office-group:$key'),
                      color: color.withValues(alpha: .10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                            color: selectedDepartment == key
                                ? color
                                : Colors.transparent),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => selectedDepartment = key),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: color,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12)),
                              Text(
                                  '${toPersianDigits(people.where((p) => _matchesUnit(p, key)).length)} نفر',
                                  style: TextStyle(color: color, fontSize: 10)),
                            ],
                          ),
                        ),
                      ),
                    )),
            ]);
          }),
        ]),
      );

  Widget _personCard(AccessMap person) {
    final login =
        '${person['user_id'] ?? ''}'.replaceFirst('@users.asoud.invalid', '');
    final status = _status(person);
    final color = _officeStatusColor(status);
    final name = '${person['employee_name'] ?? 'پرسنل'}';
    final inactive = person['personnel_status'] != null && person['personnel_status'] != 'Active';
    return _OfficePanel(
      borderColor: color.withValues(alpha: .28),
      child: Column(children: [
        _OfficePersonHeading(
            name: name,
            designation: person['site_admin'] == true ? 'مدیر کل سایت — محافظت‌شده' : '${person['designation'] ?? ''}',
            department: _department(person),
            code: '${person['employee_number'] ?? person['name'] ?? ''}',
            status: inactive ? 'پرسنل غیرفعال' : _statusLabels[status] ?? '',
            color: color),
        const Divider(height: 16, color: AsoudColors.border),
        Row(children: [
          Expanded(
              child: Text(login.isEmpty ? 'حساب ثبت نشده است' : login,
                  style:
                      const TextStyle(fontSize: 11, color: AsoudColors.muted),
                  overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: person['system_account'] == 1 || person['site_admin'] == true ? () => showDialog<void>(context: context,
                builder: (dialog) => AlertDialog(title: Text(name),
                  content: Text(person['site_admin'] == true
                      ? 'مدیر کل تعیین‌شده سایت؛ دسترسی سراسری و محافظت‌شده. تغییر این اختیار از مسیر راه‌اندازی معتبر سایت انجام می‌شود.'
                      : 'حساب سیستمی فاقد پرونده پرسنلی در این دفتر؛ اتصال یا تغییر حساب‌های محافظت‌شده از این فهرست مجاز نیست.'),
                  actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('بستن'))]))
                : inactive && login.isEmpty ? null : () => login.isNotEmpty
                ? open(OfficeAccountDetails(
                    company: widget.company,
                    employee: '${person['name']}',
                    repository: repo))
                : open(OfficeAccountCreate(
                    company: widget.company,
                    people: people,
                    repository: repo,
                    initialEmployee: '${person['name']}')),
            style: FilledButton.styleFrom(
                backgroundColor: login.isEmpty
                    ? AsoudColors.primary
                    : const Color(0xFFE8F1FF),
                foregroundColor:
                    login.isEmpty ? Colors.white : AsoudColors.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12)),
            child: Text(person['system_account'] == 1 || person['site_admin'] == true ? 'مشاهده حساب' : login.isEmpty ? 'ایجاد حساب' : 'مدیریت حساب'),
          ),
          if (person['can_represent'] == true)
            PopupMenuButton<String>(
              tooltip: 'گزینه‌های $name',
              onSelected: (_) => _represent(person),
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'represent',
                    child: Text('ورود به نمایندگی از پرسنل')),
              ],
            ),
        ]),
      ]),
    );
  }

  Future<void> _represent(AccessMap person) async {
    PersonnelRepresentationLauncher? launcher;
    try {
      launcher = context.read<PersonnelRepresentationLauncher>();
    } catch (_) {}
    if (launcher == null) return;
    final reason = await showDialog<String>(
        context: context,
        builder: (_) =>
            _RepresentationReason(name: '${person['employee_name']}'));
    if (!mounted || reason == null) return;
    try {
      await launcher.openForEmployeeRow(context, widget.company, person, reason);
    } catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failureMessage(failure))));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AsoudColors.background,
          appBar: const _OfficeAccessHeader(
              title: 'مدیریت کاربران',
              subtitle: 'حساب‌های کاربری پرسنل سازمان'),
          body: busy
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    children: [
                      SwitchListTile(title: const Text('حساب‌های فاقد پرونده پرسنلی'), value: systemAccounts,
                        onChanged: (value) { setState(() { systemAccounts = value; page = 0;
                          selectedDepartment = selectedStatus = selectedProfile = ''; }); load(); }),
                      _departmentSummary(),
                      if (error != null) ...[
                        Text(error!,
                            style: const TextStyle(color: AsoudColors.danger)),
                        TextButton(
                            onPressed: load, child: const Text('تلاش دوباره')),
                      ] else ...[
                        Row(children: [
                          const Expanded(
                              child: Text('فهرست پرسنل',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w800))),
                          Text('${toPersianDigits(filteredPeople.length)} نفر در این صفحه',
                              style: const TextStyle(
                                  color: AsoudColors.muted, fontSize: 11)),
                        ]),
                        const SizedBox(height: 7),
                        Row(children: [
                          Expanded(
                              child: TextField(
                                  controller: search,
                                  onSubmitted: (_) { page = 0; load(); },
                                  decoration: const InputDecoration(
                                      hintText: 'نام یا کد پرسنلی',
                                      isDense: true,
                                      prefixIcon: Icon(Icons.search, size: 19),
                                      filled: true,
                                      fillColor: Colors.white))),
                          const SizedBox(width: 6),
                          IconButton(onPressed: () { page = 0; load(); },
                            tooltip: 'جست‌وجو', icon: const Icon(Icons.search)),
                          OutlinedButton.icon(
                              onPressed: _openFilters,
                              icon: const Icon(Icons.tune, size: 17),
                              label: const Text('فیلتر')),
                        ]),
                        const SizedBox(height: 8),
                        if (people.isEmpty)
                          const _OfficePanel(
                              child: Text(
                                  'پرسنلی با این جست‌وجو یا فیلتر پیدا نشد.'))
                        else if (filteredPeople.isEmpty)
                          const _OfficePanel(
                              child: Text(
                                  'پرسنلی با این جست‌وجو یا فیلتر پیدا نشد.'))
                        else
                          for (final person in filteredPeople)
                            _personCard(person),
                        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          TextButton(onPressed: page == 0 ? null : () { page--; load(); },
                            child: const Text('صفحه قبل')),
                          Text('صفحه ${toPersianDigits(page + 1)}'),
                          TextButton(onPressed: people.length < pageSize ? null : () { page++; load(); },
                            child: const Text('صفحه بعد')),
                        ]),
                      ],
                    ],
                  ),
                ),
        ),
      );
}

class OfficeAccountCreate extends StatefulWidget {
  const OfficeAccountCreate(
      {required this.company,
      required this.people,
      required this.repository,
      this.initialEmployee,
      super.key});
  final String company;
  final List<AccessMap> people;
  final AccessManagementRepository repository;
  final String? initialEmployee;
  @override
  State<OfficeAccountCreate> createState() => _OfficeAccountCreateState();
}

Future<void> showActivation(BuildContext context, dynamic activation) async {
  final outcomes = activation is Map ? activation['delivery_outcomes'] : null;
  final deliveryMessages = [
    if (outcomes is Map)
      for (final channel in ['mobile', 'email'])
        if (outcomes.containsKey(channel))
          '${_invitationLabels[channel]}: ${outcomes[channel] == 'accepted' ? 'پذیرفته‌شده توسط سرویس ارسال' : 'ارسال ناموفق؛ از مدیریت حساب دوباره تلاش کنید'}',
  ];
  if (activation is Map &&
      activation['method'] == 'manual_code' &&
      activation['code'] is String) {
    final code = activation['code'] as String;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        title: const Text('کد دعوت یک‌بارمصرف'),
        content: SingleChildScrollView(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'این کد فقط همین بار نمایش داده می‌شود. شناسه و کد را فقط به صاحب حساب بدهید.'),
            const SizedBox(height: 8),
            const Text('شناسهٔ ورود'),
            SelectableText('${activation['login']}',
                textDirection: TextDirection.ltr),
            const SizedBox(height: 8),
            Card(
                child: ListTile(
              title: SelectableText(code, textDirection: TextDirection.ltr),
              trailing: IconButton(
                tooltip: 'کپی کد',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (dialog.mounted) {
                    ScaffoldMessenger.of(dialog).showSnackBar(
                      const SnackBar(content: Text('کد دعوت کپی شد.')),
                    );
                  }
                },
              ),
            )),
            Text('اعتبار: ${activation['expires_in_hours']} ساعت'),
            const Text(
                'صاحب حساب در صفحهٔ ورود، گزینهٔ «کد دعوت‌نامه دارید؟ فعال‌سازی حساب» را انتخاب کند.'),
            for (final message in deliveryMessages) Text(message),
          ],
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('بستن')),
        ],
      ),
    );
    return;
  }
  if (outcomes is Map) {
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('نتیجهٔ دعوت و فعال‌سازی'),
        content: Text(deliveryMessages.join('\n')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog), child: const Text('بستن'))
        ],
      ),
    );
    return;
  }
  if (activation is Map && ['sms', 'invite'].contains(activation['method'])) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('دعوت‌نامه برای صاحب حساب ارسال شد.')),
    );
    return;
  }
  final password = activation is Map ? activation['temporary_password'] : null;
  if (password == null) return;
  await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
              title: const Text('رمز موقت حساب'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text(
                    'این رمز فقط یک بار نمایش داده می‌شود؛ آن را به صاحب حساب تحویل دهید.'),
                SelectableText('$password', textDirection: TextDirection.ltr),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('بستن'))
              ]));
}

class OfficeAccountDetails extends StatefulWidget {
  const OfficeAccountDetails(
      {required this.company,
      required this.employee,
      required this.repository,
      super.key});
  final String company, employee;
  final AccessManagementRepository repository;
  @override
  State<OfficeAccountDetails> createState() => _OfficeAccountDetailsState();
}

class _OfficeAccountDetailsState extends State<OfficeAccountDetails> {
  AccessMap? account;
  List<AccessMap> profiles = [], catalog = [];
  List<AccessMap> actionGroups = [];
  Set<String> assignedActions = {}, proposedActions = {};
  String? appliedRevision;
  String? profileOperation, profileRevision;
  int historyStart = 0;
  final actionRequest = ActionPermissionRequest();
  int loadSequence = 0;
  AccessMap? catalogLayout;
  Map<String, List<String>> grants = {};
  String? selected, error;
  bool busy = true;
  Map<String, dynamic> get args =>
      {'company': widget.company, 'employee': widget.employee};
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant OfficeAccountDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company ||
        oldWidget.employee != widget.employee) {
      account = null;
      profiles = [];
      actionGroups = [];
      assignedActions = {};
      proposedActions = {};
      appliedRevision = null;
      load();
    }
  }

  bool get canEditActions => actionGroups.any((group) =>
      accessRows(group['permissions']).any((row) => row['editable'] == true));

  AccessMap? get selectedProfile =>
      profiles.where((p) => p['name'] == selected).firstOrNull;

  String actionPreview(AccessMap profile) {
    final labels = actionPermissionLabels(actionGroups);
    final preview = actionPermissionKeys(profile['action_permissions'])
        .map((key) => labels[key] ?? key)
        .join('، ');
    return preview.isEmpty ? 'بدون مجوز تخصصی' : preview;
  }

  Future<void> load() async {
    final sequence = ++loadSequence;
    final requestArgs = args;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final a = Map<String, dynamic>.from(
          await widget.repository.call('get_account', requestArgs) as Map);
      final p = await widget.repository
          .call('list_profiles', {'company': requestArgs['company']}) as Map;
      if (mounted && sequence == loadSequence) {
        setState(() {
          account = a;
          catalog = accessRows(a['catalog']);
          catalogLayout = accessRows([a['catalog_layout']]).firstOrNull;
          grants = accessGrants(a['grants']);
          actionGroups = accessRows(a['secretariat_permissions']);
          assignedActions = actionPermissionKeys(a['action_permissions']);
          proposedActions = {...assignedActions};
          appliedRevision = null;
          profileOperation = profileRevision = null;
          historyStart = 0;
          historyEnded = false;
          profiles = accessRows(p['profiles'])
              .where((p) => p['readonly'] != true &&
                  (p['enabled'] != false || p['name'] == a['profile']))
              .toList();
          selected = profiles.any((p) => p['name'] == a['profile'])
              ? a['profile'] as String?
              : null;
        });
      }
    } catch (e) {
      if (mounted && sequence == loadSequence) {
        setState(() => error = failureMessage(e));
      }
    } finally {
      if (mounted && sequence == loadSequence) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy || account?['token'] == null) return;
    final sequence = loadSequence;
    final requestArgs = args;
    final accountToken = account!['token'];
    final changed = assignedActions.length != proposedActions.length ||
        !assignedActions.containsAll(proposedActions);
    final explicit = changed || appliedRevision != null;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!await confirmNativePermissionChanges(context,
          before: accessGrants(account!['grants']), after: grants,
          catalog: catalog)) {
        return;
      }
      if (!mounted || sequence != loadSequence) return;
      if (changed &&
          !await confirmActionPermissionChanges(context,
              title: 'تأیید تغییر دسترسی حساب',
              target:
                  '${account?['user'] ?? widget.employee} · ${widget.company}',
              before: assignedActions,
              after: proposedActions,
              groups: actionGroups)) {
        return;
      }
      if (!mounted || sequence != loadSequence) return;
      final payload = <String, dynamic>{
        ...requestArgs,
        'grants': grants,
        'token': accountToken,
        'profile': selected,
        if (profileOperation != null) 'profile_operation': profileOperation,
        if (profileOperation != null) 'profile_revision': profileRevision,
        if (explicit) 'action_permissions': proposedActions.toList()..sort(),
        if (appliedRevision != null) 'action_profile_revision': appliedRevision,
      };
      if (explicit) {
        payload['action_request_key'] = actionRequest.forPayload(payload);
      }
      await widget.repository.call('save_account_access', payload);
      if (mounted && sequence == loadSequence) {
        await load();
        if (mounted && loadSequence == sequence + 1 && error == null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(explicit
                ? 'دسترسی‌های حساب در این دفتر کار ذخیره شد.'
                : 'دسترسی‌ها ذخیره شدند.'),
          ));
        }
      }
    } catch (e) {
      if (mounted && sequence == loadSequence) {
        setState(() => error = failureMessage(e));
        if (appliedRevision != null) {
          try {
            final reply = await widget.repository.call(
                'list_profiles', {'company': requestArgs['company']}) as Map;
            if (mounted && sequence == loadSequence) {
              setState(() {
                profiles = accessRows(reply['profiles'])
                    .where((p) => p['readonly'] != true)
                    .toList();
                if (selectedProfile == null) selected = null;
                if (selectedProfile?['modified'] != appliedRevision) {
                  error =
                      '$error\nالگوی ذخیره‌شده را دوباره بازبینی و اعمال کنید.';
                }
              });
            }
          } catch (_) {
            // Preserve the original save error and unsaved selections.
          }
        }
      }
    } finally {
      if (mounted && sequence == loadSequence) setState(() => busy = false);
    }
  }

  Future<void> previewProfile(String operation) async {
    if (busy) return;
    final sequence = loadSequence;
    setState(() { busy = true; error = null; });
    try {
      final preview = await widget.repository.call('get_account', {
        ...args, 'profile_operation': operation, 'profile': selected,
      }) as Map;
      if (!mounted || sequence != loadSequence) return;
      if (preview['token'] != account?['token']) {
        throw StateError('دسترسی حساب تغییر کرده؛ دوباره بارگذاری کنید.');
      }
      setState(() {
        grants = accessGrants(preview['proposed_grants']);
        proposedActions = actionPermissionKeys(preview['proposed_actions']);
        profileOperation = operation;
        profileRevision = preview['profile_revision'] as String?;
        if (operation == 'revoke' || operation == 'base') selected = null;
        appliedRevision = null;
      });
    } catch (e) {
      if (mounted && sequence == loadSequence) setState(() => error = failureMessage(e));
    } finally {
      if (mounted && sequence == loadSequence) setState(() => busy = false);
    }
  }

  bool historyBusy = false, historyEnded = false;

  Future<void> moreHistory() async {
    if (historyBusy || historyEnded) return;
    setState(() => historyBusy = true);
    final sequence = loadSequence;
    try {
      final next = await widget.repository.call('get_account', {...args, 'history_start': historyStart + 30}) as Map;
      if (!mounted || sequence != loadSequence) return;
      setState(() {
        historyEnded = accessRows(next['access_history']).length < 30;
        historyStart += 30;
        account!['access_history'] = [...accessRows(account!['access_history']), ...accessRows(next['access_history'])];
      });
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => historyBusy = false);
    }
  }

  String documentTitle(String key) => catalog.where((row) => row['doctype'] == key.split('::').first)
      .map((row) => '${row['title']}').firstOrNull ?? 'مجوز تخصصی یا سند خارج از کاتالوگ';

  String grantLabel(String key) => ({...AccessPermissionMatrix.actions,
      'submit': 'تأیید نهایی', 'cancel': 'لغو', ...actionPermissionLabels(actionGroups)})[key] ?? 'عملیات تخصصی';

  List<Widget> sourceRows() {
    final source = account?['permission_sources'];
    if (source is! Map) return [];
    final personal = accessGrants(source['personal']), copied = accessGrants(source['copied']);
    return [ExpansionTile(title: const Text('منشأ مجوزهای ذخیره‌شده'), children: [
      for (final entry in accessGrants(account?['grants']).entries)
        for (final action in entry.value)
          ListTile(dense: true, title: Text('${documentTitle(entry.key)} · ${grantLabel(action)}'),
            subtitle: Text([
              if (personal[entry.key]?.contains(action) == true) 'اختصاصی',
              if (copied[entry.key]?.contains(action) == true) 'کپی پروفایل',
            ].join(' و '))),
      for (final action in assignedActions)
        ListTile(dense: true, title: Text(grantLabel(action)), subtitle: Text([
          if (actionPermissionKeys(source['personal_actions']).contains(action)) 'اختصاصی',
          if (actionPermissionKeys(source['copied_actions']).contains(action)) 'کپی پروفایل',
        ].join(' و '))),
    ])];
  }

  String historyLabel(AccessMap event) {
    final raw = event['details'];
    dynamic detail;
    try { detail = raw is String ? jsonDecode(raw) : raw; }
    on FormatException { return 'جزئیات سابقه نیازمند بازبینی است.'; }
    if (detail is! Map || detail['document'] == null) return 'ذخیره دسترسی حساب';
    final before = actionPermissionKeys(detail['before']).map(grantLabel).join('، ');
    final after = actionPermissionKeys(detail['after']).map(grantLabel).join('، ');
    final operation = const {'apply': 'کپی پروفایل', 'refresh': 'به‌روزرسانی کپی',
      'revoke': 'لغو کپی', 'base': 'دسترسی پایه', 'manual': 'ویرایش اختصاصی'}[detail['operation']] ?? 'تغییر دسترسی';
    return '$operation · ${documentTitle('${detail['document']}')}\nقبل: $before\nبعد: $after';
  }

  Future<void> invite({bool manual = false}) async {
    if (busy) return;
    final selected = manual ? ['manual'] : await _chooseInvitationChannels();
    if (!mounted || selected == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.repository.call('invite_account', {
        ...args,
        'channels': selected,
      });
      if (mounted) {
        await showActivation(context, result);
        if (mounted) await load();
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<List<String>?> _chooseInvitationChannels() {
    final selected = <String>{};
    final current = account;
    return showDialog<List<String>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('روش‌های دعوت و فعال‌سازی'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in _invitationLabels.entries)
                CheckboxListTile(
                  title: Text(entry.value),
                  contentPadding: EdgeInsets.zero,
                  value: selected.contains(entry.key),
                  onChanged: entry.key != 'manual' &&
                          '${current?[entry.key] ?? ''}'.isEmpty
                      ? null
                      : (checked) => update(() {
                            if (checked == true) {
                              selected.add(entry.key);
                            } else {
                              selected.remove(entry.key);
                            }
                          }),
                ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(dialog, selected.toList()),
                child: const Text('صدور دعوت')),
          ],
        ),
      ),
    );
  }

  Future<void> changeState(String action, String label) async {
    if (busy) return;
    final sequence = loadSequence;
    final requestArgs = args;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) =>
          _AccountStateConfirmation(action: action, label: label),
    );
    if (!mounted || reason == null || busy || sequence != loadSequence) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.call('change_account_state', {
        ...requestArgs,
        'action': action,
        'reason': reason,
      });
      final current =
          await widget.repository.call('get_account', requestArgs) as Map;
      if (mounted && sequence == loadSequence) {
        setState(() => account = Map<String, dynamic>.from(current));
      }
    } catch (e) {
      if (mounted && sequence == loadSequence) {
        setState(() => error = failureMessage(e));
      }
    } finally {
      if (mounted && sequence == loadSequence) setState(() => busy = false);
    }
  }

  String dateLabel(Object? value) => value is String && value.isNotEmpty
      ? formatJalaliDateTimeIso(value)
      : 'ثبت نشده';

  Widget accountRow(String label, Object? value, {bool ltr = false}) =>
      ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text(
            value == null || '$value'.trim().isEmpty ? 'ثبت نشده' : '$value',
            textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
            textAlign: TextAlign.right),
      );

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
          length: 2,
          child: Scaffold(
              backgroundColor: AsoudColors.background,
              appBar: const _OfficeAccessHeader(
                  title: 'مدیریت حساب',
                  subtitle: 'حساب کاربری و دسترسی‌های پرسنل'),
              body: account == null
                  ? (busy
                      ? const Center(child: CircularProgressIndicator())
                      : Center(
                          child: Text(error ?? 'اطلاعات حساب دریافت نشد.')))
                  : Column(children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                        child: _OfficePanel(
                            child: _OfficePersonHeading(
                          name: '${account!['title'] ?? ''}',
                          designation: '${account!['designation'] ?? ''}',
                          department: '${account!['department'] ?? ''}',
                          code: toPersianDigits(
                              '${account!['personnel_code'] ?? account!['employee'] ?? widget.employee}'),
                          status: account!['activation_pending'] == true
                              ? 'در انتظار فعال‌سازی'
                              : switch (account!['account_status']) {
                                  'active' => 'فعال',
                                  'disabled' => 'غیرفعال',
                                  _ => '',
                                },
                          color: account!['activation_pending'] == true
                              ? AsoudColors.primary
                              : _officeStatusColor(
                                  '${account!['account_status'] ?? 'disabled'}'),
                        )),
                      ),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: AsoudColors.primary.withValues(alpha: .06),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: TabBar(
                          dividerHeight: 0,
                          indicatorSize: TabBarIndicatorSize.tab,
                          indicator: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: AsoudColors.border),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          tabs: const [
                            Tab(height: 39, text: 'حساب کاربری'),
                            Tab(height: 39, text: 'دسترسی‌ها'),
                          ],
                        ),
                      ),
                      Expanded(
                          child: TabBarView(children: [
                        ListView(padding: const EdgeInsets.all(12), children: [
                          if (error != null)
                            Text(error!,
                                style:
                                    const TextStyle(color: AsoudColors.danger)),
                          if (account!['activation_pending'] == true && account!['legacy'] != true) ...[
                            OutlinedButton(
                                onPressed: busy ? null : () => invite(),
                                child:
                                    const Text('تحویل دعوت‌نامه و فعال‌سازی')),
                            OutlinedButton(
                              onPressed:
                                  busy ? null : () => invite(manual: true),
                              child: const Text('صدور مجدد کد دعوت دستی'),
                            ),
                          ],
                          if (account!['can_manage_state'] == true) ...[
                            if (account!['activation_pending'] == true)
                              OutlinedButton(
                                onPressed: busy
                                    ? null
                                    : () => changeState(
                                        'cancel_invitation', 'لغو دعوت'),
                                child: const Text('لغو دعوت'),
                              ),
                            if (account!['account_status'] == 'disabled')
                              OutlinedButton(
                                onPressed: busy
                                    ? null
                                    : () => changeState(
                                        'enable', 'فعال‌سازی مجدد حساب'),
                                child: const Text('فعال‌سازی مجدد حساب'),
                              )
                            else
                              OutlinedButton(
                                onPressed: busy
                                    ? null
                                    : () => changeState(
                                        'disable', 'غیرفعال‌سازی حساب'),
                                child: const Text('غیرفعال‌سازی حساب'),
                              ),
                          ],
                          _OfficePanel(
                              child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text('اطلاعات حساب'),
                              accountRow(
                                  'نام کاربری',
                                  account!['username'] ??
                                      account!['login'] ??
                                      account!['user'],
                                  ltr: true),
                              if (account!['username'] != null &&
                                  account!['username'] != account!['login'])
                                accountRow('شناسهٔ ورود', account!['login'],
                                    ltr: true),
                              accountRow('شماره همراه در پرونده پرسنل',
                                  account!['mobile'],
                                  ltr: true),
                              accountRow(
                                  'ایمیل در پرونده پرسنل', account!['email'],
                                  ltr: true),
                              accountRow('تاریخ ایجاد',
                                  dateLabel(account!['created_on'])),
                              accountRow('آخرین ورود موفق',
                                  dateLabel(account!['last_login'])),
                              accountRow('آخرین تغییر حساب',
                                  dateLabel(account!['account_modified_on'])),
                            ],
                          )),
                          if (accessRows(account!['account_history'])
                              .isNotEmpty)
                            _OfficePanel(
                                child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text('سوابق مدیریت حساب'),
                                for (final event
                                    in accessRows(account!['account_history']))
                                  accountRow(
                                      _accountEventLabel('${event['action']}'),
                                      '${dateLabel(event['occurred_on'])} · ${event['actor'] ?? ''}'),
                              ],
                            )),
                        ]),
                        ListView(padding: const EdgeInsets.all(12), children: [
                          if (account!['legacy'] == true)
                            const Text(
                                'مجوزهای قبلی بدون دفتر هستند؛ تا بررسی و تأیید اتصال دفتر فقط قابل مشاهده‌اند.'),
                          _OfficePanel(
                              child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text('الگوی مجوزهای این حساب',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                  initialValue: selected ?? '',
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      isDense: true,
                                      labelText: 'پروفایل دسترسی (اختیاری)'),
                                  items: [
                                    const DropdownMenuItem(
                                        value: '',
                                        child: Text('بدون اتصال به پروفایل')),
                                    for (final p in profiles)
                                      DropdownMenuItem(
                                          value: '${p['name']}',
                                          enabled: p['enabled'] != false,
                                          child: Text('${p['title']}${p['enabled'] == false ? ' (غیرفعال)' : ''}'))
                                  ],
                                  onChanged: busy || account!['legacy'] == true
                                      ? null
                                      : (v) => setState(() {
                                            proposedActions = {...assignedActions};
                                            grants = accessGrants(account!['grants']);
                                            appliedRevision = null;
                                            profileOperation = profileRevision = null;
                                            selected = v == '' ? null : v;
                                          })),
                              Wrap(spacing: 8, children: [
                                TextButton(onPressed: busy || selected == null || account!['token'] == null
                                    ? null : () => previewProfile('apply'), child: const Text('اعمال الگوی ذخیره‌شده')),
                                TextButton(onPressed: busy || selected == null || account!['token'] == null
                                    ? null : () => previewProfile('refresh'), child: const Text('به‌روزرسانی کپی پروفایل')),
                                TextButton(onPressed: busy || account!['token'] == null
                                    ? null : () => previewProfile('revoke'), child: const Text('لغو مجوزهای کپی‌شده')),
                                TextButton(onPressed: busy || account!['token'] == null
                                    ? null : () => previewProfile('base'), child: const Text('فقط دسترسی پایه شخصی')),
                              ]),
                              const Padding(
                                  padding: EdgeInsets.only(top: 8),
                                  child: Text(
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: AsoudColors.muted),
                                      'عملیات ابتدا پیش‌نمایش می‌شود. لغو کپی، مجوز اختصاصی را نگه می‌دارد؛ دسترسی پایه همه مجوزهای این دفتر را پاک می‌کند. اعمال فقط با تأیید و ذخیره است.')),
                            ],
                          )),
                          AccessPermissionMatrix(
                              catalog: catalog,
                              layout: catalogLayout,
                              grants: grants,
                              enabled: !busy && profileOperation == null && account!['token'] != null,
                              onChanged: () => setState(() {})),
                          if (account!['action_permissions_invalid'] == true)
                            const Text(
                                'مجوز تخصصی این تخصیص قابل احراز نیست؛ بررسی مدیر لازم است.'),
                          if (actionGroups.isNotEmpty) ...[
                            if (selectedProfile case final profile?)
                              if (canEditActions && profile['enabled'] != false &&
                                  profile['modified'] is String)
                                _OfficePanel(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                          'پیش‌نمایش مجوز تخصصی الگو: ${actionPreview(profile)}'),
                                    ],
                                  ),
                                ),
                            SecretariatPermissionGroups(
                              groups: actionGroups,
                              selected: proposedActions,
                              onChanged: busy || profileOperation != null || !canEditActions
                                  ? null
                                  : (key, enabled) => setState(() {
                                        appliedRevision = null;
                                        if (enabled) {
                                          proposedActions.add(key);
                                        } else {
                                          proposedActions.remove(key);
                                        }
                                      }),
                            ),
                          ],
                          const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                  'تغییرات فقط برای همین حساب و همین دفتر است.')),
                          Text('${account!['scope_notice'] ?? ''}'),
                          ExpansionTile(title: const Text('مجوز اجرایی و محدودیت اسناد'), children: [
                            for (final entry in accessGrants(account!['effective_grants']).entries)
                              if (entry.value.isNotEmpty) ListTile(dense: true,
                                title: Text(documentTitle(entry.key)),
                                subtitle: Text(entry.value.map(grantLabel).join('، '))),
                            for (final key in actionPermissionKeys(account!['effective_actions']))
                              ListTile(dense: true, title: Text(grantLabel(key))),
                            if (accessGrants(account!['effective_grants']).values.every((v) => v.isEmpty) &&
                                actionPermissionKeys(account!['effective_actions']).isEmpty)
                              const Text('مجوز اجرایی اضافه‌ای برای این دفتر تأیید نشده است.'),
                            for (final restriction in accessRows(account!['user_restrictions']))
                              ListTile(dense: true, title: Text(documentTitle('${restriction['document_type']}')),
                                subtitle: Text('${toPersianDigits(restriction['restriction_count'])} محدودیت ثبت‌شده؛ هنگام دسترسی به سند اعمال می‌شود.')),
                          ]),
                          ...sourceRows(),
                          if (accessRows(account!['access_history']).isNotEmpty)
                            ExpansionTile(title: const Text('سوابق تغییر دسترسی'), children: [
                              for (final event in accessRows(account!['access_history']))
                                ListTile(title: Text('${dateLabel(event['occurred_on'])} · ${event['actor'] ?? ''}'),
                                  subtitle: Text(historyLabel(event))),
                              TextButton(onPressed: historyBusy || historyEnded ? null : moreHistory, child: const Text('سوابق بیشتر')),
                            ]),
                          if (error != null)
                            Text(error!,
                                style:
                                    const TextStyle(color: AsoudColors.danger)),
                          FilledButton(
                              onPressed: busy || account!['token'] == null
                                  ? null
                                  : save,
                              child: Text(
                                  busy ? 'در حال ذخیره…' : 'ذخیره دسترسی‌ها')),
                        ]),
                      ])),
                    ]))));
}
