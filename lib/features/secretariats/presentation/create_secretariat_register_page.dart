import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_numbering_format.dart';
import '../data/secretariat_registers.dart';
import 'secretariat_form_widgets.dart';

final _codeAlphabet =
    RegExp(r'[A-Z0-9آابپتثجچحخدذرزژسشصضطظعغفقکگلمنوهیءأإؤئۀ-]+');
final _invisibleName =
    RegExp(r'[\p{Cc}\p{Cf}\p{Cs}\p{Zl}\p{Zp}]', unicode: true);
const _codeTaken =
    'این کد قبلاً در همین دبیرخانه استفاده شده است. لطفاً کد دیگری انتخاب کنید.';
const _officeChanged =
    'دفتر جاری تغییر کرده است. از «دفترهای من» دوباره دفتر را انتخاب کنید.';

String _trim(String value) => trimRegisterInput(value);
String _canonical(String value) => canonicalRegisterCode(value);

bool _validCode(String value) =>
    value.runes.length <= 140 &&
    value.replaceAll('-', '').isNotEmpty &&
    _codeAlphabet.matchAsPrefix(value)?.end == value.length;

bool _validName(String value) =>
    _trim(value.replaceAll('\u200c', '')).isNotEmpty &&
    value.runes.length <= 140 &&
    !_invisibleName.hasMatch(value.replaceAll('\u200c', ''));

class CreateSecretariatRegisterPage extends StatefulWidget {
  const CreateSecretariatRegisterPage({
    required this.header,
    required SecretariatRegisterCreateRepository this.repository,
    this.currentOffice,
    super.key,
  })  : editRepository = null,
        registerId = null;

  const CreateSecretariatRegisterPage.edit({
    required this.header,
    required SecretariatRegisterEditRepository this.editRepository,
    required String this.registerId,
    this.currentOffice,
    super.key,
  }) : repository = null;

  final RegisterSecretariat header;
  final SecretariatRegisterCreateRepository? repository;
  final SecretariatRegisterEditRepository? editRepository;
  final String? registerId;
  final ValueListenable<String>? currentOffice;

  @override
  State<CreateSecretariatRegisterPage> createState() =>
      _CreateSecretariatRegisterPageState();
}

