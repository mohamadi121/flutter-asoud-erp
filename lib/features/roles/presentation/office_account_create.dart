part of 'office_users_page.dart';

class _OfficeAccountCreateState extends State<OfficeAccountCreate> {
  final username = TextEditingController();
  final existingUser = TextEditingController();
  final channels = <String>{};
  String? employee, error;
  bool busy = false;
  Future<AccessMap>? hrSnapshot;
  late Future<dynamic> officeProfiles;
  AccessMap? selectedProfile;
  bool liveProfile = false;
  List<AccessMap> selectedGroups = [];
  Map<String, List<String>>? manualGrants;
  Set<String> get selectedActions => actionPermissionKeys(selectedProfile?['action_permissions']);
  Map<String, List<String>> grants = {};

  @override
  void initState() {
    super.initState();
    officeProfiles = _loadProfiles();
    _select(widget.initialEmployee);
  }

  @override
  void dispose() {
    username.dispose();
    existingUser.dispose();
    super.dispose();
  }

  void _select(String? name) {
    employee = name;
    error = null;
    channels.clear();
    selectedProfile = null;
    liveProfile = false;
    manualGrants = null;
    selectedGroups = [];
    grants = {};
    hrSnapshot = name == null
        ? null
        : widget.repository.call('get_account', {
            'company': widget.company,
            'employee': name,
          }).then((result) => Map<String, dynamic>.from(result as Map));
  }

  Future<dynamic> _loadProfiles() =>
      widget.repository.call('list_profiles', {'company': widget.company});

