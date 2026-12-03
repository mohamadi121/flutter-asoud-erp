import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/offline/queued_offline_exception.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_repository.dart';
import 'secretariat_form_widgets.dart';

enum SecretariatCreateResult { created, queued }

class CreateSecretariatPage extends StatefulWidget {
  const CreateSecretariatPage(
      {required this.company, required this.repository, this.offline = false, super.key});
  final String company;
  final SecretariatCreateRepository repository;
  final bool offline;

  @override
  State<CreateSecretariatPage> createState() => _CreateSecretariatPageState();
}

class _CreateSecretariatPageState extends State<CreateSecretariatPage> {
  final title = TextEditingController();
  final form = GlobalKey<FormState>();
  final unitSearch = TextEditingController();
  late final String requestKey =
      List.generate(32, (_) => Random.secure().nextInt(16).toRadixString(16))
          .join();
  late Future<List<SecretariatChoice>> options;
  final departments = <String>{};
  final draftDepartments = <String>{};
  SecretariatChoice? contact;
  bool wholeOffice = true, active = true, unitOpen = false;
  bool saving = false, canPop = false, confirming = false;
  Object? error;

  @override
  void initState() {
    super.initState();
    options = widget.repository.createOptions(widget.company);
  }

  @override
  void dispose() {
    title.dispose();
    unitSearch.dispose();
    super.dispose();
  }

  bool get dirty =>
      title.text.isNotEmpty ||
      !wholeOffice ||
      !active ||
      contact != null ||
      departments.isNotEmpty ||
      draftDepartments.isNotEmpty;

  void leave([SecretariatCreateResult? result]) {
    setState(() => canPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  Future<void> cancel() async {
    if (saving || confirming || canPop) return;
    if (!dirty) return leave();
    confirming = true;
    final discard = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
              title: const Text('انصراف از ایجاد دبیرخانه؟'),
              content: const Text('اطلاعات واردشده ذخیره نخواهند شد.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('ادامه ویرایش')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: const Text('انصراف')),
              ],
            ));
    confirming = false;
    if (mounted && discard == true) leave();
  }

