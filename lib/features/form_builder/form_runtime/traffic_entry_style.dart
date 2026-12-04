import 'package:flutter/material.dart';

import '../../../core/utils/jalali_date.dart';

const trafficPanelBorder = Color(0xFFD8E2EF);
const trafficPanelMuted = Color(0xFFF2F6FB);

String shiftClockLabel(Object? value) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2}(?:\.\d+)?)?$')
      .firstMatch(toLatinDigits('${value ?? ''}'.trim()));
  if (match == null) return '';
  return toPersianDigits('${match[1]!.padLeft(2, '0')}:${match[2]}');
}

String salaryAdvanceCurrencyLabel(Object? currency) => switch (currency) {
      'IRR' => 'ریال',
      'IRT' => 'تومان',
      'USD' => 'دلار آمریکا',
      'EUR' => 'یورو',
      _ => '${currency ?? ''}'.trim(),
    };

InputDecoration trafficInputDecoration({
  String? hint,
  bool multiline = false,
}) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(multiline ? 6 : 24),
        borderSide: BorderSide(color: color),
      );
  return InputDecoration(
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: border(trafficPanelBorder),
    enabledBorder: border(trafficPanelBorder),
    focusedBorder: border(const Color(0xFF1976CC)),
  );
}

class TrafficFieldLabel extends StatelessWidget {
  const TrafficFieldLabel(this.label, {required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label.isNotEmpty) ...[
            Text(label, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
          ],
          child,
        ],
      );
}

class TrafficTimeInput extends StatefulWidget {
  const TrafficTimeInput({
    required this.label,
    required this.value,
    required this.required,
    required this.onChanged,
    required this.nextDay,
    this.onNextDayChanged,
    super.key,
  });

  final String label;
  final Object? value;
  final bool required, nextDay;
  final ValueChanged<String> onChanged;
  final ValueChanged<bool>? onNextDayChanged;

  @override
  State<TrafficTimeInput> createState() => _TrafficTimeInputState();
}

class _TrafficTimeInputState extends State<TrafficTimeInput> {
  int? hour, minute;

  @override
  void initState() {
    super.initState();
    _readValue();
  }

  @override
  void didUpdateWidget(covariant TrafficTimeInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _readValue();
  }

  void _readValue() {
    final parts = toLatinDigits('${widget.value ?? ''}').split(':');
    final h = parts.length >= 2 ? int.tryParse(parts[0]) : null;
    final m = parts.length >= 2 ? int.tryParse(parts[1]) : null;
    hour = h != null && h >= 0 && h < 24 ? h : null;
    minute = m != null && m >= 0 && m < 60 ? m : null;
  }

  @override
  Widget build(BuildContext context) {
    String part(int n) => n.toString().padLeft(2, '0');
    return FormField<String>(
      validator: (_) => widget.required && (hour == null || minute == null)
          ? 'انتخاب ساعت و دقیقه الزامی است.'
          : null,
      builder: (state) {
        void setTime(int? h, int? m) {
          setState(() {
            hour = h;
            minute = m;
          });
          if (h == null || m == null) return;
          final time = '${part(h)}:${part(m)}';
          state.didChange(time);
          widget.onChanged(time);
        }

        Widget selector(String name, int? selected, int count,
                ValueChanged<int> update) =>
            Expanded(
              child: InputDecorator(
                decoration: trafficInputDecoration(),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: selected,
                    isDense: true,
                    isExpanded: true,
                    hint: Text(name),
                    menuMaxHeight: 280,
                    items: [
                      for (var n = 0; n < count; n++)
                        DropdownMenuItem(value: n, child: Text(part(n))),
                    ],
                    onChanged: (n) {
                      if (n != null) update(n);
                    },
                  ),
                ),
              ),
            );

        return TrafficFieldLabel(widget.label,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  selector('ساعت', hour, 24, (n) => setTime(n, minute)),
                  const SizedBox(width: 8),
                  selector('دقیقه', minute, 60, (n) => setTime(hour, n)),
                ]),
                const SizedBox(height: 8),
                Container(
                  color: const Color(0xFFE7F1FF),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(children: [
                    const Expanded(
                        child: Text('ساعت پیشنهادی',
                            style: TextStyle(fontSize: 12))),
                    Text(
                        hour == null || minute == null
                            ? '—'
                            : '${part(hour!)}:${part(minute!)}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: Color(0xFF1669BA))),
                  ]),
                ),
                if (widget.nextDay || (hour != null && minute != null))
                  if (widget.onNextDayChanged != null)
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title:
                          const Text('روز بعد', style: TextStyle(fontSize: 12)),
                      value: widget.nextDay,
                      onChanged: widget.onNextDayChanged,
                    ),
                if (state.hasError)
                  Text(state.errorText!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
              ],
            ));
      },
    );
  }
}

