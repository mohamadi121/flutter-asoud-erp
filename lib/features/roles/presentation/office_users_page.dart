import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/api_exception.dart';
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
  const OfficeUsersPage({required this.company, this.repository, this.initialProfile = '', this.initialStatus = '', super.key});
  final String company;
  final String initialProfile, initialStatus;
  final AccessManagementRepository? repository;
  @override
  State<OfficeUsersPage> createState() => _OfficeUsersState();
}

class _OfficeUsersState extends State<OfficeUsersPage> {
  late final repo = widget.repository ??
      AccessManagementRepository(context.read<FrappeApiClient>());
  List<AccessMap> people = [];
  final search = TextEditingController();
  String selectedDepartment = '';
  late String selectedStatus = widget.initialStatus;
  AccessMap? directory;
  String? directoryError;
  int directoryEpoch = 0;
  bool showAllUnits = false;
  late String selectedProfile = widget.initialProfile;
  int page = 0, loadEpoch = 0;
  bool systemAccounts = false;
  static const pageSize = 50;
  bool busy = true;
  String? error;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    await Future.wait([load(), loadDirectory()]);
  }

  Future<void> loadDirectory() async {
    final epoch = ++directoryEpoch;
    final company = widget.company;
    try {
      final result = await repo.call('list_profiles', {'company': company}) as Map;
      if (!mounted || epoch != directoryEpoch) return;
      setState(() {
        directory = Map<String, dynamic>.from(result);
        directoryError = null;
      });
    } catch (e) {
      if (!mounted || epoch != directoryEpoch) return;
      setState(() {
        directory = null;
        directoryError = failureMessage(e);
      });
    }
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
            if (!systemAccounts && selectedDepartment.isNotEmpty) 'department': selectedDepartment,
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
    if (mounted) await refresh();
  }

  @override
  void didUpdateWidget(covariant OfficeUsersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company || oldWidget.initialProfile != widget.initialProfile ||
        oldWidget.initialStatus != widget.initialStatus) {
      page = 0;
      people = [];
      selectedProfile = widget.initialProfile;
      selectedStatus = widget.initialStatus;
      selectedDepartment = '';
      directory = null;
      directoryError = null;
      systemAccounts = showAllUnits = false;
      search.clear();
      refresh();
    }
  }

  List<AccessMap> get departments => accessRows(directory?['departments']);

  static const _statusLabels = {
    '': 'همه وضعیت‌ها',
    'no_account': 'بدون حساب',
    'active': 'فعال',
    'pending': 'در انتظار فعال‌سازی',
    'disabled': 'غیرفعال',
    'inactive_personnel': 'پرسنل غیرفعال',
    'review': 'نیازمند بازبینی دسترسی',
  };

  String _department(AccessMap person) {
    final name = '${person['department'] ?? ''}'.trim();
    return departments.where((entry) => entry['name'] == name)
        .map((entry) => '${entry['title']}').firstOrNull ?? name;
  }

  String _status(AccessMap person) =>
      '${person['account_status'] ?? (('${person['user_id'] ?? ''}'.isEmpty) ? 'no_account' : 'active')}';

  Future<void> _openFilters() async {
    final company = widget.company;
    final result = await showModalBottomSheet<(String, String, String)>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _OfficePeopleFilters(
        initial: (selectedDepartment, selectedStatus, selectedProfile),
        statuses: systemAccounts ? const {
          '': 'همه وضعیت‌ها', 'active': 'فعال', 'disabled': 'غیرفعال',
        } : _statusLabels,
        units: {
          '': 'همه واحدها',
          if (!systemAccounts)
            for (final department in departments) '${department['name']}': '${department['title']}',
        },
        loadProfiles: () async {
          if (systemAccounts) return [];
          final data = directory ?? await repo.call('list_profiles', {'company': company}) as Map;
          return accessRows(data['profiles']).where((p) => !readOnlyProfile(p)).toList();
        },
        profileAvailable: !systemAccounts,
      ),
    );
    if (result != null && mounted && company == widget.company) {
      setState(() {
        selectedDepartment = result.$1;
        selectedStatus = result.$2;
        selectedProfile = result.$3;
        page = 0;
      });
      await load();
    }
  }

  Widget _departmentSummary() {
    final units = departments;
    final all = directory?['personnel_count'];
    final tiles = <(String, String, Color, int?)>[
      ('', 'همه پرسنل', AsoudColors.primary, all is int ? all : null),
      for (final (index, item) in units.indexed)
        if (showAllUnits || index < 5 || item['name'] == selectedDepartment)
          ('${item['name']}', '${item['title']}', profileAccent(index+1), item['count'] as int?),
    ];
    return _OfficePanel(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('ساختار سازمانی · کل دفتر',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, constraints) {
            final tileWidth = (constraints.maxWidth - 6) / 2;
            return Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (key, title, color, count) in tiles)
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
                        onTap: () {
                          if (selectedDepartment == key || busy) return;
                          setState(() { selectedDepartment = key; page = 0; });
                          load();
                        },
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
                                  count == null ? 'همه واحدها' : '${toPersianDigits(count)} نفر',
                                  style: TextStyle(color: color, fontSize: 10)),
                            ],
                          ),
                        ),
                      ),
                    )),
            ]);
          }),
          if (units.length > 5)
            TextButton(
              onPressed: () => setState(() => showAllUnits = !showAllUnits),
              child: Text(showAllUnits ? 'نمایش کمتر' : 'مشاهده همه واحدها'),
            ),
        ]),
      );
  }

  Future<void> _protectedAccount(AccessMap person, String name) async {
    if (person['site_admin'] == true && person['user_id'] is String) {
      await open(OfficeAccountDetails(company: widget.company, employee: '',
        user: person['user_id'] as String, repository: repo, reviewAccess: true));
      return;
    }
    await showDialog<void>(context: context,
      builder: (dialog) => AlertDialog(title: Text(name),
        content: Text(person['site_admin'] == true
          ? 'مدیر کل تعیین‌شده سایت با دسترسی محافظت‌شده به همه دفاتر.'
          : 'حساب سیستمی فاقد پرونده پرسنلی در این دفتر. ویرایش آن از این فهرست مجاز نیست.'),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('بستن'))]));
  }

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
        if (person['profile_mismatch'] == true)
          const Text('اتصال پروفایل نیازمند بازبینی است.', style: TextStyle(color: AsoudColors.danger)),
        const Divider(height: 16, color: AsoudColors.border),
        Row(children: [
          Expanded(
              child: Text(login.isEmpty ? 'حساب ثبت نشده است' : login,
                  style:
                      const TextStyle(fontSize: 11, color: AsoudColors.muted),
                  overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: person['system_account'] == 1 || person['site_admin'] == true
                ? () => _protectedAccount(person, name)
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
          if (person['site_admin'] != true && person['can_represent'] == true)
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
  Widget build(BuildContext context) => AccessScopeGuard(repository: repo, child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AsoudColors.background,
          appBar: const _OfficeAccessHeader(
              title: 'مدیریت کاربران',
              subtitle: 'حساب‌های کاربری پرسنل سازمان'),
          body: busy
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    children: [
                      SwitchListTile(title: const Text('حساب‌های فاقد پرونده پرسنلی'), value: systemAccounts,
                        onChanged: (value) { setState(() { systemAccounts = value; page = 0;
                          selectedDepartment = selectedStatus = selectedProfile = ''; }); load(); }),
                      if (directoryError != null)
                        TextButton(onPressed: loadDirectory, child: Text('$directoryError · تلاش دوباره')),
                      if (!systemAccounts && directory != null) _departmentSummary(),
                      if (error != null) ...[
                        Text(error!,
                            style: const TextStyle(color: AsoudColors.danger)),
                        TextButton(
                            onPressed: load, child: const Text('تلاش دوباره')),
                      ] else ...[
                        Row(children: [
                          Expanded(
                              child: Text(systemAccounts ? 'حساب‌های سیستمی' : 'فهرست پرسنل',
                                  style:
                                      const TextStyle(fontWeight: FontWeight.w800))),
                          Text('${toPersianDigits(people.length)} نفر در این صفحه',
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
                        else
                          for (final person in people)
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
      ));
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
      this.reviewAccess = false,
      this.user,
      super.key});
  final String company, employee;
  final String? user;
  final bool reviewAccess;
  final AccessManagementRepository repository;
  @override
  State<OfficeAccountDetails> createState() => _OfficeAccountDetailsState();
}

class _OfficeAccountDetailsState extends State<OfficeAccountDetails> {
  AccessMap? account;
  List<AccessMap> profiles = [], catalog = [];
  List<AccessMap> actionGroups = [];
  Map<String, String> actionLabels = {};
  Set<String> assignedActions = {}, proposedActions = {};
  int selectorRevision = 0;
  bool staleAccount = false;
  bool get protectedAccount => protectedProfile(account);
  bool get editable => !protectedAccount && account?['legacy'] != true &&
      account?['token'] != null && account?['action_permissions_invalid'] != true;
  bool get mismatch => account?['profile_mismatch'] == true;
  bool get canSave => editable && error == null && !staleAccount && !busy && (profileOperation != null ||
      (!mismatch && selected == account?['profile']));
  bool get canEditMatrix => editable && error == null && !busy && !staleAccount && !mismatch && profileOperation == null;
  String? get copiedProfile {
    final source = account?['permission_sources'];
    return source is Map ? source['profile'] as String? : null;
  }
  bool get liveProfile => (account?['permission_sources'] as Map?)?['link_mode'] == 'live';
  String? profileOperation, profileRevision;
  int historyStart = 0;
  final actionRequest = ActionPermissionRequest();
  int loadSequence = 0;
  AccessMap? catalogLayout;
  Map<String, List<String>> grants = {};
  String? selected, error;
  bool busy = true;
  Map<String, dynamic> get args =>
      {'company': widget.company, if (widget.user != null) 'user': widget.user else 'employee': widget.employee};
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant OfficeAccountDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company ||
        oldWidget.employee != widget.employee || oldWidget.user != widget.user) {
      account = null;
      profiles = [];
      actionGroups = [];
      actionLabels = {};
      assignedActions = {};
      proposedActions = {};
      profileOperation = profileRevision = selected = null;
      load();
    }
  }

  bool get canEditActions => account?['can_edit_actions'] != false &&
      actionGroups.any((group) => accessRows(group['permissions'])
          .any((row) => row['editable'] == true || row['revocable'] == true));

  AccessMap? get selectedProfile =>
      profiles.where((p) => p['name'] == selected).firstOrNull;

  bool get canRefresh => !liveProfile && selected != null && selected == copiedProfile &&
      selectedProfile?['enabled'] != false && !mismatch && profileOperation == null;

  String _profileTitle(Object? name) {
    if (name == null) return 'بدون پروفایل';
    return profiles.where((p) => p['name'] == name)
        .map((p) => '${p['title']}').firstOrNull ?? 'پروفایل قبلی';
  }

  String? get _operationLabel => switch (profileOperation) {
    'link' => 'اتصال زنده به ${_profileTitle(selected)}؛ تغییرات تأییدشده بعدی پروفایل روی سهم آن اعمال می‌شود.',
    'freeze' => 'تبدیل اتصال زنده به کپی ثابت با حفظ دسترسی فعلی و استثناهای شخصی',
    'base' => 'همه مجوزهای اختصاصی و کپی‌شده این دفتر پاک می‌شوند.',
    'revoke' => 'حذف سهم پروفایل ${_profileTitle(copiedProfile)} با حفظ مجوزهای اختصاصی',
    'refresh' => 'به‌روزرسانی کپی ${_profileTitle(selected)} با حفظ مجوزهای اختصاصی',
    'apply' => 'تغییر پروفایل از ${_profileTitle(account?['profile'])} به ${_profileTitle(selected)} با حفظ مجوزهای اختصاصی',
    _ => null,
  };

  List<String> get _changes => permissionChanges(
    before: accessGrants(account?['grants']), after: grants,
    catalog: catalog, groups: actionGroups, initialActions: assignedActions,
    selectedActions: proposedActions,
  );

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
          staleAccount = false;
          catalog = accessRows(a['catalog']);
          catalogLayout = accessRows([a['catalog_layout']]).firstOrNull;
          grants = accessGrants(protectedProfile(a) ? a['effective_grants'] : a['grants']);
          actionGroups = visibleActionGroups(a['secretariat_permissions'],
              siteAdmin: a['site_admin'] == true);
          actionLabels = actionPermissionLabels(actionGroups);
          assignedActions = actionPermissionKeys(protectedProfile(a) ? a['effective_actions'] : a['action_permissions']);
          proposedActions = {...assignedActions};
          selectorRevision++;
          profileOperation = profileRevision = null;
          historyStart = 0;
          historyEnded = accessRows(a['access_history']).length < 30;
          profiles = accessRows(p['profiles'])
              .where((p) => !readOnlyProfile(p) &&
                  (p['enabled'] != false || p['name'] == a['profile']))
              .toList();
          selected = profiles.any((p) => p['name'] == a['profile'])
              ? a['profile'] as String?
              : null;
        });
      }
    } catch (e) {
      if (mounted && sequence == loadSequence) {
        setState(() {
          error = failureMessage(e);
          if (failureIsForbidden(e) || (e is ApiException && e.isUnauthorized)) {
            account = null;
            catalog = []; grants = {}; actionGroups = [];
            assignedActions = {}; proposedActions = {}; profiles = [];
            catalogLayout = null;
          }
        });
      }
    } finally {
      if (mounted && sequence == loadSequence) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (!canSave) return;
    final sequence = loadSequence;
    final requestArgs = args;
    final accountToken = account!['token'];
    final changed = assignedActions.length != proposedActions.length ||
        !assignedActions.containsAll(proposedActions);
    final explicit = changed;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final approved = await confirmAccessChanges(context,
        target: '${account?['title'] ?? 'حساب انتخاب‌شده'} · ${widget.company}',
        actionTitle: changed ? 'تأیید تغییر دسترسی حساب' : null,
        operation: _operationLabel, changes: _changes,
      );
      if (!mounted || !approved || sequence != loadSequence) return;
      final payload = <String, dynamic>{
        ...requestArgs,
        'grants': grants,
        'token': accountToken,
        'profile': selected,
        if (profileOperation != null) 'profile_operation': profileOperation,
        if (profileOperation != null) 'profile_revision': profileRevision,
        if (explicit) 'action_permissions': proposedActions.toList()..sort(),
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
        if (profileOperation != null) {
          setState(() {
            error = '$error\nنسخه جاری را دوباره بررسی کنید.';
          });
        }
      }
    } finally {
      if (mounted && sequence == loadSequence) setState(() => busy = false);
    }
  }

  Future<void> previewProfile(String operation, {String? target}) async {
    if (busy || !editable) return;
    final sequence = loadSequence;
    final old = account!;
    final requested = operation == 'refresh' || operation == 'freeze' ? copiedProfile : target;
    final copying = const {'apply', 'refresh', 'link', 'freeze'}.contains(operation);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (profileOperation == null && _changes.isNotEmpty) {
        final discard = await showDialog<bool>(context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('تغییرات ذخیره‌نشده'),
            content: const Text('پیش‌نمایش جدید جایگزین ویرایش‌های ذخیره‌نشده می‌شود. ادامه می‌دهید؟'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('بازگشت')),
              FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('ادامه')),
            ],
          ));
        if (!mounted || sequence != loadSequence || discard != true) return;
      }
      final preview = await widget.repository.call('get_account', {
        ...args, 'profile_operation': operation, 'profile': requested,
      }) as Map;
      if (!mounted || sequence != loadSequence) return;
      if (preview['token'] != old['token'] || preview['proposed_profile'] != requested ||
          (copying && (requested == null || preview['profile_revision'] is! String)) ||
          preview['proposed_grants'] is! Map || preview['proposed_actions'] is! List) {
        setState(() {
          staleAccount = true;
          error = 'دسترسی یا نسخه حساب تغییر کرده است. اطلاعات را تازه کنید.';
        });
        return;
      }
      final next = actionPermissionKeys(preview['proposed_actions']);
      if (!canEditActions && (next.length != assignedActions.length || !next.containsAll(assignedActions))) {
        setState(() => error = 'این تغییر به اختیار مدیریت مجوزهای تخصصی نیاز دارد.');
        return;
      }
      setState(() {
        selected = requested;
        grants = accessGrants(preview['proposed_grants']);
        proposedActions = next;
        profileOperation = operation;
        profileRevision = preview['profile_revision'] as String?;
      });
    } catch (e) {
      if (mounted && sequence == loadSequence) setState(() => error = failureMessage(e));
    } finally {
      if (mounted && sequence == loadSequence) {
        setState(() { busy = false; selectorRevision++; });
      }
    }
  }

  void cancelPreview() {
    setState(() {
      grants = accessGrants(account!['grants']);
      proposedActions = {...assignedActions};
      profileOperation = profileRevision = error = null;
      selected = profiles.any((p) => p['name'] == account!['profile'])
          ? account!['profile'] as String? : null;
      selectorRevision++;
    });
  }

  Future<void> adopt() async {
    final token = account?['adoption_token'];
    if (busy || protectedAccount || account?['can_adopt'] != true || token is! String) return;
    final sequence = loadSequence;
    final ok = await showDialog<bool>(context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('تکمیل دسترسی این دفتر'),
        content: SingleChildScrollView(child: Text([
          '${account?['title']} · ${widget.company}',
          '${account?['adoption_notice'] ?? ''}',
          'فقط یک تخصیص خالی برای همین دفتر ساخته می‌شود. اعطای پروفایل بعداً با تأیید جداگانه است.',
        ].join('\n'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('تأیید اتصال به دفتر')),
        ],
      ));
    if (ok != true || !mounted || busy || sequence != loadSequence) return;
    setState(() { busy = true; error = null; });
    try {
      await widget.repository.call('create_account', {...args, 'adoption_token': token});
      if (mounted && sequence == loadSequence) await load();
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

  String documentTitle(String key) => key == 'specialized' ? 'اقدامات تخصصی' : catalog.where((row) => row['doctype'] == key.split('::').first)
      .map((row) => '${row['title']}').firstOrNull ?? 'مجوز تخصصی یا سند خارج از کاتالوگ';

  String grantLabel(String key) => actionLabels[key] ??
      nativeActionLabels[key] ?? 'عملیات خارج از کاتالوگ';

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
              if (copied[entry.key]?.contains(action) == true) liveProfile ? 'اتصال زنده پروفایل' : 'کپی پروفایل',
            ].join(' و '))),
      for (final action in assignedActions)
        ListTile(dense: true, title: Text(grantLabel(action)), subtitle: Text([
          if (actionPermissionKeys(source['personal_actions']).contains(action)) 'اختصاصی',
          if (actionPermissionKeys(source['copied_actions']).contains(action)) liveProfile ? 'اتصال زنده پروفایل' : 'کپی پروفایل',
        ].join(' و '))),
      for (final entry in accessGrants(source['denied']).entries)
        for (final action in entry.value)
          ListTile(dense: true, title: Text('${documentTitle(entry.key)} · ${grantLabel(action)}'),
            subtitle: const Text('منع شخصی؛ بر سهم اتصال زنده اولویت دارد')),
      for (final action in actionPermissionKeys(source['denied_actions']))
        ListTile(dense: true, title: Text(grantLabel(action)),
          subtitle: const Text('منع شخصی؛ بر سهم اتصال زنده اولویت دارد')),
    ])];
  }

  String historyLabel(AccessMap event) {
    final raw = event['details'];
    dynamic detail;
    try { detail = raw is String ? jsonDecode(raw) : raw; }
    on FormatException { return 'جزئیات سابقه نیازمند بازبینی است.'; }
    if (event['action'] == 'access.account_link') return 'اتصال حساب کاربری';
    if (detail is! Map || detail['document'] == null) return 'ذخیره دسترسی حساب';
    if (detail['document'] == 'profile') {
      String revision(String side) {
        final value = detail['profile_${side}_revision'];
        return value is String && value.isNotEmpty ? ' · ${dateLabel(value)}' : '';
      }
      return 'تغییر منشأ مجوز\nقبل: ${detail['profile_before_title'] ?? 'بدون پروفایل'}${revision('before')}'
          '\nبعد: ${detail['profile_after_title'] ?? 'بدون پروفایل'}${revision('after')}';
    }
    final before = actionPermissionKeys(detail['before']).map(grantLabel).join('، ');
    final after = actionPermissionKeys(detail['after']).map(grantLabel).join('، ');
    final operation = const {'apply': 'کپی پروفایل', 'refresh': 'به‌روزرسانی کپی',
        'link': 'اتصال زنده پروفایل', 'freeze': 'تبدیل اتصال زنده به کپی ثابت',
      'revoke': 'لغو کپی', 'base': 'دسترسی پایه', 'manual': 'ویرایش اختصاصی'}[detail['operation']] ?? 'تغییر دسترسی';
    return '$operation · ${documentTitle('${detail['document']}')}\nقبل: $before\nبعد: $after';
  }

  Future<void> invite({bool manual = false}) async {
    if (busy || protectedAccount) return;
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
    if (busy || protectedAccount) return;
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
  Widget build(BuildContext context) => AccessScopeGuard(repository: widget.repository, child: Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
          initialIndex: widget.reviewAccess ? 1 : 0,
          length: 2,
          child: Scaffold(
              backgroundColor: AsoudColors.background,
              appBar: const _OfficeAccessHeader(
                  title: 'مدیریت حساب',
                  subtitle: 'حساب کاربری و دسترسی‌های پرسنل'),
              body: account == null
                  ? (busy
                      ? const Center(child: CircularProgressIndicator())
                      : Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(error ?? 'اطلاعات حساب دریافت نشد.'),
                          TextButton(onPressed: load, child: const Text('تلاش دوباره')),
                        ])))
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
                          if (!protectedAccount && account!['activation_pending'] == true && account!['legacy'] != true) ...[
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
                          if (!protectedAccount && account!['can_manage_state'] == true) ...[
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
                          if (protectedAccount)
                            ProtectedAccessStatus(profile: account!, catalog: catalog, groups: actionGroups)
                          else if (account!['legacy'] == true) ...[
                            Text('${account!['adoption_notice'] ?? 'تخصیص قبلی این حساب نیازمند بازبینی مدیر است.'}'),
                            if (account!['can_adopt'] == true && account!['adoption_token'] is String)
                              OutlinedButton(
                                onPressed: busy ? null : adopt,
                                child: const Text('بررسی و تکمیل دسترسی این دفتر'),
                              ),
                          ] else ...[
                            if ('${account!['profile_warning'] ?? ''}'.isNotEmpty)
                              Text('${account!['profile_warning']}', style: const TextStyle(color: AsoudColors.danger)),
                            _OfficePanel(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text('الگوی مجوزهای این حساب',
                                    style: TextStyle(fontWeight: FontWeight.w800)),
                                const SizedBox(height: 8),
                                DropdownButtonFormField<String>(
                                  key: ValueKey(selectorRevision),
                                  initialValue: selected ?? '',
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    labelText: 'پروفایل دسترسی (اختیاری)'),
                                  items: [
                                    const DropdownMenuItem(
                                      value: '', child: Text('بدون اتصال به پروفایل')),
                                    for (final p in profiles)
                                      DropdownMenuItem(
                                        value: '${p['name']}',
                                        enabled: p['enabled'] != false,
                                        child: Text('${p['title']}${p['enabled'] == false ? ' (غیرفعال)' : ''}',
                                            overflow: TextOverflow.ellipsis),
                                      ),
                                  ],
                                  onChanged: busy || !editable || staleAccount ? null : (value) {
                                    if (value == null) return;
                                    if (value.isEmpty) {
                                      if (copiedProfile != null || mismatch) {
                                        previewProfile('revoke');
                                      } else if (profileOperation != null) {
                                        cancelPreview();
                                      }
                                    } else {
                                      previewProfile(liveProfile ? 'link' : 'apply', target: value);
                                    }
                                  },
                                ),
                                if (staleAccount)
                                  TextButton(onPressed: busy ? null : load, child: const Text('تازه‌سازی حساب'))
                                else if (profileOperation != null) ...[
                                  Text(_operationLabel!),
                                  const Text('پیش‌نمایش آماده است. تغییر نهایی با تأیید و ذخیره انجام می‌شود.'),
                                  TextButton(
                                    onPressed: busy ? null : cancelPreview,
                                    child: const Text('انصراف از پیش‌نمایش'),
                                  ),
                                ] else if (editable) ...[
                                  Wrap(spacing: 8, children: [
                                    if (!liveProfile && selected != null && selectedProfile?['enabled'] != false && !mismatch)
                                      TextButton(onPressed: busy ? null : () => previewProfile('link', target: selected),
                                        child: const Text('اتصال زنده پس از بازبینی')),
                                    if (liveProfile)
                                      TextButton(onPressed: busy ? null : () => previewProfile('freeze'),
                                        child: const Text('تبدیل اتصال زنده به کپی ثابت')),
                                    if (canRefresh)
                                      TextButton(onPressed: busy ? null : () => previewProfile('refresh'),
                                        child: const Text('به‌روزرسانی کپی پروفایل')),
                                    if (mismatch && selected != null && selectedProfile?['enabled'] != false)
                                      TextButton(onPressed: busy ? null : () => previewProfile('apply', target: selected),
                                        child: const Text('بازبینی و اعمال پروفایل')),
                                    if (copiedProfile != null || mismatch)
                                      TextButton(onPressed: busy ? null : () => previewProfile('revoke'),
                                        child: const Text('حذف سهم پروفایل و حفظ مجوزهای اختصاصی')),
                                    if (!mismatch && (assignedActions.isNotEmpty ||
                                        grants.values.any((actions) => actions.isNotEmpty)))
                                      TextButton(
                                        style: TextButton.styleFrom(foregroundColor: AsoudColors.danger),
                                        onPressed: busy ? null : () => previewProfile('base'),
                                        child: const Text('پاک‌کردن همه مجوزهای افزوده این دفتر'),
                                      ),
                                  ]),
                                  const Text('انتخاب پروفایل، پیش‌نمایش را آماده می‌کند. حذف سهم پروفایل، مجوزهای اختصاصی را حفظ می‌کند.',
                                      style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
                                ],
                              ],
                            )),
                          ],
                          AccessPermissionMatrix(
                              catalog: catalog,
                              layout: protectedAccount ? null : catalogLayout,
                              grants: grants,
                              inactive: inactiveModules(account!['native_inactive']),
                              actionGroups: actionGroups,
                              selectedActions: proposedActions,
                              actionsEnabled: canEditActions,
                              enabled: canEditMatrix,
                              onChanged: () => setState(() {})),
                          if (account!['action_permissions_invalid'] == true)
                            const Text(
                                'مجوز تخصصی این تخصیص قابل احراز نیست؛ بررسی مدیر لازم است.'),
                          if (!protectedAccount)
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
                              if (!historyEnded)
                                TextButton(onPressed: historyBusy ? null : moreHistory, child: const Text('سوابق بیشتر')),
                            ]),
                          if (error != null)
                            Text(error!,
                                style:
                                    const TextStyle(color: AsoudColors.danger)),
                          if (error != null)
                            TextButton(onPressed: busy ? null : load,
                                child: const Text('دریافت دوباره و کنارگذاشتن پیش‌نویس')),
                          if (editable) FilledButton(
                              onPressed: canSave ? save : null,
                              child: Text(
                                  busy ? 'در حال ذخیره…' : 'ذخیره دسترسی‌ها')),
                        ]),
                      ])),
                    ])))));
}
