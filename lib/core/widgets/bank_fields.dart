import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/bank_repository.dart';
import '../theme/asoud_colors.dart';
import '../utils/failure_message.dart';
import '../utils/jalali_date.dart' show toLatinDigits;
import 'app_fields.dart';

// The rules and messages of the server's bank_validation.py.
const ibanErrorMessage =
    'شماره شبا معتبر نیست؛ پس از IR باید ۲۴ رقم با رقم کنترل صحیح وارد شود.';
const cardErrorMessage = 'شماره کارت باید ۱۶ رقم و دارای رقم کنترل صحیح باشد.';
const accountErrorMessage =
    'شماره حساب فقط می‌تواند رقم و جداکننده‌های - . / داشته باشد (حداکثر ۳۴ نویسه).';
const accountLengthErrorMessage =
    'تعداد رقم‌های شماره حساب با قاعدهٔ ثبت‌شدهٔ بانک انتخابی سازگار نیست.';
const _maxAccount = 34;

/// Spaces, zero-width and direction marks that paste along with a number.
final _spacing = RegExp(r'[\s\u200b-\u200f\u202a-\u202e\u2066-\u2069]');

String _clean(String value) => toLatinDigits(value).replaceAll(_spacing, '');

String normalizeIban(String value) {
  final text = _clean(value).toUpperCase().replaceAll('-', '');
  return RegExp(r'^[0-9]{24}$').hasMatch(text) ? 'IR$text' : text;
}

String normalizeCard(String value) => _clean(value).replaceAll('-', '');

String normalizeAccount(String value) => _clean(value);

/// The 24 digits an [IbanField] controller holds, from a stored `IR…` value.
String ibanDigits(String stored) {
  final text = normalizeIban(stored);
  return text.startsWith('IR') ? text.substring(2) : text;
}

bool _validIban(String code) {
  if (!RegExp(r'^IR[0-9]{24}$').hasMatch(code)) return false;
  // ISO 13616: move the country and check digits, then I=18, R=27.
  final moved = '${code.substring(4)}1827${code.substring(2, 4)}';
  var rest = 0;
  for (final unit in moved.codeUnits) {
    rest = (rest * 10 + unit - 48) % 97;
  }
  return rest == 1;
}

/// The blocking error of a value; null for an empty one.
String? ibanError(String value) {
  final code = normalizeIban(value);
  return code.isEmpty || _validIban(code) ? null : ibanErrorMessage;
}

String? cardError(String value) {
  final code = normalizeCard(value);
  if (code.isEmpty) return null;
  if (!RegExp(r'^[0-9]{16}$').hasMatch(code) ||
      code.split('').toSet().length == 1) {
    return cardErrorMessage;
  }
  var total = 0;
  for (var i = 0; i < 16; i++) {
    final digit = int.parse(code[i]) * (i.isEven ? 2 : 1);
    total += digit > 9 ? digit - 9 : digit;
  }
  return total % 10 == 0 ? null : cardErrorMessage;
}

String? accountError(String value, {BankOption? bank}) {
  final code = normalizeAccount(value);
  if (code.isEmpty) return null;
  if (code.length > _maxAccount ||
      !RegExp(r'^[0-9]+(?:[-./][0-9]+)*$').hasMatch(code)) {
    return accountErrorMessage;
  }
  final lengths = bank?.accountLengths ?? const [];
  if (lengths.isNotEmpty &&
      !lengths.contains(code.replaceAll(RegExp('[^0-9]'), '').length)) {
    return accountLengthErrorMessage;
  }
  return null;
}

/// Warnings only: the reference codes are not officially confirmed.
List<BankWarning> bankMismatchWarnings({
  required List<BankOption> banks,
  required String bankName,
  String iban = '',
  String cardNumber = '',
}) {
  final byId = {for (final bank in banks) bank.id: bank};
  final bank = byId[bankName];
  if (bank == null) return const [];
  String root(String id) {
    final seen = <String>{};
    while (byId[id]?.mergedInto != null && seen.add(id)) {
      id = byId[id]!.mergedInto!;
    }
    return id;
  }

  final family = {
    for (final id in byId.keys)
      if (root(id) == root(bankName)) id,
  };
  final found = <BankWarning>[
    if (!bank.active)
      const BankWarning(
          field: 'bank_name',
          code: 'bank_inactive',
          message: 'بانک انتخاب‌شده ادغام شده یا فعال نیست.'),
  ];
  final sheba = normalizeIban(iban);
  final codes = {
    for (final id in family)
      if (byId[id]!.ibanCode.isNotEmpty) byId[id]!.ibanCode,
  };
  if (_validIban(sheba) &&
      codes.isNotEmpty &&
      !codes.contains(sheba.substring(4, 7))) {
    found.add(const BankWarning(
        field: 'iban',
        code: 'iban_bank_mismatch',
        message: 'کد بانک داخل شماره شبا با بانک انتخاب‌شده یکسان نیست.'));
  }
  final card = normalizeCard(cardNumber);
  // Longest prefix wins; an unknown prefix says nothing.
  final matches = [
    for (final option in banks)
      for (final prefix in option.cardBins)
        if (card.startsWith(prefix)) (length: prefix.length, id: option.id),
  ];
  if (matches.isNotEmpty) {
    final longest =
        matches.map((m) => m.length).reduce((a, b) => a > b ? a : b);
    if (!matches.any((m) => m.length == longest && family.contains(m.id))) {
      found.add(const BankWarning(
          field: 'card_number',
          code: 'card_bank_mismatch',
          message: 'پیش‌شمارهٔ کارت متعلق به بانک دیگری است.'));
    }
  }
  return found;
}

