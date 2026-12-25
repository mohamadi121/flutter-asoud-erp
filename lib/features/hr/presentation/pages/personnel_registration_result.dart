part of 'personnel_page.dart';

class _PersonnelRegistrationResultPage extends StatelessWidget {
  const _PersonnelRegistrationResultPage({
    required this.result,
    required this.companyLabel,
    required this.accountFeedback,
    required this.onOpenFile,
    required this.onAccount,
    required this.onFinish,
  });

  final PersonnelRegistration result;
  final String companyLabel;
  final String? accountFeedback;
  final VoidCallback onOpenFile, onFinish;
  final ValueChanged<String> onAccount;

  @override
  Widget build(BuildContext context) {
    final needsReview =
        result.identityReviewRequired && result.employeeId == null;
    final title = needsReview ? 'پروندهٔ در انتظار بررسی' : 'همکاری ثبت شد';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _canvas,
        appBar: _personnelHeader(context, title),
        bottomNavigationBar: _HrActionBar(
            label: 'پایان', icon: Icons.check_outlined, onPressed: onFinish),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (needsReview)
            const Text(
                'پروندهٔ شخص ذخیره شد؛ ثبت همکاری به بررسی هویت نیاز دارد.'),
          CapRows(values: {
            'شرکت': organizationLabel(companyLabel),
            if (result.branchId case final branch?)
              'شعبه': organizationLabel(branch),
            'کد مشترک شخص':
                capText(personnelDisplayCode(result.sharedPersonCode)),
            if (result.employeeId != null)
              'شماره پرسنلی': capText(personnelDisplayCode(
                  result.personnelNumber ?? result.sharedPersonCode)),
          }),
          FilledButton.icon(
            onPressed: onOpenFile,
            icon: const Icon(Icons.folder_open_outlined),
            label: Text(needsReview
                ? 'مشاهدهٔ پرونده'
                : 'بازکردن و تکمیل پروندهٔ پرسنلی'),
          ),
          if (result.employeeId != null && result.userId == null) ...[
            const SizedBox(height: 12),
            if (accountFeedback != null)
              Text(accountFeedback!)
            else ...[
              capSectionTitle('حساب کاربری اختیاری'),
              OutlinedButton(
                  onPressed: () => onAccount('create'),
                  child: const Text('ایجاد حساب کاربری')),
              TextButton(
                  onPressed: () => onAccount('link'),
                  child: const Text('اتصال حساب کاربری موجود')),
            ],
          ],
        ]),
      ),
    );
  }
}

class _PersonnelAccountDialog extends StatefulWidget {
  const _PersonnelAccountDialog({
    required this.mode,
    required this.company,
    required this.employeeId,
    required this.repository,
  });

  final String mode, company, employeeId;
  final HrOnboardingRepository repository;

  @override
  State<_PersonnelAccountDialog> createState() =>
      _PersonnelAccountDialogState();
}

class _PersonnelAccountDialogState extends State<_PersonnelAccountDialog> {
  final _form = GlobalKey<FormState>();
  final _login = TextEditingController();
  bool saving = false;
  String? error;
  ({int session, int office})? initialScope;

  bool get creating => widget.mode == 'create';

  @override
  void initState() {
    super.initState();
    initialScope = widget.repository.sessionScope;
  }

  @override
  void dispose() {
    _login.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (saving || !_form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (initialScope != widget.repository.sessionScope) {
        throw FrappeClient.queueContextChanged;
      }
      final value = _login.text.trim();
      final account = await widget.repository.manageAccount(
        company: widget.company,
        employeeId: widget.employeeId,
        accountMode: widget.mode,
        email: creating ? value : null,
        userId: creating ? null : value,
      );
      if (!mounted) return;
      if (account.employeeId != widget.employeeId ||
          account.companyId != widget.company ||
          account.userId == null) {
        throw const ApiException.protocol();
      }
      Navigator.pop(context, account);
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !saving,
        child: AlertDialog(
          title:
              Text(creating ? 'ایجاد حساب کاربری' : 'اتصال حساب کاربری موجود'),
          scrollable: true,
          content: Form(
              key: _form,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AppTextField(
                  controller: _login,
                  label: creating ? 'ایمیل ورود' : 'شناسه حساب کاربری',
                  required: true,
                  ltr: true,
                  enabled: !saving,
                  keyboardType: creating
                      ? TextInputType.emailAddress
                      : TextInputType.text,
                  validator: (value) {
                    final login = value?.trim() ?? '';
                    if (login.isEmpty) return 'شناسه ورود را وارد کنید.';
                    return creating ? IdentityValidators.email(login) : null;
                  },
                ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
              ])),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: saving ? null : _save,
                child:
                    Text(creating ? 'ایجاد و ارسال دعوت‌نامه' : 'اتصال حساب')),
          ],
        ),
      );
}
