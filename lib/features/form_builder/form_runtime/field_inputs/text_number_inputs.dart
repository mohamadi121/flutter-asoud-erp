import 'package:flutter/material.dart';

import '../../../../core/utils/jalali_date.dart';
import '../../form_repository.dart';
import '../rules_engine.dart';
import '../traffic_entry_style.dart';

Widget? buildTextNumberInput({
  required FormMap f,
  required dynamic value,
  required String label,
  required bool required,
  required ValueChanged<dynamic> onChanged,
  bool compact = false,
}) {
  final type = '${f['type']}';
  final key = '${f['key']}';
  final numeric = ['Integer', 'Decimal', 'Money', 'Rating'].contains(type);
  String normalizeNumber(String text) =>
      toLatinDigits(text).replaceAll('٬', '').replaceAll('٫', '.');

  String groupNumber(String text) {
    final raw = normalizeNumber(text);
    if (!RegExp(r'^[+-]?\d+(?:\.\d*)?$').hasMatch(raw)) return text;
    final parts = raw.split('.');
    final whole = parts.first.replaceAllMapped(
        RegExp(r'(\d)(?=(?:\d{3})+$)'), (match) => '${match.group(1)}٬');
    return parts.length == 1 ? whole : '$whole.${parts.last}';
  }

  final control = ControlledFormText(
    key: ValueKey(key),
    value: '${value ?? ''}',
    formatDisplay: numeric && f['thousands_separator'] == true ? groupNumber : null,
    decoration: compact ? trafficInputDecoration(
      hint: '${f['help'] ?? ''}',
      multiline: type == 'LongText',
    ) : InputDecoration(
      labelText: label,
      helperText: '${f['help'] ?? ''}',
    ),
    maxLines: type == 'LongText' ? 3 : 1,
    keyboardType: type == 'LongText' && compact ? TextInputType.multiline : numeric
        ? TextInputType.numberWithOptions(decimal: type != 'Integer', signed: true)
        : TextInputType.text,
    onChanged: (text) => onChanged(numeric ? normalizeNumber(text) : text),
    validator: (text) {
      if (required && (text ?? '').trim().isEmpty) {
        return 'تکمیل این فیلد الزامی است.';
      }
      if ((text ?? '').isEmpty) {
        return null;
      }
      if (numeric) {
        final normalized = normalizeNumber(text!);
        final n = double.tryParse(normalized);
        if (n == null ||
            !n.isFinite || n.abs() > 1e18 ||
            (type == 'Integer' && n != n.roundToDouble())) {
          return 'عدد معتبر وارد کنید.';
        }
        final precision = (f['precision'] as num?)?.toInt();
        if (precision != null && const ['Decimal', 'Money'].contains(type)) {
          final parts = normalized.toLowerCase().split('e');
          final fraction = parts.first.split('.');
          final decimals = fraction.length == 2 ? fraction.last.length : 0;
          final digits = fraction.join().replaceFirst(RegExp(r'0+$'), '');
          final trailing = fraction.join().length - digits.length;
          final exponent = parts.length == 2 ? int.tryParse(parts.last) ?? 0 : 0;
          if (n != 0 && decimals - trailing - exponent > precision) {
            return 'تعداد اعشار مجاز نیست.';
          }
        }
        if (f['min'] != null && n < formNumber(f['min'])) {
          return 'کمتر از حداقل مجاز است.';
        }
        if (f['max'] != null && n > formNumber(f['max'])) {
          return 'بیشتر از حداکثر مجاز است.';
        }
      }
      if (text!.length < ((f['min_length'] as num?)?.toInt() ?? 0) ||
          text.length > ((f['max_length'] as num?)?.toInt() ?? 5000)) {
        return 'طول متن مجاز نیست.';
      }
      if (f['format'] == 'email') {
        final parts = text.split('@');
        if (parts.length != 2 ||
            parts.first.isEmpty ||
            !parts.last.contains('.') ||
            parts.last.split('.').any((v) => v.isEmpty) ||
            RegExp(r'\s').hasMatch(text)) {
          return '${f['error_message'] ?? 'ایمیل معتبر وارد کنید.'}';
        }
      }
      if (f['format'] == 'mobile' &&
          !RegExp(r'^09[0-9]{9}$').hasMatch(toLatinDigits(text))) {
        return '${f['error_message'] ?? 'شماره همراه معتبر وارد کنید.'}';
      }
      return null;
    },
  );
  return compact ? TrafficFieldLabel(label, child: control) : control;
}

class ControlledFormText extends StatefulWidget {
  const ControlledFormText({
    required this.value,
    required this.decoration,
    required this.maxLines,
    required this.keyboardType,
    required this.onChanged,
    required this.validator,
    this.formatDisplay,
    super.key,
  });

  final String value;
  final InputDecoration decoration;
  final int maxLines;
  final TextInputType keyboardType;
  final ValueChanged<String> onChanged;
  final FormFieldValidator<String> validator;
  final String Function(String)? formatDisplay;

  @override
  State<ControlledFormText> createState() => _ControlledFormTextState();
}

class _ControlledFormTextState extends State<ControlledFormText> {
  late final controller = TextEditingController(text: _displayValue());
  final focus = FocusNode();

  String _displayValue() => focus.hasFocus
      ? widget.value : widget.formatDisplay?.call(widget.value) ?? widget.value;

  @override
  void initState() {
    super.initState();
    focus.addListener(_sync);
  }

  void _sync() {
    final value = _displayValue();
    if (controller.text != value) {
      controller.value = TextEditingValue(text: value,
          selection: TextSelection.collapsed(offset: value.length));
    }
  }

  @override
  void didUpdateWidget(covariant ControlledFormText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    focus.removeListener(_sync);
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        focusNode: focus,
        decoration: widget.decoration,
        maxLines: widget.maxLines,
        keyboardType: widget.keyboardType,
        onChanged: widget.onChanged,
        validator: widget.validator,
      );
}