  Future<void> save() async {
    if (saving ||
        canPop ||
        !(form.currentState?.validate() ?? false) ||
        (!wholeOffice && departments.isEmpty)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.create(widget.company,
          title: title.text.trim(),
          wholeOffice: wholeOffice,
          departments: wholeOffice ? [] : departments.toList(),
          contact: contact?.id,
          active: active,
          requestKey: requestKey);
      if (mounted) leave(SecretariatCreateResult.created);
    } on QueuedOfflineException {
      if (mounted) leave(SecretariatCreateResult.queued);
    } catch (failure) {
      if (mounted) {
        setState(() {
          saving = false;
          error = failure;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const header = AsoudHeader(
        title: 'ایجاد دبیرخانه',
        subtitle: 'تنظیمات دبیرخانه',
        action: AsoudIconBox(
            icon: Icons.domain_outlined, color: AsoudColors.primary));
    return PopScope<SecretariatCreateResult>(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(cancel());
      },
      child: FutureBuilder<List<SecretariatChoice>>(
          future: options,
          builder: (context, snapshot) {
            final units = snapshot.data;
            final valid = units != null &&
                title.text.trim().isNotEmpty &&
                (wholeOffice || departments.isNotEmpty);
            return Scaffold(
              backgroundColor: AsoudColors.background,
              appBar: PreferredSize(
                  preferredSize: header.preferredSize,
                  child: const ColoredBox(color: Colors.white, child: header)),
              bottomNavigationBar: SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                    decoration: const BoxDecoration(
                        color: Colors.white,
                        border:
                            Border(top: BorderSide(color: AsoudColors.border))),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(failureDetail(error),
                                  key: const ValueKey('secretariat-save-error'),
                                  style: const TextStyle(
                                      color: AsoudColors.danger)),
                            ),
                          Row(children: [
                            Expanded(
                                child: OutlinedButton(
                                    onPressed: saving ? null : cancel,
                                    child: const Text('انصراف'))),
                            const SizedBox(width: 10),
                            Expanded(
                                child: FilledButton.icon(
                                    onPressed: valid && !saving ? save : null,
                                    style: FilledButton.styleFrom(
                                        backgroundColor: AsoudColors.primary),
                                    icon: saving
                                        ? const SizedBox.square(
                                            dimension: 16,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2))
                                        : const Icon(Icons.check),
                                    label: Text(
                                        saving ? 'در حال ذخیره' : 'ذخیره'))),
                          ]),
                        ]),
                  )),
              body: units != null
                  ? Form(
                      key: form,
                      child: ListView(
                          padding: const EdgeInsets.all(14),
                          children: [
                            if (widget.offline)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 12),
                                child: Text('ثبت روی این دستگاه می‌ماند؛ کد را سرور پس از تأیید اختصاص می‌دهد.'),
                              ),
                            secretariatSection('مشخصات دبیرخانه',
                                Icons.domain_outlined, AsoudColors.primary, [
                              AppTextField(
                                  label: 'دفتر کار جاری',
                                  initialValue: widget.company,
                                  labelOutside: true,
                                  readOnly: true,
                                  prefixIcon:
                                      const Icon(Icons.apartment_outlined),
                                  suffixIcon: const Icon(Icons.lock_outline)),
                              const SizedBox(height: 10),
                              const Text.rich(
                                  TextSpan(children: [
                                    TextSpan(text: 'نام دبیرخانه '),
                                    TextSpan(
                                        text: '*',
                                        style: TextStyle(
                                            color: AsoudColors.danger)),
                                  ]),
                                  style: TextStyle(
                                      fontSize: 14, color: AsoudColors.muted)),
                              const SizedBox(height: 8),
                              Semantics(
                                  label: 'نام دبیرخانه، الزامی',
                                  child: AppTextField(
                                      label: '',
                                      controller: title,
                                      enabled: !saving,
                                      hint: 'مثلاً دبیرخانه مرکزی',
                                      maxLength: 140,
                                      counterText: '',
                                      onChanged: (_) => setState(() {}),
                                      validator: (value) =>
                                          (value?.trim().isEmpty ?? true)
                                              ? 'نام دبیرخانه را وارد کنید.'
                                              : null)),
                              const SizedBox(height: 10),
                              const AppTextField(
                                  label: 'کد دبیرخانه',
                                  initialValue: 'تخصیص خودکار هنگام ذخیره',
                                  labelOutside: true,
                                  readOnly: true,
                                  prefixIcon: Icon(Icons.tag),
                                  suffixIcon: Icon(Icons.lock_outline)),
                            ]),
                            secretariatSection('حوزه فعالیت دبیرخانه',
                                Icons.account_tree_outlined, AsoudColors.cyan, [
                              const Text('نوع پوشش *'),
                              const SizedBox(height: 7),
                              coverageOption(
                                  true,
                                  'کل دفتر کار',
                                  'پوشش تمام واحدهای سازمانی دفتر جاری',
                                  Icons.domain_outlined),
                              const SizedBox(height: 7),
                              if (units.isNotEmpty || !widget.offline)
                                coverageOption(
                                    false,
                                    'پوشش انتخابی',
                                    'پوشش واحدهای سازمانی مشخص',
                                    Icons.account_tree_outlined),
                              if (!wholeOffice) ...unitPicker(units),
                            ]),
                            secretariatSection('مسئول دبیرخانه',
                                Icons.person_outline, AsoudColors.purple, [
                              if (widget.offline)
                                const Text('انتخاب مسئول پرسنلی به اتصال سرور نیاز دارد.')
                              else SecretariatContactPicker(
                                search: (query, {required start}) => widget
                                    .repository
                                    .people(widget.company, query,
                                        start: start),
                                contact: contact,
                                enabled: !saving,
                                onChanged: (choice) =>
                                    setState(() => contact = choice),
                              ),
                            ]),
                            secretariatSection('وضعیت دبیرخانه',
                                Icons.settings_outlined, AsoudColors.success, [
                              AppSwitchTile(
                                  title: active
                                      ? 'دبیرخانه فعال'
                                      : 'دبیرخانه غیرفعال',
                                  subtitle: active
                                      ? 'قابل استفاده پس از تکمیل تنظیمات'
                                      : 'خارج از چرخه عملیات جدید',
                                  value: active,
                                  enabled: !saving,
                                  onChanged: (value) =>
                                      setState(() => active = value)),
                            ]),
                          ]))
                  : snapshot.hasError
                      ? Center(
                          child: ErrorState(
                              failure: failureCanRetry(snapshot.error)
                                  ? snapshot.error!
                                  : failureDetail(snapshot.error),
                              onRetry: failureCanRetry(snapshot.error)
                                  ? () => setState(() {
                                        options = widget.repository
                                            .createOptions(widget.company);
                                      })
                                  : null))
                      : const Center(child: CircularProgressIndicator()),
            );
          }),
    );
  }

  Widget coverageOption(
      bool value, String label, String subtitle, IconData icon) {
    final selected = wholeOffice == value;
    return Material(
        color: selected ? const Color(0xFFEAF3FF) : Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
                color: selected ? AsoudColors.primary : AsoudColors.border)),
        child: ListTile(
            dense: true,
            leading: Icon(icon, color: AsoudColors.cyan),
            title: Text(label),
            subtitle: Text(subtitle),
            selected: selected,
            trailing: Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18),
            onTap: saving
                ? null
                : () => setState(() {
                      wholeOffice = value;
                      if (value) {
                        departments.clear();
                        draftDepartments.clear();
                        unitOpen = false;
                      }
                    })));
  }

  List<Widget> unitPicker(List<SecretariatChoice> units) =>
      secretariatUnitPicker(
        units: units,
        departments: departments,
        draftDepartments: draftDepartments,
        unitOpen: unitOpen,
        saving: saving,
        unitSearch: unitSearch,
        setState: setState,
        togglePicker: () => setState(() {
          unitOpen = !unitOpen;
          unitSearch.clear();
          draftDepartments
            ..clear()
            ..addAll(departments);
        }),
        confirmSelection: () => setState(() {
          departments
            ..clear()
            ..addAll(draftDepartments);
          unitOpen = false;
        }),
      );
}
