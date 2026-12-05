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
              backgroundColor: _createBackground,
              appBar: const _OfficeAccessHeader(
                  title: 'ایجاد حساب کاربری',
                  subtitle: 'برای پرسنل ثبت‌شده در منابع انسانی'),
              body: ListView(padding: const EdgeInsets.all(10), children: [
                _OfficePanel(
                    borderColor: _createBorder,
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
                          if (person != null) ...[
                            const SizedBox(height: 8),
                            Text('${person['title'] ?? ''}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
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
                    borderColor: _createBorder,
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
                            decoration: _createInput('نام کاربری',
                                hint: 'sara_mohammadi'),
                          ),
                        ])),
                _OfficePanel(
                    borderColor: _createBorder,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _sectionTitle('دسترسی حساب', Icons.shield_outlined),
                          const SizedBox(height: 8),
                          const _InviteNotice(
                              'دسترسی پایهٔ شخصی در همین دفتر فعال است. مجوزهای تخصصی از تب دسترسی‌ها در مدیریت حساب تنظیم می‌شوند.'),
                        ])),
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
                          if (channels.contains('manual'))
                            const _ManualCodeNotice(),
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
      );

  Widget _channelRow(String channel, AccessMap? person) {
    final manual = channel == 'manual';
    final contact = '${person?[channel] ?? ''}'.trim();
    final missing = !manual && contact.isEmpty;
    final available = person != null && !missing;
    final status = person == null || !missing
        ? null
        : person.containsKey(channel)
            ? 'در HR ثبت نشده یا نامعتبر است'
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
        Text(channel == 'mobile' ? 'شماره همراه از HR' : 'ایمیل از HR',
            style: _createLabel),
        const SizedBox(height: 5),
        _InviteReadout(missing ? '' : _maskedContact(channel, contact)),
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
    return '${contact.substring(0, 3)} *** ${contact.substring(contact.length - 4)}';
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

InputDecoration _createInput(String label, {String? hint}) {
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
  const _ManualCodeNotice();

  @override
  Widget build(BuildContext context) => const _InviteNotice(
        'کد فقط در مرحلهٔ دعوت معتبر است. پرسنل هنگام فعال‌سازی رمز خودش را تعیین می‌کند.',
        readout: 'کد پس از ایجاد حساب صادر می‌شود',
        detail:
            'کد واقعی بعد از صدور فقط یک بار برای مشاهده و کپی نمایش داده می‌شود.',
      );
}

class _InviteNotice extends StatelessWidget {
  const _InviteNotice(this.message, {this.readout, this.detail});
  final String message;
  final String? readout, detail;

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
            _InviteReadout(readout!, ltr: false),
          ],
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(detail!, style: _createHelp),
          ],
        ]),
      );
}
