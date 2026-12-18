import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_numbering_format.dart';
import '../data/secretariat_registers.dart';
import 'secretariat_form_widgets.dart';

class SecretariatNumberingPage extends StatefulWidget {
  const SecretariatNumberingPage(
      {required this.parent,
      required this.id,
      required this.repository,
      this.currentOffice,
      super.key});
  final RegisterSecretariat parent;
  final String id;
  final SecretariatNumberingRepository repository;
  final ValueListenable<String>? currentOffice;

  @override
  State<SecretariatNumberingPage> createState() =>
      _SecretariatNumberingPageState();
}

class _SecretariatNumberingPageState extends State<SecretariatNumberingPage> {
  final shared = TextEditingController(),
      mark = TextEditingController(),
      start = TextEditingController();
  RegisterNumbering? data, proposed;
  NumberingValues? uncertain;
  Object? error, loadError;
  String? sharedError, markError;
  String separator = '/';
  int width = 4, generation = 0;
  bool busy = false,
      submitting = false,
      confirming = false,
      allowPop = false,
      invalid = false,
      reviewRequired = false;
  NumberingDeviceDraft? deviceDraft;
  NumberingDeviceDraft get preparation =>
      (mark: mark.text, separator: separator, width: width, start: start.text);
  String get company => widget.parent.company;
  NumberingValues get draft => (
        shared: canonicalRegisterCode(shared.text),
        mark: canonicalRegisterCode(mark.text),
        separator: separator,
        width: width,
        start: parseNumberingStart(start.text) ?? 0,
      );
  bool get editable =>
      data?.canPrepare == true &&
      !busy &&
      !invalid &&
      uncertain == null;
  bool get dirty => data != null && draft != data!.values &&
      !(data!.year == null && deviceDraft == preparation);
  bool get valid =>
      data?.year != null &&
      validNumberingMark(draft.shared) &&
      validNumberingMark(draft.mark) &&
      draft.start > 0;
  bool get canSave =>
      editable &&
      data?.details.canEdit == true &&
      !reviewRequired &&
      valid &&
      sharedError == null &&
      markError == null &&
      (dirty || data?.saved == false);
  List<String> get previews =>
      valid ? numberingSamples(data!.year!, draft) : [];

  @override
  void initState() {
    super.initState();
    invalid =
        widget.currentOffice != null && widget.currentOffice!.value != company;
    widget.currentOffice?.addListener(officeChanged);
    if (!invalid) unawaited(load());
  }

  @override
  void dispose() {
    widget.currentOffice?.removeListener(officeChanged);
    shared.dispose();
    mark.dispose();
    start.dispose();
    super.dispose();
  }

  void officeChanged() {
    if (widget.currentOffice?.value == company) return;
    generation++;
    setState(() {
      invalid = true;
      data = null;
      proposed = null;
    });
  }

  void fill(RegisterNumbering result, {bool rebase = false}) {
    final prior = data;
    final input = draft;
    final value = result.values;
    final sameYear = result.year == prior?.year;
    shared.text =
        rebase && !result.sharedLocked && input.shared != prior?.values.shared
            ? input.shared
            : value.shared;
    mark.text =
        rebase && input.mark != prior?.values.mark ? input.mark : value.mark;
    separator = rebase && input.separator != prior?.values.separator
        ? input.separator
        : value.separator;
    width = rebase && input.width != prior?.values.width
        ? input.width
        : value.width;
    if (!rebase || !sameYear || input.start == prior?.values.start) {
      start.text = toPersianDigits(value.start);
    }
    data = result;
    proposed = null;
    sharedError = markError = null;
    reviewRequired = false;
  }