  Future<void> linkExisting() async {
    if (busy || employee == null) return;
    if (existingUser.text.trim().isEmpty) {
      setState(() => error = 'شناسه حساب موجود را وارد کنید.');
      return;
    }
    final approved = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('تأیید اتصال حساب موجود'),
      content: const Text('حساب موجود به این پرسنل متصل می‌شود. مجوزها و محدودیت‌های قبلی حساب حفظ می‌شوند.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('تأیید اتصال'))]));
    if (!mounted || approved != true || busy) return;
    setState(() { busy = true; error = null; });
    try {
      await widget.repository.call('create_account', {'company': widget.company,
        'employee': employee, 'existing_user': existingUser.text.trim()});
      if (!mounted) return;
      await Navigator.push<void>(context, MaterialPageRoute(builder: (_) =>
          OfficeAccountDetails(company: widget.company, employee: employee!,
              repository: widget.repository, reviewAccess: true)));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _review(AccessMap person, {bool generate = false}) async {
    final chosen = employee;
    final alias = username.text.trim().toLowerCase();
    if (busy || chosen == null || channels.isEmpty) return;
    if (!RegExp(r'^[a-z][a-z0-9_]{2,39}$').hasMatch(alias) ||
        const {'administrator', 'guest'}.contains(alias)) {
      setState(() => error =
          'نام کاربری باید ۳ تا ۴۰ نویسه باشد، با حرف انگلیسی آغاز شود و فقط حرف، عدد یا زیرخط داشته باشد.');
      return;
    }
    final selected = channels.toList(growable: false);
    setState(() {
      busy = true;
      error = null;
    });
    var created = false;
    try {
      AccessMap? profilePreview;
      if (selectedProfile case final profile?) {
        final response = await widget.repository.call('get_profile', {
          'company': widget.company, 'name': profile['name'], 'preview': 1,
          'title': profile['title'], 'description': profile['description'] ?? '',
          'enabled': 1, 'grants': grants,
          'action_permissions': selectedActions.toList()..sort(),
        });
        if (response is! Map || response['preview'] is! Map) throw const ApiException.protocol();
        profilePreview = Map<String, dynamic>.from(response['preview'] as Map);
        if (profilePreview['effective_grants'] is! Map || profilePreview['effective_actions'] is! List) {
          throw const ApiException.protocol();
        }
      }
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(generate ? 'ایجاد حساب و تولید کد' : 'بررسی ایجاد حساب'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${person['title'] ?? ''}'),
              Text(alias, textDirection: TextDirection.ltr),
              Text(selected.map((c) => _invitationLabels[c]!).join('، ')),
              const Text('دسترسی اولیه: پایهٔ شخصی در همین دفتر'),
              if (selectedProfile case final profile?)
                Text('پروفایل دسترسی: ${profile['title']}'),
              if (selectedProfile != null) ...[
                Text(liveProfile ? 'اتصال زنده: تغییرات تأییدشده بعدی پروفایل روی سهم این حساب اعمال می‌شود.'
                    : 'کپی ثابت: تغییرات بعدی پروفایل، این حساب را تغییر نمی‌دهد.'),
                const Text('این پیش‌نمایش، سهم پروفایل برای حساب جدید است؛ حساب هنوز ساخته نشده است.'),
                Text('${profilePreview?['scope_notice'] ?? ''}'),
              ],
              for (final change in permissionChanges(
                before: const {}, after: profilePreview == null ? grants : accessGrants(profilePreview['effective_grants']),
                catalog: accessRows(person['catalog']), groups: selectedGroups,
                initialActions: const {}, selectedActions: profilePreview == null
                    ? selectedActions : actionPermissionKeys(profilePreview['effective_actions']),
              ))
                Text(change),
              if (generate)
                const Text('کد واقعی فقط پس از تأیید ایجاد حساب صادر می‌شود.'),
            ],
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('بازگشت')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('ایجاد حساب')),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      final params = {
        'company': widget.company,
        'employee': chosen,
        'channels': selected
      };
      await widget.repository.call('create_account', {
        ...params,
        'username': alias,
        if (selectedProfile case final profile?) ...{
          'profile': profile['name'],
          'profile_revision': profile['modified'],
          'profile_operation': liveProfile ? 'link' : 'apply',
          if (selectedActions.isNotEmpty) 'action_permissions': selectedActions.toList()..sort(),
        },
        if (selectedProfile != null ||
            grants.values.any((row) => row.isNotEmpty))
          'grants': grants,
      });
      created = true;
      final activation = await widget.repository.call('invite_account', params);
      if (!mounted) return;
      await showActivation(context, activation);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      if (created) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
          'حساب ایجاد شد اما دعوت تکمیل نشد. از مدیریت همان حساب دوباره تلاش کنید. ${failureMessage(e)}',
        )));
        Navigator.pop(context);
      } else {
        setState(() => error = failureMessage(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AccessScopeGuard(repository: widget.repository, child: Directionality(
        textDirection: TextDirection.rtl,
        child: FutureBuilder<AccessMap>(
          key: ValueKey(employee),
          future: hrSnapshot,
          builder: (context, snapshot) {
            final person = snapshot.data;
            return Scaffold(
              backgroundColor: _createBackground,
              appBar: const _OfficeAccessHeader(
                  title: 'ایجاد حساب کاربری',
                  subtitle: 'برای پرسنل ثبت‌شده در منابع انسانی'),
              body: ListView(padding: const EdgeInsets.all(10), children: [
                if (person?['can_link_account'] == true)
                  _OfficePanel(child: ExpansionTile(title: const Text('اتصال حساب موجود'), children: [
                    TextField(controller: existingUser, textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'شناسه ورود حساب موجود')),
                    FilledButton(onPressed: busy ? null : linkExisting, child: const Text('بررسی و اتصال حساب')),
                  ])),
                _OfficePanel(
                    borderColor: _createBorder,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _sectionTitle('اطلاعات پرسنل', Icons.badge_outlined),
                          const SizedBox(height: 8),
                          if (person != null) ...[
                            _OfficePersonHeading(
                              name: '${person['title'] ?? ''}',
                              designation: '${person['designation'] ?? ''}',
                              department: '${person['department'] ?? ''}',
                              code: toPersianDigits(
                                  '${person['personnel_code'] ?? ''}'),
                              status: 'بدون حساب',
                              color: AsoudColors.warning,
                            ),
                            if (widget.people
                                    .where((row) =>
                                        '${row['user_id'] ?? ''}'.isEmpty)
                                    .length >
                                1)
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => setState(() => _select(null)),
                                  child: const Text('تغییر پرسنل'),
                                ),
                              ),
                          ] else if (widget.people.isEmpty)
                            const Text('پرسنل بدون حساب در این دفتر یافت نشد.')
                          else
                            DropdownButtonFormField<String>(
                              initialValue: employee,
                              isExpanded: true,
                              decoration: _createInput('انتخاب پرسنل موجود'),
                              items: [
                                for (final p in widget.people.where(
                                    (p) => '${p['user_id'] ?? ''}'.isEmpty))
                                  DropdownMenuItem(
                                      value: '${p['name']}',
                                      child: Text('${p['employee_name']}',
                                          overflow: TextOverflow.ellipsis)),
                              ],
                              onChanged: busy
                                  ? null
                                  : (value) => setState(() => _select(value)),
                            ),
                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const LinearProgressIndicator(),
                          if (snapshot.hasError)
                            TextButton(
                                onPressed: busy
                                    ? null
                                    : () => setState(() => _select(employee)),
                                child: const Text(
                                    'دریافت پرونده ناموفق بود؛ تلاش دوباره')),
                        ])),
                _OfficePanel(
                    borderColor: _createBorder,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _sectionTitle('اطلاعات ورود', Icons.lock_outline),
                          const SizedBox(height: 8),
                          const Text('نام کاربری', style: _createLabel),
                          const SizedBox(height: 5),
                          TextField(
                            controller: username,
                            enabled: !busy,
                            autocorrect: false,
                            textDirection: TextDirection.ltr,
                            keyboardType: TextInputType.visiblePassword,
                            decoration: _createInput(null,
                                hint: 'مثلاً sara_mohammadi'),
                          ),
                        ])),
                _accessCard(person),
                _OfficePanel(
                    borderColor: _createBorder,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _sectionTitle('دعوت و فعال‌سازی', Icons.mail_outline,
                              iconAtEnd: true),
                          const SizedBox(height: 6),
                          const Text('یک یا چند روش را با تیک انتخاب کن.',
                              style: _createHelp),
                          for (final channel in _invitationLabels.keys)
                            _channelRow(channel, person),
                          if (channels.contains('manual') && person != null)
                            _ManualCodeNotice(
                              onGenerate: busy
                                  ? null
                                  : () => _review(person, generate: true),
                            ),
                        ])),
                if (error != null)
                  Text(error!,
                      style: const TextStyle(color: AsoudColors.danger)),
              ]),
              bottomNavigationBar: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: _createBackground,
                    border: Border(top: BorderSide(color: _createBorder)),
                  ),
                  child: SafeArea(
                      child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Row(children: [
                      OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            side: const BorderSide(color: _createBorder),
                            shape: _createButtonShape,
                          ),
                          onPressed: busy ? null : () => Navigator.pop(context),
                          child: const Text('انصراف')),
                      const SizedBox(width: 8),
                      Expanded(
                          child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _createBlue,
                          shape: _createButtonShape,
                          textStyle:
                              const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        onPressed: busy || person == null || channels.isEmpty
                            ? null
                            : () => _review(person),
                        child:
                            Text(busy ? 'در حال انجام…' : 'بررسی و ایجاد حساب'),
                      )),
                    ]),
                  ))),
            );
          },
        ),
      ));

  Widget _accessCard(AccessMap? person) => _OfficePanel(
        borderColor: _createBorder,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _sectionTitle('دسترسی حساب', Icons.shield_outlined, iconAtEnd: true),
          const SizedBox(height: 8),
          const _InviteNotice('دسترسی پایهٔ شخصی در همین دفتر فعال است.'),
          if (person != null)
            FutureBuilder<dynamic>(
              future: officeProfiles,
              builder: (context, result) {
                if (result.hasError) {
                  return TextButton(
                    onPressed: busy
                        ? null
                        : () =>
                            setState(() => officeProfiles = _loadProfiles()),
                    child:
                        const Text('دریافت پروفایل‌ها ناموفق بود؛ تلاش دوباره'),
                  );
                }
                if (result.data case final Map data) {
                  final profiles = accessRows(data['profiles'])
                      .where((row) =>
                          !readOnlyProfile(row) &&
                          row['enabled'] != false &&
                          row['company'] == widget.company &&
                          row['name'] is String &&
                          row['modified'] is String)
                      .toList();
                  final catalog = accessRows(person['catalog']);
                  final groups = visibleActionGroups(data['secretariat_permissions']);
                  final rights = permissionRows(groups);
                  final allowed = {
                    for (final row in catalog) if (row['inactive'] != true) row['doctype']:
                        actionPermissionKeys(row['editable_actions'] ?? row['actions'])
                  };
                  bool assignable(AccessMap profile) {
                    final actions = actionPermissionKeys(profile['action_permissions']);
                    if (actions.isNotEmpty && (data['can_edit_actions'] != true ||
                        !actions.every((key) => mayAddAction(rights[key])))) {
                      return false;
                    }
                    return accessGrants(profile['grants']).entries.every((entry) =>
                        entry.value.every((key) => allowed[entry.key]?.contains(key) == true));
                  }
                  void selectProfile(AccessMap? profile) {
                    setState(() {
                      if (profile == null) {
                        liveProfile = false;
                        grants = manualGrants ?? {};
                        manualGrants = null;
                        selectedGroups = [];
                      } else {
                        manualGrants ??= grants;
                        grants = accessGrants(profile['grants']);
                        selectedGroups = groups;
                      }
                      selectedProfile = profile;
                    });
                  }
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 8),
                        const Text('پروفایل دسترسی', style: _createLabel),
                        const SizedBox(height: 5),
                        DropdownButtonFormField<String>(
                          key: ValueKey(selectedProfile?['name']),
                          initialValue:
                              selectedProfile?['name'] as String? ?? '',
                          isExpanded: true,
                          decoration: _createInput(null),
                          items: [
                            const DropdownMenuItem(
                                value: '', child: Text('بدون پروفایل')),
                            for (final profile in profiles)
                              DropdownMenuItem(
                                  value: profile['name'] as String,
                                  enabled: assignable(profile),
                                  child: Text('${profile['title']}${assignable(profile) ? '' : ' (غیرقابل واگذاری)'}',
                                      overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: busy
                              ? null
                              : (value) => selectProfile(profiles
                                  .where((row) => row['name'] == value).firstOrNull),
                        ),
                        if (profiles.any((p) => !assignable(p)))
                          const Text('پروفایل دارای مجوز غیرفعال یا خارج از اختیار شما به‌صورت ناقص تخصیص داده نمی‌شود.',
                              style: _createHelp),
                        if (catalog.isNotEmpty || selectedActions.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          const Text('مجوزهای سند و جزئیات',
                              style: _createLabel),
                          AccessPermissionMatrix(
                            catalog: catalog,
                            layout: accessRows([person['catalog_layout']])
                                .firstOrNull,
                            grants: grants,
                            compareGrants:
                                accessGrants(selectedProfile?['grants']),
                            linkDetails: true,
                            inactive: inactiveModules(data['native_inactive']),
                            actionGroups: selectedActions.isNotEmpty ? groups : const [],
                            selectedActions: selectedActions,
                            actionsEnabled: false,
                            enabled: !busy && selectedProfile == null,
                            onChanged: () => setState(() {}),
                          ),
                          if (selectedProfile == null)
                            const Text('کادر نارنجی نشان‌دهنده مجوز اختصاصی این حساب است.', style: _createHelp),
                        ],
                        if (selectedProfile != null) ...[
                          SwitchListTile(value: liveProfile,
                            title: const Text('اتصال زنده به پروفایل'),
                            subtitle: const Text('خاموش: کپی ثابت؛ روشن: سهم پروفایل با ذخیره‌های تأییدشده بعدی به‌روز می‌شود.'),
                            onChanged: busy ? null : (value) => setState(() => liveProfile = value)),
                          const Text('نوع اتصال و مجوزها پیش از ایجاد بازبینی می‌شوند. تغییر اختصاصی پس از ایجاد حساب در دسترس است.',
                              style: _createHelp),
                        ],
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            shape: _createButtonShape, side: const BorderSide(color: _createBorder)),
                          onPressed: busy ? null : () {
                            if (selectedProfile != null) {
                              selectProfile(null);
                            } else {
                              setState(() => grants = {});
                            }
                          },
                          child: Text(selectedProfile == null ? 'پاک‌کردن تغییرات جدول'
                              : 'برداشتن پروفایل و ویرایش اختصاصی'),
                        ),
                      ]);
                }
                return const LinearProgressIndicator();
              },
            ),
        ]),
      );

  Widget _channelRow(String channel, AccessMap? person) {
    final manual = channel == 'manual';
    final contact = '${person?[channel] ?? ''}'.trim();
    final missing = !manual && contact.isEmpty;
    final available = person != null && !missing;
    final status = person == null || !missing
        ? null
        : person.containsKey(channel)
            ? 'در پرونده ثبت نشده یا نامعتبر است'
            : 'از سرور دریافت نشد';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CheckboxListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        activeColor: _createBlue,
        checkboxShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(2)),
        ),
        side: const BorderSide(color: Color(0xFF8499B3)),
        title: Row(children: [
          Expanded(
              child: Text(_invitationLabels[channel]!, style: _createLabel)),
          if (status != null)
            Flexible(
                child:
                    Text(status, style: _createHelp, textAlign: TextAlign.end)),
        ]),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        value: available && channels.contains(channel),
        onChanged: !available || busy
            ? null
            : (checked) => setState(() {
                  if (checked == true) {
                    channels.add(channel);
                  } else {
                    channels.remove(channel);
                  }
                }),
      ),
      if (!manual) ...[
        Text(
            channel == 'mobile'
                ? 'شماره همراه از پروندهٔ پرسنلی'
                : 'ایمیل از پروندهٔ پرسنلی',
            style: _createLabel),
        const SizedBox(height: 5),
        _InviteReadout(missing ? '' : _maskedContact(channel, contact),
            ltr: channel == 'email'),
        if (channel == 'mobile') ...[
          const SizedBox(height: 3),
          const Text(
              'در صورت نبود شماره، این فیلد خالی و گزینهٔ پیامک غیرفعال می‌شود.',
              style: _createHelp),
        ],
        const Divider(height: 16, color: _createBorder),
      ],
    ]);
  }
}

