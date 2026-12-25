import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/geo_repository.dart';
import '../theme/asoud_colors.dart';
import '../utils/failure_message.dart';
import '../utils/persian_format.dart';
import 'app_fields.dart';
import 'asoud_form.dart';

/// Province and city of an address. Stored values are the Persian names; free
/// text stays possible abroad, for old values and for cities not in the list.
/// Nothing is changed until the user does it.
class IranProvinceCityFields extends StatefulWidget {
  const IranProvinceCityFields(
      {required this.province,
      required this.city,
      required this.iran,
      required this.load,
      this.enabled = true,
      this.onChanged,
      super.key});
  final TextEditingController province, city;
  final bool iran;
  final Future<List<IranProvince>> Function() load;
  final bool enabled;
  final VoidCallback? onChanged;

  @override
  State<IranProvinceCityFields> createState() => _IranProvinceCityFieldsState();
}

class _IranProvinceCityFieldsState extends State<IranProvinceCityFields> {
  List<IranProvince>? _provinces;
  Object? _failure;
  bool _loading = false;

  // Once a field is a text field it stays one while being typed in.
  bool _typedProvince = false, _typedCity = false;

  @override
  void initState() {
    super.initState();
    widget.province.addListener(_refresh);
    widget.city.addListener(_refresh);
    if (widget.iran) _load();
  }

  @override
  void didUpdateWidget(covariant IranProvinceCityFields old) {
    super.didUpdateWidget(old);
    if (old.province != widget.province) {
      old.province.removeListener(_refresh);
      widget.province.addListener(_refresh);
    }
    if (old.city != widget.city) {
      old.city.removeListener(_refresh);
      widget.city.addListener(_refresh);
    }
    if (widget.iran && _provinces == null && !_loading && _failure == null) {
      _load();
    }
  }

  @override
  void dispose() {
    widget.province.removeListener(_refresh);
    widget.city.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    _loading = true;
    _failure = null;
    try {
      final result = await widget.load();
      if (mounted) setState(() => _provinces = result);
    } catch (error) {
      if (mounted) setState(() => _failure = error);
    } finally {
      _loading = false;
    }
  }

  IranProvince? get _selected => _provinces
      ?.where((row) => row.name == widget.province.text.trim())
      .firstOrNull;

  @override
  Widget build(BuildContext context) {
    final listed = widget.iran && (_provinces?.isNotEmpty ?? false);
    final waiting = widget.iran && _provinces == null && _failure == null;
    final province = widget.province.text.trim();
    final city = widget.city.text.trim();
    final selected = _selected;
    if (listed && province.isNotEmpty && selected == null) {
      _typedProvince = true;
    }
    if (listed &&
        city.isNotEmpty &&
        (selected == null || !selected.cities.contains(city))) {
      _typedCity = true;
    }
    return LayoutBuilder(builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final provinceField = waiting
          ? _waiting('استان', province)
          : listed && !_typedProvince
              ? _select('استان', province, 'انتخاب استان', _pickProvince)
              : _text(widget.province, 'استان',
                  pick: listed ? _pickProvince : null);
      final cityField = waiting
          ? _waiting('شهر', city)
          : listed && !_typedProvince && !_typedCity
              ? _select(
                  'شهر',
                  city,
                  selected == null ? 'ابتدا استان' : 'انتخاب شهر',
                  selected == null ? null : _pickCity)
              : _text(widget.city, 'شهر',
                  pick: listed && selected != null ? _pickCity : null);
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (constraints.maxWidth < 248 * scale) ...[
              provinceField,
              const SizedBox(height: 14),
              cityField,
            ] else
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: provinceField),
                const SizedBox(width: 12),
                Expanded(child: cityField),
              ]),
            if (widget.iran &&
                (_failure != null || (_provinces?.isEmpty ?? false))) ...[
              const SizedBox(height: 6),
              Text(
                  _failure == null
                      ? 'فهرست استان‌ها خالی است؛ می‌توانید دستی بنویسید.'
                      : 'فهرست استان و شهر دریافت نشد: ${failureDetail(_failure)}',
                  style: const TextStyle(
                      fontSize: 12, color: AsoudColors.danger)),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                    onPressed: () => setState(() {
                          _provinces = null;
                          _load();
                        }),
                    child: const Text('تلاش دوباره')),
              ),
            ],
          ]);
    });
  }

  Widget _waiting(String label, String value) => AppSelectField(
      label: label,
      labelOutside: true,
      inputMinHeight: AsoudFormStyle.uniformInputHeight,
      value: value,
      enabled: false,
      hint: 'در حال دریافت…');

  Widget _select(String label, String value, String hint,
          Future<void> Function()? pick) =>
      AppSelectField(
          label: label,
          labelOutside: true,
          inputMinHeight: AsoudFormStyle.uniformInputHeight,
          value: value,
          hint: hint,
          enabled: widget.enabled && pick != null,
          onPick: () async {
            await pick?.call();
            return null;
          });

  Widget _text(TextEditingController controller, String label,
          {Future<void> Function()? pick}) =>
      AppTextField(
          controller: controller,
          label: label,
          labelOutside: true,
          inputMinHeight: AsoudFormStyle.uniformInputHeight,
          enabled: widget.enabled,
          onChanged: (_) => widget.onChanged?.call(),
          suffixIcon: pick == null || !widget.enabled
              ? null
              : IconButton(
                  tooltip: 'انتخاب $label از فهرست',
                  onPressed: pick,
                  icon: const Icon(Icons.list_rounded)));

  Future<void> _pickProvince() async {
    final value = await _showSearchSheet(context,
        title: 'استان',
        current: widget.province.text,
        values: [for (final row in _provinces!) row.name]);
    if (value == null || !mounted) return;
    _typedProvince = false;
    widget.province.text = value;
    final cities = _selected?.cities ?? const <String>[];
    if (!cities.contains(widget.city.text.trim())) {
      widget.city.clear();
      _typedCity = false;
    }
    setState(() {});
    widget.onChanged?.call();
  }

  Future<void> _pickCity() async {
    final value = await _showSearchSheet(context,
        title: 'شهر',
        current: widget.city.text,
        values: _selected!.cities,
        allowTyped: true);
    if (value == null || !mounted) return;
    _typedCity = false;
    widget.city.text = value;
    setState(() {});
    widget.onChanged?.call();
  }
}