/// Normalises typed or pasted text. Input that would not fit is refused as a
/// whole, never cut: a shortened number looks like a different account.
class _NumberFormatter extends TextInputFormatter {
  _NumberFormatter(this.normalize, this.allowed, this.maxLength);
  final String Function(String) normalize;
  final RegExp allowed;
  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = normalize(newValue.text);
    if (text.length > maxLength || !allowed.hasMatch(text)) return oldValue;
    if (text == newValue.text) return newValue;
    return TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

class _BankNumberField extends StatelessWidget {
  const _BankNumberField({
    required this.controller,
    required this.label,
    required this.formatter,
    required this.validator,
    required this.enabled,
    this.required = false,
    this.hint,
    this.helperText,
    this.onChanged,
    this.prefix,
  });

  final TextEditingController controller;
  final String label;
  final TextInputFormatter formatter;
  final FormFieldValidator<String> validator;
  final bool enabled, required;
  final String? hint, helperText;
  final ValueChanged<String>? onChanged;
  final String? prefix;

  @override
  Widget build(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$label${required ? ' *' : ''}',
                style:
                    const TextStyle(fontSize: 13, color: AsoudColors.muted)),
            const SizedBox(height: 6),
            TextFormField(
              controller: controller,
              enabled: enabled,
              validator: validator,
              onChanged: onChanged,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              keyboardType: TextInputType.number,
              // No keyboard learning or autofill for account numbers.
              enableSuggestions: false,
              autocorrect: false,
              enableIMEPersonalizedLearning: false,
              inputFormatters: [formatter],
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              style: const TextStyle(fontSize: 12, letterSpacing: 0),
              decoration: AppFieldStyle.decoration(
                label: '',
                hint: hint,
                helperText: helperText,
                enabled: enabled,
              ).copyWith(
                helperMaxLines: 3,
                // Fixed, on the left of the digits inside the RTL form.
                suffixIcon: prefix == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(prefix!,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w800))),
                suffixIconConstraints:
                    const BoxConstraints(minWidth: 0, minHeight: 0),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
              ),
            ),
          ]);
}