  Future<void> load({bool review = false}) async {
    if (busy || invalid) return;
    final ticket = ++generation;
    setState(() {
      busy = true;
      loadError = null;
    });
    try {
      final result = await widget.repository
          .numbering(company, widget.parent.id, widget.id);
      if (!mounted || invalid || ticket != generation) return;
      if (!review) {
        setState(() => fill(result));
        final repository = widget.repository;
        if (result.canPrepare && repository is SecretariatNumberingDraftRepository) {
          try {
            final stored = await (repository as SecretariatNumberingDraftRepository)
                .readNumberingDraft(company, widget.parent.id, widget.id);
            if (mounted && !invalid && ticket == generation && stored != null) {
              setState(() {
                deviceDraft = stored;
                if (result.year == null) applyPreparation(stored);
              });
            }
          } catch (_) {
            if (mounted && !invalid && ticket == generation) {
              setState(() => error = 'خواندن پیش‌نویس روی دستگاه ممکن نشد.');
            }
          }
        }
      } else if (uncertain == result.values &&
          result.saved &&
          result.year == data?.year) {
        leave(true);
      } else {
        setState(() {
          uncertain = null;
          if (result.details.revision == data?.details.revision &&
              result.year == data?.year &&
              result.details.canEdit == data?.details.canEdit) {
            reviewRequired = false;
            error =
                'تغییرات در سرور ثبت نشده‌اند؛ در صورت نیاز دوباره ذخیره کنید.';
          } else {
            proposed = result;
            error =
                'دادهٔ جدید را بررسی کنید؛ تغییرات شما هنوز ذخیره نشده‌اند.';
          }
        });
      }
    } catch (failure) {
      if (mounted && !invalid && ticket == generation) {
        setState(() {
          if (review) {
            error = failure;
          } else {
            loadError = failure;
          }
        });
      }
    } finally {
      if (mounted && !invalid && ticket == generation) {
        setState(() => busy = false);
      }
    }
  }

  void applyPreparation(NumberingDeviceDraft stored) {
    mark.text = stored.mark;
    separator = stored.separator;
    width = stored.width;
    // A proposed starting number without a period must never silently become
    // the migration start of the newly resolved official period.
    if (data?.year == null) start.text = stored.start;
    markError = null;
  }