class TrafficApprovalGuide extends StatelessWidget {
  const TrafficApprovalGuide(
      {this.policy,
      this.salaryAdvance = false,
      this.employmentCertificate = false,
      this.shiftChange = false,
      this.settlement = false,
      this.training = false,
      this.equipment = false,
      this.periodKind,
      super.key});

  final String? policy;
  final bool salaryAdvance;
  final bool employmentCertificate;
  final bool shiftChange;
  final bool settlement;
  final bool training;
  final bool equipment;
  final String? periodKind;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, label) in (periodKind != null
                  ? [
                      'ثبت درخواست توسط کارمند',
                      'بررسی مسئول مجاز طبق گردش‌کار',
                      periodKind == 'mission'
                          ? 'رسیدگی به وضعیت حضور و مأموریت'
                          : periodKind == 'leave'
                          ? 'ثبت نتیجهٔ مرخصی طبق گردش‌کار'
                          : 'بررسی کارکرد؛ ثبت درخواست به معنی پرداخت نیست',
                    ]
                  : equipment
                  ? const [
                      'ثبت درخواست کارمند',
                      'بررسی مسئول مجاز',
                      'بررسی موجودی یا دارایی',
                      'ثبت تحویل یا عودت واقعی',
                    ]
                  : training
                  ? const [
                      'ثبت درخواست آموزش',
                      'بررسی مسئول مجاز یا آموزش',
                      'بررسی بودجه، در صورت نیاز',
                      'هماهنگی ثبت‌نام و برگزاری',
                    ]
                  : settlement
                  ? const [
                      'ثبت درخواست و بررسی اولیه',
                      'بررسی وضعیت همکاری توسط منابع انسانی',
                      'استعلام از واحدهای مرتبط، طبق گردش‌کار',
                      'بررسی مالی و صدور سند نهایی، در صورت تکمیل رسیدگی',
                    ]
                  : salaryAdvance
                  ? const [
                      'ثبت درخواست توسط کارمند',
                      'بررسی مدیر یا مسئول مربوط',
                      'بررسی امور مالی، در صورت نیاز'
                    ]
                  : employmentCertificate
                      ? const [
                          'ثبت درخواست توسط کارمند',
                          'بررسی منابع انسانی یا مسئول مجاز',
                          'صدور و تحویل گواهی',
                        ]
                      : shiftChange
                          ? const [
                              'ثبت درخواست توسط کارمند',
                              'بررسی مسئول مجاز',
                              'اعمال تغییر در برنامهٔ شیفت، پس از رسیدگی',
                            ]
                          : const [
                              'ثبت درخواست توسط کارمند',
                              'بررسی مسئول مربوط',
                              'اصلاح رکورد تردد توسط مسئول مجاز، در صورت تأیید'
                            ])
              .indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Icon(index == 0 ? Icons.radio_button_checked : Icons.circle,
                    size: 12,
                    color: index == 0
                        ? const Color(0xFF1976CC)
                        : const Color(0xFF98AABD)),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(label, style: const TextStyle(fontSize: 12))),
              ]),
            ),
          Text(policy ?? 'مراحل واقعی تابع گردش‌کار و مجوزهای آسود هستند.',
              style: const TextStyle(fontSize: 11, color: Color(0xFF475569))),
        ],
      );
}
