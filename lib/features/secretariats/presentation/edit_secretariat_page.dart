import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_repository.dart';
import 'secretariat_form_widgets.dart';

class EditSecretariatPage extends StatefulWidget {
  const EditSecretariatPage(
      {required this.company,
      required this.id,
      required this.repository,
      this.officeIsCurrent = true,
      this.onCoverage,
      super.key});

  final String company, id;
  final SecretariatEditRepository repository;
  final bool officeIsCurrent;
  final Future<void> Function()? onCoverage;

  @override
  State<EditSecretariatPage> createState() => _EditSecretariatPageState();
}

class _EditSecretariatPageState extends State<EditSecretariatPage> {
  final title = TextEditingController();
  final form = GlobalKey<FormState>();
  SecretariatEditData? baseline;
  SecretariatChoice? contact;
  Object? error;
  bool active = true,
      loading = true,
      busy = false,
      saving = false,
      conflict = false,
      canPop = false;

  bool get dirty =>
      baseline != null &&
      (title.text.trim() != baseline!.details.entry.title.trim() ||
          contact?.id != baseline!.contact?.id ||
          active != baseline!.details.entry.active);

  @override
  void initState() {
    super.initState();
    if (widget.officeIsCurrent) unawaited(load());
  }

  @override
  void didUpdateWidget(covariant EditSecretariatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.officeIsCurrent &&
        !oldWidget.officeIsCurrent &&
        baseline == null) {
      unawaited(load());
    }
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> load({bool review = false}) async {
    if (!widget.officeIsCurrent) return;
    setState(() {
      loading = !review;
      busy = review;
      error = null;
    });
    try {
      final latest =
          await widget.repository.editData(widget.company, widget.id);
      if (!mounted) return;
      if (!latest.details.canEdit) {
        throw const ApiException(kind: ApiFailureKind.forbidden, message: '');
      }
      final previous = baseline;
      if (review && previous != null) {
        final accept = await ask(
          'نسخهٔ فعلی روی سرور',
          'نام: ${latest.details.entry.title}\n'
              'مسئول اصلی: ${latest.contact?.title ?? 'تعیین نشده'}\n'
              'وضعیت: ${latest.details.entry.active ? 'فعال' : 'غیرفعال'}\n\n'
              'تغییرات شما حفظ می‌شوند. پیش از ذخیره آن‌ها را دوباره بررسی کنید.',
          'بازبینی تغییرات',
        );
        if (!mounted) return;
        if (!accept) {
          setState(() => busy = false);
          return;
        }
      }
      setState(() {
        if (previous == null ||
            title.text.trim() == previous.details.entry.title.trim()) {
          title.text = latest.details.entry.title;
        }
        if (previous == null || contact?.id == previous.contact?.id) {
          contact = latest.contact;
        }
        if (previous == null || active == previous.details.entry.active) {
          active = latest.details.entry.active;
        }
        baseline = latest;
        conflict = false;
        busy = loading = false;
      });
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        busy = loading = false;
        error = failure;
      });
    }
  }

  Future<bool> ask(String heading, String message, String action) async =>
      await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                title: Text(heading),
                content: Text(message),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('ادامه ویرایش')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: Text(action)),
                ],
              )) ??
      false;

  void leave([SecretariatEditData? result]) {
    setState(() => canPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  Future<void> cancel() async {
    if (busy || canPop) return;
    if (!dirty) return leave();
    setState(() => busy = true);
    final discard = await ask(
        'انصراف از ویرایش؟', 'تغییرات ذخیره‌نشده از بین خواهند رفت.', 'انصراف');
    if (!mounted) return;
    if (discard) return leave();
    setState(() => busy = false);
  }

  Future<void> save() async {
    if (busy ||
        canPop ||
        conflict ||
        !dirty ||
        title.text.trim().isEmpty ||
        !widget.officeIsCurrent ||
        !(form.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    FocusScope.of(context).unfocus();
    if (baseline!.details.entry.active && !active) {
      final confirmed = await ask(
          'غیرفعال‌سازی دبیرخانه',
          'آیا از غیرفعال کردن این دبیرخانه اطمینان دارید؟ سوابق قبلی حفظ خواهند شد.',
          'تأیید تغییر');
      if (!mounted) return;
      if (!confirmed || !widget.officeIsCurrent) {
        setState(() => busy = false);
        return;
      }
    }
    setState(() => saving = true);
    try {
      final updated = await widget.repository.updateDetails(
          widget.company, widget.id,
          modified: baseline!.modified,
          title: title.text.trim(),
          contact: contact?.id,
          active: active);
      if (!mounted) return;
      if (widget.officeIsCurrent) {
        leave(updated);
      } else {
        setState(() => busy = saving = false);
      }
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        busy = saving = false;
        error = failure;
        conflict = failure is ApiException &&
            failure.code == 'SECRETARIAT_EDIT_CONFLICT';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final header = AsoudHeader(
        title: 'ویرایش مشخصات',
        subtitle: baseline?.details.officeName ?? widget.company,
        action: const AsoudIconBox(
            icon: Icons.edit_outlined, color: AsoudColors.primary));
    return PopScope<SecretariatEditData>(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(cancel());
      },
      child: Scaffold(
        backgroundColor: AsoudColors.background,
        appBar: PreferredSize(
            preferredSize: header.preferredSize,
            child: DecoratedBox(
                decoration: const BoxDecoration(
                    color: AsoudColors.surface,
                    border:
                        Border(bottom: BorderSide(color: AsoudColors.border))),
                child: header)),
        bottomNavigationBar: baseline == null || !widget.officeIsCurrent
            ? null
            : SafeArea(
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
                          Text(failureDetail(error),
                              style:
                                  const TextStyle(color: AsoudColors.danger)),
                        if (conflict)
                          TextButton(
                              onPressed: busy ? null : () => load(review: true),
                              child: const Text('دریافت نسخهٔ جدید')),
                        Row(children: [
                          Expanded(
                              child: OutlinedButton(
                                  onPressed: busy ? null : cancel,
                                  child: const Text('انصراف'))),
                          const SizedBox(width: 10),
                          Expanded(
                              flex: 2,
                              child: FilledButton.icon(
                                  onPressed: dirty &&
                                          title.text.trim().isNotEmpty &&
                                          !busy &&
                                          !conflict
                                      ? save
                                      : null,
                                  style: FilledButton.styleFrom(
                                      backgroundColor: AsoudColors.primary),
                                  icon: saving
                                      ? const SizedBox.square(
                                          dimension: 16,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                      : const Icon(Icons.check),
                                  label: const Text('ذخیره دبیرخانه'))),
                        ]),
                      ]),
                )),
        body: !widget.officeIsCurrent
            ? const ErrorState(
                failure:
                    'دفتر جاری تغییر کرده است. به فهرست دبیرخانه‌ها برگردید.')
            : loading
                ? const Center(child: CircularProgressIndicator())
                : baseline == null
                    ? ErrorState(
                        failure:
                            failureCanRetry(error) || failureIsForbidden(error)
                                ? error ?? failureMessage(null)
                                : failureDetail(error),
                        onRetry: failureCanRetry(error) ? load : null)
                    : Form(
                        key: form,
                        child: ListView(
                            padding: const EdgeInsets.all(14),
                            children: [
                              secretariatSection('مشخصات دبیرخانه',
                                  Icons.domain_outlined, AsoudColors.primary, [
                                AppTextField(
                                    label: 'دفتر کار جاری',
                                    initialValue: baseline!.details.officeName,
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
                                        fontSize: 14,
                                        color: AsoudColors.muted)),
                                const SizedBox(height: 8),
                                Semantics(
                                    label: 'نام دبیرخانه، الزامی',
                                    child: AppTextField(
                                        label: '',
                                        hint: 'نام دبیرخانه',
                                        controller: title,
                                        enabled: !busy,
                                        maxLength: 140,
                                        counterText: '',
                                        onChanged: (_) => setState(() {}),
                                        validator: (value) =>
                                            (value?.trim().isEmpty ?? true)
                                                ? 'نام دبیرخانه را وارد کنید.'
                                                : null)),
                                const SizedBox(height: 10),
                                AppTextField(
                                    label: 'کد دبیرخانه',
                                    initialValue: toPersianDigits(baseline!.details.entry.code),
                                    labelOutside: true,
                                    readOnly: true,
                                    ltr: true,
                                    prefixIcon: const Icon(Icons.tag),
                                    suffixIcon: const Icon(Icons.lock_outline)),
                                const SizedBox(height: 10),
                                if (!baseline!.contactEligible &&
                                    contact?.id == baseline!.contact?.id)
                                  const Padding(
                                      padding: EdgeInsets.only(bottom: 8),
                                      child: Text(
                                          'مسئول ثبت‌شده دیگر قابل انتخاب نیست. می‌توانید او را بدون تغییر نگه دارید یا مسئول را تغییر دهید.',
                                          style: TextStyle(
                                              color: AsoudColors.warning))),
                                SecretariatContactPicker(
                                    search: (query, {required start}) =>
                                        widget.repository.editPeople(
                                            widget.company, widget.id, query,
                                            start: start),
                                    contact: contact,
                                    enabled: !busy,
                                    onChanged: (choice) =>
                                        setState(() => contact = choice)),
                              ]),
                              secretariatSection('حوزه فعالیت دبیرخانه', Icons.account_tree_outlined,
                                  AsoudColors.success, [
                                Text(baseline!.details.entry.entireCompany ? 'کل دفتر کار' : 'پوشش انتخابی'),
                                if (!baseline!.details.entry.entireCompany)
                                  for (final unit in [
                                    ...baseline!.details.entry.units, ...baseline!.details.branches,
                                  ]) Text(unit),
                                if (widget.onCoverage != null)
                                  OutlinedButton.icon(
                                    onPressed: busy || dirty ? null : () async {
                                      await widget.onCoverage!();
                                      if (mounted && widget.officeIsCurrent) await load();
                                    },
                                    icon: const Icon(Icons.account_tree_outlined),
                                    label: const Text('ویرایش حوزه فعالیت'),
                                  ),
                                if (widget.onCoverage != null && dirty)
                                  const Text('پیش از ویرایش حوزه فعالیت، تغییرات مشخصات را ذخیره کنید.',
                                    style: TextStyle(color: AsoudColors.muted, fontSize: 11)),
                              ]),
                              secretariatSection(
                                  'وضعیت دبیرخانه',
                                  Icons.settings_outlined,
                                  AsoudColors.success, [
                                secretariatActiveCheckbox(active, busy ? null :
                                    (value) => setState(() => active = value)),
                                if (!active) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                          color: AsoudColors.warningSurface,
                                          borderRadius:
                                              BorderRadius.circular(10)),
                                      child: const Row(children: [
                                        Icon(Icons.warning_amber_rounded,
                                            color: AsoudColors.warning),
                                        SizedBox(width: 8),
                                        Expanded(
                                            child: Text(
                                                'با غیرفعال‌سازی، امکان شروع عملیات جدید در این دبیرخانه متوقف خواهد شد. اطلاعات و سوابق قبلی حذف نمی‌شوند.')),
                                      ])),
                                ],
                              ]),
                            ])),
      ),
    );
  }
}