  Future<void> savePreparation() async {
    final repository = widget.repository;
    if (!editable || data?.year != null ||
        repository is! SecretariatNumberingDraftRepository) {
      return;
    }
    final values = preparation;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await (repository as SecretariatNumberingDraftRepository)
          .storeNumberingDraft(company, widget.parent.id, widget.id, values);
      if (!mounted || invalid) return;
      setState(() => deviceDraft = values);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('پیش‌نویس روی این دستگاه ذخیره شد؛ شماره‌ای تخصیص نیافت.')));
    } catch (failure) {
      if (mounted && !invalid) setState(() => error = failure);
    } finally {
      if (mounted && !invalid) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String title, Widget content, String accept) async {
    if (confirming) return false;
    confirming = true;
    try {
      return await showDialog<bool>(
              context: context,
              builder: (dialog) => AlertDialog(
                    title: Text(title),
                    content: content,
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: const Text('ادامه ویرایش')),
                      FilledButton(
                          onPressed: () => Navigator.pop(dialog, true),
                          child: Text(accept)),
                    ],
                  )) ==
          true;
    } finally {
      confirming = false;
    }
  }

  void leave([bool saved = false]) {
    setState(() => allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(saved && !invalid);
    });
  }

  Future<void> cancel() async {
    if ((busy && !invalid) || confirming || allowPop) return;
    if ((dirty || uncertain != null) &&
        !await confirm(
            'انصراف از تغییرات؟',
            Text(uncertain == null
                ? 'تغییرات ذخیره‌نشده از بین خواهند رفت.'
                : 'نتیجهٔ آخرین درخواست نامشخص است؛ هنگام بازگشت تنظیمات را از سرور دریافت کنید.'),
            'انصراف')) {
      return;
    }
    if (mounted) leave();
  }

  Future<void> save() async {
    if (!canSave || confirming) return;
    final values = draft;
    final selected = data!;
    FocusScope.of(context).unfocus();
    if (!await confirm(
        'تأیید تنظیمات شماره‌گذاری',
        Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                  'دورهٔ ${toPersianDigits(selected.year!)} · شروع از ${toPersianDigits(values.start)}'),
              _Sample(numberingSamples(selected.year!, values).first,
                  values.separator),
              const Text(
                  'فقط تنظیمات ذخیره می‌شوند و هیچ شماره رسمی تخصیص داده نخواهد شد.'),
            ]),
        'تأیید')) {
      return;
    }
    if (!mounted || !canSave || data != selected || draft != values) return;
    setState(() {
      busy = true;
      submitting = true;
      error = null;
    });
    try {
      final result = await widget.repository.saveNumbering(
          company,
          widget.parent.id,
          widget.id,
          selected.year!,
          selected.details.revision,
          values);
      if (!mounted || invalid) return;
      if (!result.saved ||
          result.year != selected.year ||
          result.values != values) {
        throw const ApiException.protocol();
      }
      leave(true);
    } catch (failure) {
      if (!mounted || invalid) return;
      setState(() {
        error = failure;
        if (failure is ApiException &&
            failure.kind == ApiFailureKind.validation) {
          switch (failure.code) {
            case 'SECRETARIAT_NUMBERING_SHARED_TAKEN':
            case 'SECRETARIAT_NUMBERING_SHARED_INVALID':
              sharedError = failureDetail(failure);
            case 'SECRETARIAT_NUMBERING_REGISTER_TAKEN':
            case 'SECRETARIAT_NUMBERING_REGISTER_INVALID':
            case 'SECRETARIAT_NUMBERING_PATTERN_TAKEN':
              markError = failureDetail(failure);
            case 'SECRETARIAT_NUMBERING_SHARED_LOCKED':
            case 'SECRETARIAT_NUMBERING_CONFLICT':
            case 'SECRETARIAT_NUMBERING_YEAR_CHANGED':
            case 'SECRETARIAT_NUMBERING_TIMEZONE_REQUIRED':
              reviewRequired = true;
          }
        } else if (failure is ApiException &&
            {ApiFailureKind.forbidden, ApiFailureKind.unauthenticated}
                .contains(failure.kind)) {
          reviewRequired = true;
        } else {
          uncertain = values;
          reviewRequired = true;
        }
      });
    } finally {
      if (mounted && !invalid) {
        setState(() {
          busy = false;
          submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = data;
    final header = AsoudHeader(
        title: 'تنظیمات شماره‌گذاری',
        subtitle: result?.details.register.title ?? '',
        action:
            const AsoudIconBox(icon: Icons.tag, color: AsoudColors.warning));
    return PopScope<bool>(
        canPop: allowPop,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) unawaited(cancel());
        },
        child: Scaffold(
          backgroundColor: AsoudColors.background,
          appBar: PreferredSize(
              preferredSize: header.preferredSize,
              child: ColoredBox(color: Colors.white, child: header)),
          bottomNavigationBar: AsoudBottomActions(
              primaryLabel: submitting
                  ? 'در حال ذخیره…'
                  : busy
                      ? 'در حال دریافت…'
                      : 'ذخیره تنظیمات',
              onPrimary: canSave ? save : null,
              secondaryLabel: 'انصراف',
              onSecondary: busy && !invalid ? null : cancel),
          body: invalid
              ? const ErrorState(
                  failure:
                      'دفتر جاری تغییر کرده است. دوباره دفتر را انتخاب کنید.')
              : result == null
                  ? loadError != null
                      ? ErrorState(
                          failure: failureDetail(loadError),
                          onRetry: failureCanRetry(loadError) ? load : null)
                      : const Center(child: CircularProgressIndicator())
                  : form(result),
        ));
  }

  Widget form(RegisterNumbering result) {
    final row = result.details.register, owner = result.details.secretariat;
    final incoming = row.type == RegisterType.incoming;
    final example = previews;
    return ListView(padding: const EdgeInsets.all(14), children: [
      if (error != null)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
                uncertain != null
                    ? 'نتیجهٔ ذخیره نامشخص است. آخرین تنظیمات را از سرور بررسی کنید.'
                    : failureDetail(error),
                style: const TextStyle(color: AsoudColors.danger))),
      if (reviewRequired && proposed == null)
        OutlinedButton(
            onPressed: busy ? null : () => load(review: true),
            child: const Text('دریافت آخرین تنظیمات')),
      if (proposed case final next?)
        secretariatSection(
            'بازبینی اطلاعات سرور', Icons.sync, AsoudColors.warning, [
          Text(next.year == null
              ? 'دورهٔ معتبر در دسترس نیست.'
              : 'دورهٔ ${toPersianDigits(next.year!)} · علامت دفتر: ${next.values.mark.isEmpty ? '—' : next.values.mark}'),
          if (next.year != result.year)
            const Text('شمارهٔ شروع دورهٔ تازه به مقدار همان دوره بازمی‌گردد.'),
          OutlinedButton(
              onPressed: () => setState(() {
                    fill(next, rebase: true);
                    error = null;
                  }),
              child: const Text('پذیرش نسخه سرور برای بازبینی')),
        ]),
      secretariatSection(
          'اطلاعات دفتر ثبت',
          incoming ? Icons.mark_email_read_outlined : Icons.send_outlined,
          incoming ? AsoudColors.success : AsoudColors.primary, [
        Text(row.title, style: const TextStyle(fontWeight: FontWeight.w800)),
        Text(
            '${row.code} · ${row.type.label} · ${row.active ? 'فعال' : 'غیرفعال'}'),
        Text('دبیرخانه: ${owner.title}${owner.active ? '' : ' (غیرفعال)'}'),
        Text('دفتر کار: ${owner.office}'),
      ]),
      secretariatSection('دوره شماره‌گذاری', Icons.calendar_month_outlined,
          AsoudColors.primary, [
        Text(result.year == null
            ? 'منطقهٔ زمانی معتبر این دفتر مشخص نیست. تعریف منطقهٔ زمانی دفتر را از مدیر سامانه پیگیری کنید؛ تا آن زمان پیش‌نمایش و ذخیرهٔ رسمی انجام نمی‌شوند.'
            : 'تنظیمات دورهٔ ${toPersianDigits(result.year!)} · ${result.saved ? 'ذخیره‌شده' : 'هنوز ذخیره نشده'}'),
        const Text('سالانهٔ شمسی · آغاز: اول فروردین · مبنا: زمان ثبت رسمی'),
        const Text('دوره شماره‌گذاری مکاتبات مستقل از سال مالی سازمان است.'),
        if (result.year == null &&
            widget.repository is SecretariatNumberingDraftRepository &&
            result.canPrepare)
          OutlinedButton(
            onPressed: editable && deviceDraft != preparation ? savePreparation : null,
            child: const Text('ذخیره پیش‌نویس روی دستگاه'),
          ),
        if ((result.year, deviceDraft) case (int _, final stored?))
          OutlinedButton(
            onPressed: editable ? () => setState(() => applyPreparation(stored)) : null,
            child: const Text('بازخوانی الگوی پیش‌نویس (بدون شماره شروع)'),
          ),
      ]),
      secretariatSection('الگوی شماره رسمی', Icons.tag, AsoudColors.warning, [
        const Text('سال شمسی: چهاررقمی — خودکار'),
        const SizedBox(height: 8),
        _required('علامت اختصاری دبیرخانه'),
        AppTextField(
            key: const ValueKey('numbering-shared'),
            controller: shared,
            label: '',
            enabled: editable && result.year != null && !result.sharedLocked,
            readOnly: result.sharedLocked || result.year == null,
            suffixIcon:
                result.sharedLocked ? const Icon(Icons.lock_outline) : null,
            errorText: sharedError ??
                (draft.shared.isNotEmpty && !validNumberingMark(draft.shared)
                    ? 'علامت معتبر نیست.'
                    : null),
            onChanged: (_) => setState(() {
                  sharedError = markError = null;
                })),
        const Text('این علامت برای دفاتر ثبت این دبیرخانه مشترک است.',
            style: TextStyle(fontSize: 12)),
        const SizedBox(height: 10),
        _required('علامت اختصاری دفتر ثبت'),
        AppTextField(
            key: const ValueKey('numbering-mark'),
            controller: mark,
            label: '',
            enabled: editable,
            errorText: markError ??
                (draft.mark.isNotEmpty && !validNumberingMark(draft.mark)
                    ? 'علامت معتبر نیست.'
                    : null),
            onChanged: (_) => setState(() => markError = null)),
        if (result.saved)
          const Text(
              'تغییر نوع دفتر، علامت ذخیره‌شده را عوض نمی‌کند؛ تناسب علامت با نوع دفتر را بررسی کنید.',
              style: TextStyle(fontSize: 12)),
        _dropdown(
            'حداقل تعداد ارقام شمارنده',
            width,
            {for (var n = 3; n <= 6; n++) n: '${toPersianDigits(n)} رقم'},
            (value) => setState(() => width = value)),
        _dropdown(
            'جداکننده شماره',
            separator,
            {'/': 'اسلش /', '-': 'خط تیره -', '.': 'نقطه .'},
            (value) => setState(() => separator = value)),
        const SizedBox(height: 9),
        Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: AsoudColors.primary.withValues(alpha: .07),
                borderRadius: BorderRadius.circular(10)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('پیش‌نمایش شماره رسمی'),
                  if (result.year == null)
                    const Text('پس از تعیین منطقهٔ زمانی معتبر نمایش داده می‌شود.')
                  else if (example.isEmpty)
                    const Text('مقادیر الگو را اصلاح کنید.')
                  else
                    _Sample(example.first, separator),
                  const Text('صرفاً نمونه؛ بدون مصرف شماره',
                      style: TextStyle(fontSize: 12)),
                ])),
      ]),
      secretariatSection(
          'شماره شروع', Icons.format_list_numbered, const Color(0xFF137A83), [
        _required('اولین شماره دوره'),
        AppTextField(
            key: const ValueKey('numbering-start'),
            controller: start,
            label: '',
            enabled: editable,
            ltr: true,
            keyboardType: TextInputType.number,
            errorText: start.text.isNotEmpty && draft.start == 0
                ? 'عدد صحیح مثبت تا ۹۹۹۹۹۹۹۹۹ وارد کنید.'
                : null,
            onChanged: (_) => setState(() {})),
        const Text(
            'برای سازمان‌های جدید مقدار ۱ مناسب است. شمارهٔ شروع مهاجرت فقط برای همین دوره است.'),
        const SizedBox(height: 8),
        const Text('نمونه شماره‌های متوالی',
            style: TextStyle(fontWeight: FontWeight.w700)),
        for (final item in example) _Sample(item, separator),
      ]),
      secretariatSection('قواعد شماره‌گذاری', Icons.verified_user_outlined,
          AsoudColors.purple, [
        for (final line in const [
          'تخصیص شماره فقط هنگام ثبت قطعی',
          'عدم تخصیص شماره به پیش‌نویس',
          'عدم استفاده مجدد از شماره ابطال‌شده',
          'عدم تغییر شماره‌های رسمی قبلی',
          'آغاز دورهٔ جدید در اول فروردین'
        ])
          Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text('• $line')),
        const Text(
            'این موارد سیاست‌های آینده ثبت رسمی هستند و گزینهٔ قابل تغییر کاربر نیستند.'),
      ]),
    ]);
  }

  Widget _required(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text.rich(TextSpan(text: '$label ', children: const [
          TextSpan(text: '*', style: TextStyle(color: AsoudColors.danger)),
        ])),
      );

  Widget _dropdown<T>(String label, T value, Map<T, String> choices,
          ValueChanged<T> changed) =>
      Padding(
          padding: const EdgeInsets.only(top: 12),
          child: InputDecorator(
            decoration: InputDecoration(labelText: label),
            child: DropdownButtonHideUnderline(
                child: DropdownButton<T>(
              value: value,
              isExpanded: true,
              isDense: true,
              onChanged: editable
                  ? (choice) {
                      if (choice != null) changed(choice);
                    }
                  : null,
              items: [
                for (final item in choices.entries)
                  DropdownMenuItem(value: item.key, child: Text(item.value))
              ],
            )),
          ));
}

class _Sample extends StatelessWidget {
  const _Sample(this.value, this.separator);
  final String value, separator;
  @override
  Widget build(BuildContext context) {
    final display = toPersianDigits(value);
    return Semantics(
        label: display,
        excludeSemantics: true,
        child: Text(
          display
              .split(separator)
              .map((part) => '\u2068$part\u2069')
              .join(separator),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontWeight: FontWeight.w800, color: AsoudColors.primary),
        ));
  }
}