String _searchKey(String value) => value
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('آ', 'ا')
    .replaceAll(RegExp('[\u200c\\s]'), '');

/// Returns the picked name, '' to clear, or null when dismissed.
Future<String?> _showSearchSheet(BuildContext context,
    {required String title,
    required String current,
    required List<String> values,
    bool allowTyped = false}) {
  var query = '';
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: StatefulBuilder(builder: (context, update) {
        final key = _searchKey(query);
        final matches = [
          for (final value in values)
            if (_searchKey(value).contains(key)) value
        ];
        final typed = query.trim();
        final rows = <(String, String)>[
          if (current.isNotEmpty && key.isEmpty) ('', 'پاک‌کردن انتخاب'),
          for (final value in matches) (value, value),
          if (allowTyped &&
              typed.isNotEmpty &&
              !matches.any((value) => _searchKey(value) == key))
            (typed, 'استفاده از «$typed»'),
        ];
        return Padding(
          // The sheet must stay above the keyboard while searching.
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .6,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  decoration: InputDecoration(
                      labelText: 'جست‌وجوی $title',
                      prefixIcon: const Icon(Icons.search)),
                  onChanged: (value) => update(() => query = value),
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const Center(child: Text('موردی پیدا نشد.'))
                    : ListView.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, index) => ListTile(
                          title: Text(rows[index].$2),
                          trailing: rows[index].$1 == current &&
                                  current.isNotEmpty
                              ? const Icon(Icons.check_rounded,
                                  color: AsoudColors.primary)
                              : null,
                          onTap: () =>
                              Navigator.pop(context, rows[index].$1),
                        ),
                      ),
              ),
            ]),
          ),
        );
      }),
    ),
  );
}

/// The number typed in a coordinate field; null when it is empty or invalid.
double? coordinateValue(TextEditingController controller) =>
    double.tryParse(_latinDecimal(controller.text));

String _latinDecimal(String value) =>
    toLatinDigits(value).replaceAll('٫', '.').replaceAll('−', '-').trim();

/// Optional home location: both numbers or neither. Unset stays empty (null),
/// never 0.0.
class CoordinateFields extends StatefulWidget {
  const CoordinateFields(
      {required this.latitude,
      required this.longitude,
      this.enabled = true,
      this.onChanged,
      super.key});
  final TextEditingController latitude, longitude;
  final bool enabled;
  final VoidCallback? onChanged;

  @override
  State<CoordinateFields> createState() => _CoordinateFieldsState();
}

class _CoordinateFieldsState extends State<CoordinateFields> {
  @override
  void initState() {
    super.initState();
    widget.latitude.addListener(_refresh);
    widget.longitude.addListener(_refresh);
  }

  @override
  void didUpdateWidget(covariant CoordinateFields old) {
    super.didUpdateWidget(old);
    if (old.latitude != widget.latitude) {
      old.latitude.removeListener(_refresh);
      widget.latitude.addListener(_refresh);
    }
    if (old.longitude != widget.longitude) {
      old.longitude.removeListener(_refresh);
      widget.longitude.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.latitude.removeListener(_refresh);
    widget.longitude.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text(
            'موقعیت محل سکونت (اختیاری). این موقعیت برای حضور و غیاب استفاده نمی‌شود.',
            style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final latitude = _field(
              widget.latitude, widget.longitude, 'عرض جغرافیایی', 90);
          final longitude = _field(
              widget.longitude, widget.latitude, 'طول جغرافیایی', 180);
          if (constraints.maxWidth < 300 * scale) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [latitude, const SizedBox(height: 14), longitude]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: latitude),
            const SizedBox(width: 12),
            Expanded(child: longitude),
          ]);
        }),
        if (widget.enabled &&
            (widget.latitude.text.isNotEmpty ||
                widget.longitude.text.isNotEmpty))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
                onPressed: () {
                  widget.latitude.clear();
                  widget.longitude.clear();
                  widget.onChanged?.call();
                },
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('پاک کردن موقعیت')),
          ),
      ]);

  Widget _field(TextEditingController controller, TextEditingController other,
          String label, int limit) =>
      AppTextField(
        controller: controller,
        label: label,
        labelOutside: true,
        inputMinHeight: AsoudFormStyle.uniformInputHeight,
        enabled: widget.enabled,
        ltr: true,
        keyboardType: const TextInputType.numberWithOptions(
            decimal: true, signed: true),
        inputFormatters: [
          TextInputFormatter.withFunction((old, value) {
            final text = toLatinDigits(value.text)
                .replaceAll('٫', '.')
                .replaceAll('−', '-');
            return RegExp(r'^-?\d*\.?\d*$').hasMatch(text)
                ? value.copyWith(text: text, composing: TextRange.empty)
                : old;
          }),
        ],
        onChanged: (_) => widget.onChanged?.call(),
        validator: (_) {
          if (controller.text.trim().isEmpty) {
            return other.text.trim().isEmpty
                ? null
                : 'هر دو مختصات را وارد کنید.';
          }
          final number = coordinateValue(controller);
          return number == null || number.abs() > limit
              ? '$label معتبر نیست.'
              : null;
        },
      );
}
