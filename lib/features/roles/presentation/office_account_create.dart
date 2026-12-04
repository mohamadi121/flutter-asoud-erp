part of 'office_users_page.dart';

class _OfficeAccountCreateState extends State<OfficeAccountCreate> {
  final username = TextEditingController();
  final channels = <String>{};
  String? employee, error;
  bool busy = false;
  Future<AccessMap>? hrSnapshot;

  @override
  void initState() {
    super.initState();
    _select(widget.initialEmployee);
  }

  @override
  void dispose() {
    username.dispose();
    super.dispose();
  }

  void _select(String? name) {
    employee = name;
    error = null;
    channels.clear();
    hrSnapshot = name == null
        ? null
        : widget.repository.call('get_account', {
            'company': widget.company,
            'employee': name,
          }).then((result) => Map<String, dynamic>.from(result as Map));
  }

  Future<void> _review(AccessMap person) async {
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
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('بررسی ایجاد حساب'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${person['title'] ?? ''}'),
              Text(alias, textDirection: TextDirection.ltr),
              Text(selected.map((c) => _invitationLabels[c]!).join('، ')),
              const Text('دسترسی اولیه: پایهٔ شخصی در همین دفتر'),
            ],
          ),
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
      await widget.repository
          .call('create_account', {...params, 'username': alias});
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
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: FutureBuilder<AccessMap>(
          key: ValueKey(employee),
          future: hrSnapshot,
          builder: (context, snapshot) {
            final person = snapshot.data;
            return Scaffold(
              backgroundColor: AsoudColors.background,
              appBar: const _OfficeAccessHeader(
                  title: 'ایجاد حساب کاربری',
                  subtitle: 'برای پرسنل ثبت‌شده در منابع انسانی'),
              body: ListView(padding: const EdgeInsets.all(14), children: [
                _OfficePanel(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      _sectionTitle('اطلاعات پرسنل', Icons.badge_outlined),
                      const SizedBox(height: 8),
                      if (widget.people.isEmpty)
                        const Text('پرسنل بدون حساب در این دفتر یافت نشد.')
                      else
                        DropdownButtonFormField<String>(
                          initialValue: employee,
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: 'انتخاب پرسنل موجود'),
                          items: [
                            for (final p in widget.people
                                .where((p) => '${p['user_id'] ?? ''}'.isEmpty))
                              DropdownMenuItem(
                                  value: '${p['name']}',
                                  child: Text('${p['employee_name']}',
                                      overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: busy
                              ? null
                              : (value) => setState(() => _select(value)),
                        ),
                      if (snapshot.connectionState == ConnectionState.waiting)
                        const LinearProgressIndicator(),
                      if (snapshot.hasError)
                        TextButton(
                            onPressed: busy
                                ? null
                                : () => setState(() => _select(employee)),
                            child: const Text(
                                'دریافت پرونده ناموفق بود؛ تلاش دوباره')),
                      if (person != null) ...[
                        const SizedBox(height: 8),
                        Text('${person['title'] ?? ''}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        Text([
                          person['department'],
                          person['designation'],
                          person['personnel_code']
                        ]
                            .where((part) =>
                                part != null && '$part'.trim().isNotEmpty)
                            .join(' · ')),
                      ],
                    ])),
                _OfficePanel(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      _sectionTitle('اطلاعات ورود', Icons.lock_outline),
                      const SizedBox(height: 8),
                      TextField(
                        controller: username,
                        enabled: !busy,
                        autocorrect: false,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.visiblePassword,
                        decoration: const InputDecoration(
                            labelText: 'نام کاربری',
                            hintText: 'sara_mohammadi'),
                      ),
                    ])),
                _OfficePanel(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      _sectionTitle('دسترسی حساب', Icons.shield_outlined),
                      const Text('دسترسی پایهٔ شخصی در همین دفتر فعال است.'),
                      const Text(
                          'مجوزهای تخصصی از تب دسترسی‌ها در مدیریت حساب تنظیم می‌شوند.'),
                    ])),
                _OfficePanel(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      _sectionTitle('دعوت و فعال‌سازی', Icons.mail_outline),
                      const Text('یک یا چند روش را انتخاب کنید.'),
                      for (final channel in _invitationLabels.keys)
                        _channelRow(channel, person),
                      if (channels.contains('manual'))
                        const _InviteNotice(
                            'کد یک‌بارمصرف پس از ایجاد حساب روی سرور صادر می‌شود و فقط یک بار برای کپی نمایش داده می‌شود. پرسنل هنگام فعال‌سازی، رمز خودش را تعیین می‌کند.'),
                    ])),
                if (error != null)
                  Text(error!,
                      style: const TextStyle(color: AsoudColors.danger)),
              ]),
              bottomNavigationBar: SafeArea(
                  child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  OutlinedButton(
                      onPressed: busy ? null : () => Navigator.pop(context),
                      child: const Text('انصراف')),
                  const SizedBox(width: 8),
                  Expanded(
                      child: FilledButton(
                    onPressed: busy || person == null || channels.isEmpty
                        ? null
                        : () => _review(person),
                    child: Text(busy ? 'در حال انجام…' : 'بررسی و ایجاد حساب'),
                  )),
                ]),
              )),
            );
          },
        ),
      );

  Widget _channelRow(String channel, AccessMap? person) {
    final manual = channel == 'manual';
    final contact = '${person?[channel] ?? ''}'.trim();
    final missing = !manual && contact.isEmpty;
    final available = person != null && !missing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CheckboxListTile(
        title: Text(_invitationLabels[channel]!),
        subtitle: !missing || person == null
            ? null
            : Text(
                person.containsKey(channel)
                    ? 'در منابع انسانی ثبت نشده یا نامعتبر است'
                    : 'نسخهٔ سرور، این اطلاعات را برنمی‌گرداند',
              ),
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
        Text(channel == 'mobile' ? 'شماره همراه از HR' : 'ایمیل از HR',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        _InviteNotice(missing ? '—' : _maskedContact(channel, contact),
            ltr: !missing),
        const Divider(),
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
    return '${contact.substring(0, 3)} *** ${contact.substring(contact.length - 4)}';
  }
  final at = contact.indexOf('@');
  if (channel == 'email' && at > 0) {
    return '${contact.substring(0, 1)}***${contact.substring(at)}';
  }
  return '***';
}

Widget _sectionTitle(String title, IconData icon) => Row(children: [
      AsoudIconBox(icon: icon, color: AsoudColors.primary),
      const SizedBox(width: 8),
      Expanded(
          child:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
    ]);

class _InviteNotice extends StatelessWidget {
  const _InviteNotice(this.message, {this.ltr = false});
  final String message;
  final bool ltr;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: AsoudColors.primary.withValues(alpha: .055),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AsoudColors.border),
        ),
        child: Text(message,
            textDirection: ltr ? TextDirection.ltr : TextDirection.rtl),
      );
}