const _invitationLabels = {
  'mobile': 'ارسال پیامک',
  'email': 'ارسال ایمیل',
  'manual': 'تحویل دستی کد یک‌بارمصرف'
};

String _maskedContact(String channel, String contact) {
  if (channel == 'mobile' && contact.length >= 7) {
    return toPersianDigits(
        '${contact.substring(0, 3)} *** ${contact.substring(contact.length - 4)}');
  }
  final at = contact.indexOf('@');
  if (channel == 'email' && at > 0) {
    return '${contact.substring(0, 1)}***${contact.substring(at)}';
  }
  return '***';
}

const _createBackground = Color(0xFFF2F6FC);
const _createBlue = Color(0xFF1662DD);
const _createBorder = Color(0xFFD3E0F2);
const _createLabel = TextStyle(
    color: Color(0xFF142D4F), fontSize: 13, fontWeight: FontWeight.w800);
const _createHelp = TextStyle(color: Color(0xFF496483), fontSize: 12);
const _createButtonShape =
    RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(7)));

InputDecoration _createInput(String? label, {String? hint}) {
  const border = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
    borderSide: BorderSide(color: _createBorder),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    border: border,
    enabledBorder: border,
    focusedBorder:
        border.copyWith(borderSide: const BorderSide(color: _createBlue)),
  );
}