/// The controller holds the 24 digits without `IR`.
class IbanField extends StatelessWidget {
  const IbanField({
    required this.controller,
    this.enabled = true,
    this.required = false,
    this.label = 'شماره شبا',
    this.helperText,
    this.validator,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final bool enabled, required;
  final String label;
  final String? helperText;

  /// Replaces the default check, e.g. to leave an untouched legacy value alone.
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    // Pages are RTL; the fixed prefix must still sit left of the digits.
    return Directionality(
      textDirection: TextDirection.rtl,
      child: _BankNumberField(
        controller: controller,
        label: label,
        enabled: enabled,
        required: required,
        helperText: helperText,
        hint: '۲۴ رقم',
        prefix: 'IR',
        onChanged: onChanged,
        formatter: _NumberFormatter((value) => ibanDigits(value),
            RegExp(r'^[0-9]*$'), 24),
        validator: validator ??
            (value) => (value ?? '').isEmpty
                ? (required ? 'این فیلد الزامی است.' : null)
                : ibanError('IR$value'),
      ),
    );
  }
}

class CardNumberField extends StatelessWidget {
  const CardNumberField({
    required this.controller,
    this.enabled = true,
    this.required = false,
    this.label = 'شماره کارت',
    this.helperText,
    this.validator,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final bool enabled, required;
  final String label;
  final String? helperText;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => _BankNumberField(
        controller: controller,
        label: label,
        enabled: enabled,
        required: required,
        helperText: helperText,
        hint: '۱۶ رقم',
        onChanged: onChanged,
        formatter:
            _NumberFormatter(normalizeCard, RegExp(r'^[0-9]*$'), 16),
        validator: validator ??
            (value) => (value ?? '').isEmpty && required
                ? 'این فیلد الزامی است.'
                : cardError(value ?? ''),
      );
}

class AccountNumberField extends StatelessWidget {
  const AccountNumberField({
    required this.controller,
    this.bank,
    this.enabled = true,
    this.required = false,
    this.label = 'شماره حساب',
    this.helperText,
    this.validator,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final BankOption? bank;
  final bool enabled, required;
  final String label;
  final String? helperText;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => _BankNumberField(
        controller: controller,
        label: label,
        enabled: enabled,
        required: required,
        helperText: helperText,
        onChanged: onChanged,
        formatter: _NumberFormatter(
            normalizeAccount, RegExp(r'^[0-9./-]*$'), _maxAccount),
        validator: validator ??
            (value) => (value ?? '').isEmpty && required
                ? 'این فیلد الزامی است.'
                : accountError(value ?? '', bank: bank),
      );
}

/// Searchable bank list from the server. The controller holds the bank id; a
/// stored value that is not in the list stays shown and unchanged.
class BankPickerField extends StatefulWidget {
  const BankPickerField({
    required this.controller,
    required this.load,
    this.enabled = true,
    this.label = 'بانک',
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final Future<List<BankOption>> Function() load;
  final bool enabled;
  final String label;
  final ValueChanged<String>? onChanged;

  @override
  State<BankPickerField> createState() => _BankPickerFieldState();
}

class _BankPickerFieldState extends State<BankPickerField> {
  List<BankOption>? _banks;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _load();
  }

  @override
  void didUpdateWidget(BankPickerField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final banks = await widget.load();
      if (mounted) setState(() => _banks = banks);
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    }
  }

  void _select(String id) {
    widget.controller.text = id;
    widget.onChanged?.call(id);
  }

  Future<void> _open() async {
    final picked = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => Directionality(
            textDirection: TextDirection.rtl,
            child: _BankSheet(
                banks: _banks!, current: widget.controller.text)));
    if (picked != null && mounted) _select(picked);
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.controller.text;
    final label = _banks
            ?.where((bank) => bank.id == value)
            .firstOrNull
            ?.label ??
        value;
    final loading = _banks == null && _error == null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.label,
          style: const TextStyle(fontSize: 13, color: AsoudColors.muted)),
      const SizedBox(height: 6),
      InkWell(
        onTap: widget.enabled && _banks != null ? _open : null,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: AppFieldStyle.decoration(
            label: '',
            enabled: widget.enabled,
            suffixIcon: value.isNotEmpty && widget.enabled
                ? IconButton(
                    tooltip: 'پاک کردن بانک',
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => _select(''))
                : const Icon(Icons.keyboard_arrow_down_rounded,
                    color: AsoudColors.muted),
          ),
          child: Text(
              value.isNotEmpty
                  ? label
                  : loading
                      ? 'در حال دریافت فهرست…'
                      : 'انتخاب کنید',
              style: TextStyle(
                  fontSize: 13,
                  color: value.isEmpty
                      ? AsoudColors.muted
                      : AsoudColors.text)),
        ),
      ),
      if (_error != null) ...[
        Text(_error!, style: AppFieldStyle.errorStyle),
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
                onPressed: _load,
                child: const Text('دریافت دوبارهٔ فهرست بانک‌ها'))),
      ],
    ]);
  }
}

class _BankSheet extends StatefulWidget {
  const _BankSheet({required this.banks, required this.current});
  final List<BankOption> banks;
  final String current;

  @override
  State<_BankSheet> createState() => _BankSheetState();
}

class _BankSheetState extends State<_BankSheet> {
  String query = '';

  static String _fold(String value) =>
      value.toLowerCase().replaceAll('ي', 'ی').replaceAll('ك', 'ک').trim();

  @override
  Widget build(BuildContext context) {
    final term = _fold(query);
    final rows = widget.banks
        .where((bank) => _fold(
                [bank.label, bank.nameEn, ...bank.formerNames].join(' '))
            .contains(term))
        .toList()
      ..sort((a, b) => a.active == b.active ? 0 : (a.active ? -1 : 1));
    return SafeArea(
        child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .7,
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                  onChanged: (value) => setState(() => query = value),
                  decoration: const InputDecoration(
                      hintText: 'جستجوی نام بانک',
                      prefixIcon: Icon(Icons.search)))),
          Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('بانکی با این نام پیدا نشد.'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final bank = rows[index];
                        final note = [
                          if (!bank.active) 'غیرفعال',
                          if (bank.mergedInto != null)
                            'ادغام‌شده در ${bank.mergedInto}',
                          if (bank.formerNames.isNotEmpty)
                            'نام پیشین: ${bank.formerNames.join('، ')}',
                        ].join(' · ');
                        return ListTile(
                          title: Text(bank.label),
                          subtitle: note.isEmpty ? null : Text(note),
                          selected: bank.id == widget.current,
                          onTap: () => Navigator.pop(context, bank.id),
                        );
                      })),
        ]),
      ),
    ));
  }
}