class _CreateSecretariatRegisterPageState
    extends State<CreateSecretariatRegisterPage> {
  final name = TextEditingController(), code = TextEditingController();
  RegisterSecretariat? parent;
  RegisterType type = RegisterType.incoming;
  RegisterDraft? pending;
  RegisterDetails? baseline, review;
  RegisterValues? uncertain;
  bool conflict = false, checking = false, permissionLost = false;
  bool get isEdit => widget.editRepository != null;
  RegisterValues get entered => (
        title: _trim(name.text),
        code: _canonical(code.text),
        type: type,
        active: active,
      );
  RegisterValues stored(SecretariatRegister row) => (
        title: _trim(row.title),
        code: _canonical(row.code),
        type: row.type,
        active: row.active,
      );
  bool active = true, manual = false, loading = true, suggesting = false;
  bool saving = false,
      canPop = false,
      confirming = false,
      invalidOffice = false;
  int suggestionTicket = 0;
  Object? contextError, suggestionError, saveError;
  String? nameError, codeError;
  bool get validScope => !invalidOffice;
  bool get editable =>
      !saving && pending == null && uncertain == null && !permissionLost;
  bool get dirty => isEdit
      ? baseline != null && entered != stored(baseline!.register)
      : name.text.isNotEmpty ||
          manual ||
          !active ||
          type != RegisterType.incoming ||
          pending != null;
  bool get maySave =>
      parent != null &&
      validScope &&
      !saving &&
      (!isEdit ||
          (dirty &&
              !conflict &&
              uncertain == null &&
              !checking &&
              !permissionLost)) &&
      (pending != null ||
          (_validName(_trim(name.text)) &&
              _validCode(_canonical(code.text)) &&
              nameError == null &&
              codeError == null));

  @override
  void initState() {
    super.initState();
    widget.currentOffice?.addListener(officeChanged);
    invalidOffice = widget.currentOffice != null &&
        widget.currentOffice!.value != widget.header.company;
    if (validScope) unawaited(load());
  }

  @override
  void dispose() {
    widget.currentOffice?.removeListener(officeChanged);
    name.dispose();
    code.dispose();
    super.dispose();
  }

  void officeChanged() {
    // A switch away and back does not revive a form for an older context.
    if (widget.currentOffice?.value == widget.header.company) return;
    ++suggestionTicket;
    setState(() {
      invalidOffice = true;
      parent = null;
      saving = false;
    });
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      contextError = null;
    });
    try {
      if (isEdit) {
        final latest = await fetchEdit();
        if (!mounted || !validScope) return;
        if (!latest.canEdit) {
          throw const ApiException(
              kind: ApiFailureKind.forbidden, message: 'denied');
        }
        setState(() {
          baseline = latest;
          parent = latest.secretariat;
          name.text = latest.register.title;
          code.text = latest.register.code;
          type = latest.register.type;
          active = latest.register.active;
        });
        return;
      }
      final latest = await widget.repository!
          .registerCreateContext(widget.header.company, widget.header.id);
      if (!mounted || !validScope) return;
      if (latest.id != widget.header.id ||
          latest.company != widget.header.company) {
        throw const ApiException.protocol();
      }
      setState(() => parent = latest);
      unawaited(suggest());
    } catch (error) {
      if (mounted && validScope) setState(() => contextError = error);
    } finally {
      if (mounted && validScope) setState(() => loading = false);
    }
  }

  Future<RegisterDetails> fetchEdit() async {
    final result = await widget.editRepository!
        .register(widget.header.company, widget.header.id, widget.registerId!);
    if (result.secretariat.id != widget.header.id ||
        result.secretariat.company != widget.header.company ||
        result.register.id != widget.registerId ||
        result.revision.isEmpty) {
      throw const ApiException.protocol();
    }
    return result;
  }

  Future<void> suggest() async {
    final ticket = ++suggestionTicket;
    final requestedType = type;
    setState(() {
      suggesting = true;
      suggestionError = null;
      code.clear();
    });
    try {
      final candidate = await widget.repository!.suggestRegisterCode(
          widget.header.company, widget.header.id, requestedType);
      if (!mounted || !validScope || manual || ticket != suggestionTicket) {
        return;
      }
      if (!_validCode(candidate)) throw const ApiException.protocol();
      setState(() => code.text = candidate);
    } catch (error) {
      if (mounted && validScope && !manual && ticket == suggestionTicket) {
        setState(() => suggestionError = error);
      }
    } finally {
      if (mounted && validScope && ticket == suggestionTicket) {
        setState(() => suggesting = false);
      }
    }
  }

  void chooseType(RegisterType? selection) {
    if (!editable || selection == null || selection == type) return;
    setState(() {
      type = selection;
      if (!manual) codeError = null;
    });
    if (!isEdit && !manual) unawaited(suggest());
  }

  void leave([SecretariatRegister? result]) {
    setState(() => canPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(validScope ? result : null);
    });
  }

  Future<void> cancel() async {
    if (saving || confirming || canPop) return;
    if (!dirty) return leave();
    confirming = true;
    final discard = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
              title: Text(
                  isEdit ? 'انصراف از تغییرات؟' : 'انصراف از ایجاد دفتر ثبت؟'),
              content: Text(isEdit
                  ? (uncertain == null
                      ? 'تغییرات ذخیره‌نشده از بین خواهند رفت.'
                      : 'نتیجهٔ ذخیره هنوز مشخص نیست؛ پس از خروج، مشخصات دفتر را دوباره دریافت کنید.')
                  : pending == null
                      ? 'اطلاعات واردشده ذخیره نخواهند شد.'
                      : 'نتیجهٔ ذخیره هنوز مشخص نیست. اگر خارج شوید، قبل از ایجاد دوباره، فهرست دفاتر را بررسی کنید.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: Text(isEdit ? 'ادامه ویرایش' : 'بازگشت به فرم')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: Text(isEdit ? 'انصراف' : 'خروج از فرم')),
              ],
            ));
    confirming = false;
    if (mounted && discard == true) leave();
  }

  Future<void> save() async {
    if (!maySave || canPop) return;
    if (isEdit) return saveEdit();
    FocusScope.of(context).unfocus();
    final retrying = pending != null;
    final random = Random.secure();
    final draft = pending ??
        (
          title: _trim(name.text),
          code: _canonical(code.text),
          type: type,
          active: active,
          requestKey:
              List.generate(32, (_) => random.nextInt(16).toRadixString(16))
                  .join(),
        );
    setState(() {
      saving = true;
      pending = draft;
      saveError = null;
    });
    try {
      final result = await widget.repository!
          .createRegister(widget.header.company, widget.header.id, draft);
      if (mounted && validScope) leave(result);
    } catch (error) {
      if (!mounted || !validScope) return;
      setState(() {
        saving = false;
        saveError = error;
        if (error is ApiException) {
          final rejected = const {
            ApiFailureKind.validation,
            ApiFailureKind.conflict,
            ApiFailureKind.forbidden,
            ApiFailureKind.unauthenticated,
          }.contains(error.kind);
          // A later authorization refusal does not establish the outcome of
          // an earlier request whose response was lost.
          if ((!retrying && rejected) ||
              (error.code?.startsWith('SECRETARIAT_REGISTER_') ?? false)) {
            pending = null;
          }
          switch (error.code) {
            case 'SECRETARIAT_REGISTER_CODE_TAKEN':
              codeError = _codeTaken;
              saveError = null;
            case 'SECRETARIAT_REGISTER_CODE_INVALID':
              codeError = failureDetail(error);
              saveError = null;
            case 'SECRETARIAT_REGISTER_NAME_INVALID':
              nameError = failureDetail(error);
              saveError = null;
          }
        }
      });
    }
  }

  Future<void> saveEdit() async {
    if (confirming) return;
    if (baseline!.register.active && !active) {
      confirming = true;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('غیرفعال کردن دفتر ثبت'),
          content: const Text(
              'دفتر ثبت غیرفعال می‌شود و سوابق آن حفظ خواهند شد. آیا مطمئن هستید؟'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('ادامه ویرایش')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('تأیید')),
          ],
        ),
      );
      confirming = false;
      if (!mounted || proceed != true || !maySave) return;
    }
    FocusScope.of(context).unfocus();
    final changes = entered;
    setState(() {
      saving = true;
      saveError = null;
    });
    try {
      final result = await widget.editRepository!.updateRegister(
          widget.header.company,
          widget.header.id,
          widget.registerId!,
          baseline!.revision,
          changes);
      if (stored(result.register) != changes) {
        throw const ApiException.protocol();
      }
      if (mounted && validScope) leave(result.register);
    } catch (error) {
      if (!mounted || !validScope) return;
      setState(() {
        saving = false;
        saveError = error;
        if (error is ApiException) {
          switch (error.code) {
            case 'SECRETARIAT_REGISTER_CONFLICT':
              conflict = true;
            case 'SECRETARIAT_REGISTER_CODE_TAKEN':
            case 'SECRETARIAT_REGISTER_CODE_INVALID':
              codeError = failureDetail(error);
              saveError = null;
            case 'SECRETARIAT_REGISTER_NAME_INVALID':
              nameError = failureDetail(error);
              saveError = null;
          }
          permissionLost = error.kind == ApiFailureKind.forbidden ||
              error.kind == ApiFailureKind.unauthenticated;
          if (const {
            ApiFailureKind.validation,
            ApiFailureKind.conflict,
            ApiFailureKind.forbidden,
            ApiFailureKind.unauthenticated
          }.contains(error.kind)) {
            return;
          }
        }
        uncertain = changes;
      });
    }
  }

  Future<void> checkEdit() async {
    if (checking || !validScope) return;
    setState(() => checking = true);
    try {
      final latest = await fetchEdit();
      if (!mounted || !validScope) return;
      if (!latest.canEdit) {
        throw const ApiException(
            kind: ApiFailureKind.forbidden, message: 'denied');
      }
      if (uncertain == stored(latest.register) &&
          latest.revision != baseline!.revision) {
        leave(latest.register);
        return;
      }
      setState(() {
        uncertain = null;
        conflict = latest.revision != baseline!.revision;
        review = conflict ? latest : null;
        saveError = conflict
            ? 'نسخه جدید را بررسی کنید؛ تغییرات شما هنوز ذخیره نشده‌اند.'
            : 'تغییرات در سرور ثبت نشده‌اند. می‌توانید دوباره ذخیره کنید.';
      });
    } catch (error) {
      if (mounted && validScope) setState(() => saveError = error);
    } finally {
      if (mounted && validScope) setState(() => checking = false);
    }
  }

  void acceptReview() {
    final latest = review!;
    final original = stored(baseline!.register);
    final changes = entered;
    setState(() {
      if (changes.title == original.title) name.text = latest.register.title;
      if (changes.code == original.code) code.text = latest.register.code;
      if (changes.type == original.type) type = latest.register.type;
      if (changes.active == original.active) active = latest.register.active;
      parent = latest.secretariat;
      baseline = latest;
      review = null;
      conflict = false;
      saveError = null;
      codeError = nameError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final header = AsoudHeader(
      title: isEdit ? 'ویرایش دفتر ثبت' : 'ایجاد دفتر ثبت',
      subtitle: isEdit ? (parent?.title ?? '') : 'دفاتر ثبت و شماره‌گذاری',
      action: AsoudIconBox(
          icon: isEdit ? Icons.edit_outlined : Icons.library_add_outlined,
          color: AsoudColors.warning),
    );
    return PopScope<SecretariatRegister>(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(cancel());
      },
      child: Scaffold(
        backgroundColor: AsoudColors.background,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(94),
          child: DecoratedBox(
              decoration: BoxDecoration(
                  color: Colors.white,
                  border:
                      Border(bottom: BorderSide(color: AsoudColors.border))),
              child: header),
        ),
        bottomNavigationBar: _actions(),
        body: !validScope
            ? const ErrorState(failure: _officeChanged)
            : loading
                ? const Center(child: CircularProgressIndicator())
                : parent == null
                    ? ErrorState(
                        failure: failureDetail(contextError),
                        onRetry: failureCanRetry(contextError) ? load : null)
                    : _form(parent!),
      ),
    );
  }

  Widget _form(RegisterSecretariat data) => ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (review case final latest?)
            secretariatSection('نسخهٔ جدید روی سرور', Icons.compare_arrows,
                AsoudColors.warning, [
              Text('نام: ${latest.register.title}'),
              Text('کد: ${latest.register.code}'),
              Text('نوع: ${latest.register.type.label}'),
              Text(latest.register.active ? 'وضعیت: فعال' : 'وضعیت: غیرفعال'),
              const SizedBox(height: 8),
              const Text(
                  'فقط فیلدهایی که شما تغییر داده‌اید برای بازبینی حفظ می‌شوند.'),
              OutlinedButton(
                  onPressed: acceptReview,
                  child: const Text('پذیرش نسخه جدید برای بازبینی')),
            ]),
          secretariatSection(
              'اطلاعات دبیرخانه', Icons.domain_outlined, AsoudColors.primary, [
            _locked('دفتر کار جاری', data.office),
            const SizedBox(height: 10),
            _locked('دبیرخانه', data.title),
            const SizedBox(height: 10),
            if (isEdit) _locked('کد دبیرخانه', data.code),
            if (isEdit) const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 6, children: [
              if (!isEdit) Text('کد دبیرخانه: ${data.code}'),
              Text(data.active
                  ? 'وضعیت دبیرخانه: فعال'
                  : 'وضعیت دبیرخانه: غیرفعال'),
            ]),
            if (!data.active) ...[
              const SizedBox(height: 8),
              _Note(
                  isEdit
                      ? 'دبیرخانه مالک غیرفعال است.'
                      : 'دبیرخانه غیرفعال است. ایجاد دفتر صرفاً برای آماده‌سازی تنظیمات انجام می‌شود.',
                  warning: true),
            ],
          ]),
          secretariatSection('مشخصات دفتر ثبت', Icons.assignment_outlined,
              AsoudColors.purple, [
            _requiredLabel('نام دفتر ثبت'),
            AppTextField(
              key: const ValueKey('register-create-name'),
              controller: name,
              label: '',
              hint: 'مثلاً دفتر وارده مرکزی',
              enabled: editable,
              errorText: nameError,
              onChanged: (value) => setState(() => nameError = value.isEmpty ||
                      _validName(_trim(value))
                  ? null
                  : 'نام دفتر ثبت باید قابل‌نمایش و حداکثر ۱۴۰ نویسه باشد.'),
            ),
            const SizedBox(height: 12),
            _requiredLabel('نوع دفتر ثبت'),
            RadioGroup<RegisterType>(
              groupValue: type,
              onChanged: chooseType,
              child: Column(
                children: [
                  _typeOption(
                      RegisterType.incoming,
                      'دفتر وارده',
                      'ثبت رسمی مکاتبات دریافتی',
                      Icons.mark_email_read_outlined,
                      AsoudColors.success),
                  const SizedBox(height: 7),
                  _typeOption(
                      RegisterType.outgoing,
                      'دفتر صادره',
                      'ثبت رسمی مکاتبات ارسالی',
                      Icons.send_outlined,
                      AsoudColors.primary),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _requiredLabel('کد دفتر ثبت'),
            AppTextField(
              key: const ValueKey('register-create-code'),
              controller: code,
              label: '',
              hint: 'کد شناسایی دفتر',
              enabled: editable,
              ltr: true,
              errorText: codeError,
              helperText: suggesting
                  ? 'در حال دریافت پیشنهاد…'
                  : suggestionError != null
                      ? 'پیشنهاد دریافت نشد؛ کد را دستی وارد کنید.'
                      : null,
              onChanged: (value) {
                ++suggestionTicket;
                setState(() {
                  manual = true;
                  suggesting = false;
                  suggestionError = null;
                  codeError = value.isEmpty || _validCode(_canonical(value))
                      ? null
                      : 'از حروف فارسی یا لاتین، عدد و خط تیره استفاده کنید (حداکثر ۱۴۰ نویسه).';
                });
              },
            ),
            const SizedBox(height: 5),
            Text(
                isEdit
                    ? 'تغییر نوع دفتر، کد شناسایی را تغییر نمی‌دهد.'
                    : 'کد پیشنهادی قابل ویرایش است و شماره رسمی مکاتبات محسوب نمی‌شود.',
                style: const TextStyle(color: AsoudColors.muted, fontSize: 11)),
          ]),
          secretariatSection('وضعیت دفتر ثبت', Icons.power_settings_new,
              const Color(0xFF137A83), [
            AppSwitchTile(
                title: active ? 'دفتر ثبت فعال' : 'دفتر ثبت غیرفعال',
                subtitle: active
                    ? 'فعال از نظر تنظیمات اداری'
                    : 'خارج از چرخه عملیات جدید',
                value: active,
                enabled: editable,
                onChanged: (value) => setState(() => active = value)),
            const SizedBox(height: 8),
            _Note(isEdit
                ? 'تغییر وضعیت موجب حذف اطلاعات و سوابق دفتر ثبت نمی‌شود.'
                : 'فعال بودن دفتر به‌تنهایی به معنی آماده بودن شماره‌گذاری رسمی نیست.'),
          ]),
        ],
      );

  Widget _requiredLabel(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text.rich(
            TextSpan(text: '$title ', children: const [
              TextSpan(text: '*', style: TextStyle(color: AsoudColors.danger)),
            ]),
            style: const TextStyle(color: AsoudColors.muted, fontSize: 14)),
      );

  Widget _typeOption(RegisterType option, String title, String subtitle,
      IconData icon, Color color) {
    final selected = option == type;
    return Material(
      color:
          selected ? AsoudColors.primary.withValues(alpha: .07) : Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
              color: selected ? AsoudColors.primary : AsoudColors.border)),
      clipBehavior: Clip.antiAlias,
      child: RadioListTile<RegisterType>(
        key: ValueKey('register-create-type-${option.name}'),
        value: option,
        enabled: editable,
        selected: selected,
        controlAffinity: ListTileControlAffinity.trailing,
        contentPadding: const EdgeInsetsDirectional.only(start: 9, end: 4),
        secondary: AsoudIconBox(icon: icon, color: color, size: 31),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        subtitle: Text(subtitle,
            style: const TextStyle(color: AsoudColors.muted, fontSize: 11)),
      ),
    );
  }

  Widget _actions() => SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
        decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AsoudColors.border))),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (saveError != null && validScope) ...[
                _Note(
                    isEdit && uncertain != null
                        ? 'نتیجهٔ ذخیره مشخص نیست؛ ابتدا وضعیت ثبت‌شده را از سرور بررسی کنید.'
                        : pending != null
                            ? 'نتیجهٔ ذخیره هنوز مشخص نیست. برای پیگیری، «پیگیری ذخیره» را بزنید.\n${failureDetail(saveError)}'
                            : failureDetail(saveError),
                    warning: true),
                const SizedBox(height: 6),
              ],
              if (isEdit &&
                  validScope &&
                  (conflict || uncertain != null) &&
                  review == null)
                OutlinedButton(
                    onPressed: checking ? null : checkEdit,
                    child:
                        Text(checking ? 'در حال دریافت…' : 'بررسی آخرین نسخه')),
              Row(children: [
                Expanded(
                    child: OutlinedButton(
                        onPressed: saving ? null : cancel,
                        child: const Text('انصراف'))),
                const SizedBox(width: 10),
                Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: maySave ? save : null,
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (saving)
                              const SizedBox.square(
                                  dimension: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                            else
                              Icon(
                                  pending != null ? Icons.refresh : Icons.check,
                                  size: 18),
                            const SizedBox(width: 8),
                            Text(saving
                                ? 'در حال ذخیره'
                                : isEdit
                                    ? 'ذخیره تغییرات'
                                    : pending != null
                                        ? 'پیگیری ذخیره'
                                        : 'ذخیره'),
                          ]),
                    )),
              ]),
            ]),
      ));

  Widget _locked(String label, String value) => AppTextField(
      label: label,
      initialValue: value,
      readOnly: true,
      labelOutside: true,
      suffixIcon:
          const Icon(Icons.lock_outline, color: AsoudColors.muted, size: 18));
}

class _Note extends StatelessWidget {
  const _Note(this.message, {this.warning = false});
  final String message;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = warning ? AsoudColors.warning : AsoudColors.primary;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: color.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(9)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(warning ? Icons.warning_amber_rounded : Icons.info_outline,
            color: color, size: 16),
        const SizedBox(width: 6),
        Expanded(
            child: Text(message,
                style:
                    const TextStyle(color: AsoudColors.muted, fontSize: 12))),
      ]),
    );
  }
}