Widget _sectionTitle(String title, IconData icon, {bool iconAtEnd = false}) {
  final badge = Container(
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      color: const Color(0xFFE7F0FD),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Icon(icon, size: 16, color: _createBlue),
  );
  return Row(children: [
    if (!iconAtEnd) ...[badge, const SizedBox(width: 8)],
    Expanded(child: Text(title, style: _createLabel.copyWith(fontSize: 15))),
    if (iconAtEnd) ...[const SizedBox(width: 8), badge],
  ]);
}

class _InviteReadout extends StatelessWidget {
  const _InviteReadout(this.value, {this.ltr = true});
  final String value;
  final bool ltr;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 40),
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F8FC),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _createBorder),
        ),
        child: Text(value,
            style: _createHelp,
            textDirection: ltr ? TextDirection.ltr : TextDirection.rtl),
      );
}

class _ManualCodeNotice extends StatelessWidget {
  const _ManualCodeNotice({required this.onGenerate});
  final VoidCallback? onGenerate;

  @override
  Widget build(BuildContext context) => _InviteNotice(
        'کد فقط در مرحلهٔ دعوت معتبر است. پرسنل هنگام فعال‌سازی رمز خودش را تعیین می‌کند.',
        readout: 'کد پس از ایجاد حساب صادر می‌شود',
        action: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            shape: _createButtonShape,
            side: const BorderSide(color: _createBorder),
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          onPressed: onGenerate,
          child: const Text('تولید'),
        ),
        detail:
            'کد واقعی بعد از صدور فقط یک بار برای مشاهده و کپی نمایش داده می‌شود.',
      );
}

class _InviteNotice extends StatelessWidget {
  const _InviteNotice(this.message, {this.readout, this.detail, this.action});
  final String message;
  final String? readout, detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFEDF3FD),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _createBorder),
        ),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(message, style: _createHelp),
          if (readout != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _InviteReadout(readout!, ltr: false)),
              if (action != null) ...[const SizedBox(width: 6), action!],
            ]),
          ],
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(detail!, style: _createHelp),
          ],
        ]),
      );
}
