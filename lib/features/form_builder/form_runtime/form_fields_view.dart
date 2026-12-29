import 'package:flutter/material.dart';
import 'request_review_text.dart';

import '../../../core/utils/jalali_date.dart';

import '../form_repository.dart';
import 'field_inputs/choice_inputs.dart';
import 'field_inputs/date_time_inputs.dart';
import 'field_inputs/file_inputs.dart';
import 'field_inputs/link_inputs.dart';
import 'field_inputs/readonly_display_inputs.dart';
import 'field_inputs/text_number_inputs.dart';
import 'formula_engine.dart';
import 'record_links.dart';
import 'rules_engine.dart';
import 'section_colors.dart';
import 'schedule_field.dart';
import 'table_field.dart';
import 'traffic_entry_style.dart';

export 'field_inputs/choice_inputs.dart';
export 'field_inputs/date_time_inputs.dart';
export 'field_inputs/file_inputs.dart';
export 'field_inputs/link_inputs.dart';
export 'field_inputs/readonly_display_inputs.dart';
export 'field_inputs/text_number_inputs.dart';
export 'table_field.dart';

const formTypes = <String, String>{
  'Text': 'متن کوتاه',
  'LongText': 'متن بلند',
  'Integer': 'عدد صحیح',
  'Decimal': 'عدد اعشاری',
  'Money': 'مبلغ (ریال)',
  'Date': 'تاریخ',
  'Time': 'ساعت',
  'DateTime': 'تاریخ و ساعت',
  'Select': 'انتخاب تکی',
  'MultiSelect': 'چندانتخابی',
  'Checkbox': 'چک‌باکس',
  'Boolean': 'کلید دوحالته',
  'Link': 'اتصال به سیستم',
  'Table': 'جدول تکرارشونده',
  'Formula': 'محاسبه خودکار',
  'File': 'پیوست فایل',
  'Image': 'تصویر',
  'Signature': 'امضا',
  'Rating': 'امتیاز ۱ تا ۵',
  'Barcode': 'بارکد / شناسه',
  'Display': 'متن نمایشی',
  'Schedule': 'برنامه شیفت',
};

const formSources = <String, String>{
  'Employee': 'پرسنل',
  'Department': 'واحد سازمانی',
  'Account': 'حساب',
  'Customer': 'مشتریان',
  'Supplier': 'تأمین‌کنندگان',
  'Item': 'کالاها و خدمات',
  'Warehouse': 'انبارها',
  'Cost Center': 'مراکز هزینه',
  'Project': 'پروژه‌ها',
  'Attendance': 'رکورد حضور و غیاب',
  'Shift Type': 'نوع شیفت',
  'Leave Type': 'نوع مرخصی',
  'Training Event': 'دوره آموزشی',
  'Asset': 'دارایی تحویل‌شده به من',
};

const formOps = <String, String>{
  'eq': 'برابر با',
  'ne': 'نامساوی',
  'gt': 'بزرگ‌تر از',
  'lt': 'کوچک‌تر از',
  'ge': 'بزرگ‌تر یا مساوی',
  'le': 'کوچک‌تر یا مساوی',
  'contains': 'شامل متن یا گزینه',
  'empty': 'خالی است',
  'not_empty': 'پر است',
};

const formulaOps = <String, String>{
  'add': 'جمع ورودی‌ها (+)',
  'sub': 'تفریق ورودی‌ها (-)',
  'mul': 'ضرب ورودی‌ها (×)',
  'div': 'تقسیم ورودی‌ها (÷)',
  'sum': 'جمع کل ستون جدول (SUM)',
  'count': 'تعداد ردیف‌های جدول (COUNT)',
  'avg': 'میانگین ستون جدول (AVG)',
  'min': 'کمترین مقدار ستون (MIN)',
  'max': 'بیشترین مقدار ستون (MAX)',
};

const formLinkFilters = <String, Map<String, String>>{
  'Attendance': {
    'attendance_date': 'تاریخ حضور',
  },
  'Employee': {
    'department': 'واحد سازمانی',
  },
  'Item': {
    'item_group': 'گروه کالا',
  },
  'Warehouse': {'parent_warehouse': 'انبار والد'},
  'Customer': {'customer_group': 'گروه مشتری'},
  'Supplier': {'supplier_group': 'گروه تأمین‌کننده'},
  'Account': {'account_type': 'نوع حساب'},
  'Cost Center': {'parent_cost_center': 'مرکز هزینه والد'},
  'Project': {'status': 'وضعیت پروژه'},
  'Department': {'parent_department': 'واحد والد'},
};

class FormFieldsView extends StatelessWidget {
  const FormFieldsView({
    required this.schema,
    required this.values,
    required this.onChanged,
    required this.repository,
    this.formName,
    this.enabled = true,
    this.snapshot = false,
    this.designerReview = false,
    this.trafficEntry = false,
    this.salaryAdvance = false,
    this.employmentCertificate = false,
    this.shiftChange = false,
    this.settlement = false,
    this.training = false,
    this.equipment = false,
    this.periodKind,
    this.currency,
    this.attendanceNotice,
    super.key,
  });

  final FormMap schema, values;
  final ValueChanged<FormMap> onChanged;
  final FormRepository repository;
  final String? formName;
  final bool enabled;
  final bool snapshot;
  final bool designerReview;
  final bool trafficEntry;
  final bool salaryAdvance;
  final bool employmentCertificate;
  final bool shiftChange;
  final bool settlement;
  final bool training;
  final bool equipment;
  final String? periodKind;
  final String? currency;
  final Widget? attendanceNotice;
  bool get _compactEntry => trafficEntry || salaryAdvance || employmentCertificate || shiftChange ||
      settlement || training || equipment || periodKind != null;

  @override
  Widget build(BuildContext context) {
    final computed = snapshot ? values : evaluatedValues(schema, values);
    final sections = formMaps(schema['sections']);
    Widget review() => RequestReviewText(
      schema: schema, values: computed, repository: repository, designer: designerReview,
    );

    Widget sectionView(FormMap section) {
      if (equipment && section['id'] == 'reason' &&
          !formMaps(section['fields']).any((f) => formFlag(f, schema, computed, 'visible'))) {
        return const SizedBox.shrink();
      }
      final title = '${section['title'] ?? ''}'.trim();
      final hasNewPresentation = ['icon', 'color', 'background_color', 'description', 'collapsible']
          .any((key) => section.containsKey(key));
      if (!hasNewPresentation) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (title.isNotEmpty) ...[
              Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: const Color(0xFFEBF3FF), borderRadius: BorderRadius.circular(8)), child: Text(title, style: const TextStyle(color: Color(0xFF1876D2), fontWeight: FontWeight.bold, fontSize: 13))),
              const SizedBox(height: 12),
            ],
            _sectionFields(context, section, computed),
          ]),
        );
      }
      final description = '${section['description'] ?? ''}'.trim();
      final colors = sectionColors(section) ?? const SectionColors(Color(0xFFEBF3FF), Color(0xFF1876D2));
      final bg = colors.background;
      final accent = colors.accent;
      final icon = sectionIconForName('${section['icon'] ?? ''}');
      return Padding(
        padding: EdgeInsets.only(bottom: _compactEntry ? 8 : 16),
        child: StatefulBuilder(builder: (context, setSectionState) {
          var collapsed = section['collapsible'] == true && section['collapsed'] == true;
          return Material(
            type: MaterialType.transparency,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _compactEntry ? Colors.white : bg,
                borderRadius: BorderRadius.circular(_compactEntry ? 8 : 10),
                border: _compactEntry ? Border.all(color: trafficPanelBorder) : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (title.isNotEmpty) ...[
              InkWell(
                onTap: section['collapsible'] == true ? () => setSectionState(() {
                  section['collapsed'] = !collapsed;
                  collapsed = !collapsed;
                }) : null,
                child: Row(children: [
                  if (_compactEntry)
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: bg, borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(icon, color: accent, size: 16),
                    )
                  else Icon(icon, color: accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(title, style: TextStyle(color: accent, fontWeight: FontWeight.bold, fontSize: 13))),
                  if (section['collapsible'] == true) Icon(collapsed ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up, color: accent),
                ]),
              ),
              if (description.isNotEmpty && !(settlement && section['id'] == 'property_handover_status'))
                Padding(padding: const EdgeInsets.only(top: 4), child: Text(description, style: const TextStyle(fontSize: 12, color: Color(0xFF475569)))),
              const SizedBox(height: 12),
            ],
            if (!collapsed)
              if (_compactEntry)
                Material(
                  type: MaterialType.transparency,
                  child: _sectionFields(context, section, computed),
                )
              else
                _sectionFields(context, section, computed),
              ]),
            ),
          );
        }),
      );
    }

    if (schema['layout'] == 'tabs' && sections.length > 1) {
      return DefaultTabController(
        length: sections.length,
        child: Builder(
          builder: (context) {
            final tabs = DefaultTabController.of(context);
            return Column(
              children: [
                TabBar(
                  isScrollable: true,
                  tabs: [
                    for (final section in sections)
                      Tab(text: '${section['title']}'),
                  ],
                ),
                AnimatedBuilder(
                  animation: tabs,
                  builder: (context, child) =>
                      sectionView(sections[tabs.index]),
                ),
                if (RequestReviewText.exists(schema)) review(),
              ],
            );
          },
        ),
      );
    }
    return Column(children: [
      ...sections.map(sectionView),
      if (RequestReviewText.exists(schema)) review(),
    ]);
  }

  Widget _sectionFields(BuildContext context, FormMap section, FormMap computed) => LayoutBuilder(
    builder: (context, constraints) {
      final totalWidth = constraints.maxWidth;
      final spacing = _compactEntry ? 8.0 : 12.0;
      final halfWidth = (totalWidth - spacing) / 2;
      final visibleFields = formMaps(section['fields']).where((field) {
        if (!formFlag(field, schema, computed, 'visible')) return false;
        if (training && parseFetchFrom(field['fetch_from']) != null &&
            isEmptyValue(computed[field['key']])) {
          return false;
        }
        if ((employmentCertificate || shiftChange) && field['key'] == 'preview_notice' &&
            field['type'] == 'Display') {
          return false;
        }
        if (!salaryAdvance) return true;
        final key = '${field['key']}';
        return !(field['type'] == 'Formula' && key.startsWith('estimated_installment_')) &&
            !(field['type'] == 'Display' && const {'installment_estimate_notice', 'final_notice'}.contains(key));
      }).toList();
      return Wrap(spacing: spacing, runSpacing: _compactEntry ? 9 : 12, children: [
        for (final field in visibleFields) ...[
          SizedBox(width: (field['span'] as num?)?.toInt() == 1 &&
              !(salaryAdvance && field['key'] == 'installment_count') ? halfWidth : totalWidth,
              child: _withHelp(field, _input(context, field, computed))),
          if (field['key'] == 'attendance_date' && trafficEntry && attendanceNotice != null)
            SizedBox(width: totalWidth, child: Container(
              padding: const EdgeInsets.all(8), color: trafficPanelMuted,
              child: attendanceNotice,
            )),
        ],
        if (settlement && section['id'] == 'property_handover_status')
          SizedBox(width: totalWidth, child: _compactNote(
            '${section['description'] ?? 'این انتخاب فقط اظهار متقاضی است؛ وضعیت نهایی را واحد مسئول بررسی می‌کند.'}',
          )),
        if (training && section['id'] == 'schedule')
          SizedBox(width: totalWidth, child: _compactNote(
            'زمان و شیوهٔ برگزاری دورهٔ موجود طبق برنامهٔ همان دوره است. '
            'برای آموزش جدید، این اطلاعات فقط پیشنهاد هستند.',
          )),
        if (training && section['id'] == 'cost')
          SizedBox(width: totalWidth, child: _compactNote(
            'هزینهٔ اعلام‌شده صرفاً برآورد است و به معنی تأیید مالی، خرید دوره یا پرداخت نیست.',
            caution: true,
          )),
        if (equipment && section['id'] == 'reason' && visibleFields.isNotEmpty)
          SizedBox(width: totalWidth, child: _compactNote(
            'انتخاب کالا به معنی موجود بودن آن در انبار یا تأیید تحویل نیست.',
          )),
        if (equipment && section['id'] == 'schedule')
          SizedBox(width: totalWidth, child: _compactNote(
            'تاریخ پیشنهادی به معنای رزرو موجودی یا تعهد تحویل و عودت نیست.',
          )),
        if (employmentCertificate && section['id'] == 'delivery')
          Container(
            width: totalWidth,
            color: trafficPanelMuted,
            padding: const EdgeInsets.all(8),
            child: const Text(
              'نسخهٔ الکترونیکی پس از صدور و در صورت دسترسی از همین درخواست قابل دریافت است.',
              style: TextStyle(fontSize: 11, color: Color(0xFF475569)),
            ),
          ),
      ]);
    },
  );

  Widget _input(BuildContext context, FormMap f, FormMap computed) {
    if (f['template_body'] case final String template) {
      final result = renderRequestReview(schema, computed, template: template);
      return Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${f['label']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(result.text),
          ]),
        ),
      );
    }
    final key = '${f['key']}';
    final v = computed[key];
    final required = formFlag(f, schema, computed, 'required');
    final unit = (salaryAdvance && key == 'requested_amount') || (training && key == 'estimated_cost')
        ? salaryAdvanceCurrencyLabel(currency) : '';
    final title = settlement && key == 'applicant_joining_date'
        ? 'تاریخ شروع همکاری'
        : training && key == 'delivery_method' ? 'شیوهٔ برگزاری پیشنهادی'
        : shiftChange && key == 'change_date'
        ? 'تاریخ تغییر شیفت'
        : shiftChange && key == 'additional_notes'
            ? 'توضیحات تکمیلی (اختیاری)' : '${f['label']}';
    final label = (((employmentCertificate || settlement || training) && key == 'additional_notes') ||
        (equipment && key == 'general_notes') || (periodKind != null && key == 'notes')) && !required
        ? '' : '$title${unit.isEmpty ? '' : ' ($unit)'}${required ? ' *' : ''}';
    final editable = enabled && !formFlag(f, schema, computed, 'readonly');
    void set(dynamic value) =>
        onChanged(applyFieldChange(schema, computed, key, value));

    final fetched = parseFetchFrom(f['fetch_from']);
    if (fetched != null) {
      if (fetched.attribute == 'employee_number' && isEmptyValue(v)) {
        return _fetchedInput(f, 'ثبت نشده', label);
      }
      return _withAutomaticPlaceholder(f, v, _fetchedInput(f, v, label));
    }
    if (_compactEntry && formFlag(f, schema, computed, 'readonly') &&
        (const {'applicant_employee', 'applicant_department', 'applicant_position'}.contains(key) ||
            (settlement && const {'applicant_code', 'applicant_joining_date'}.contains(key)))) {
      return TrafficFieldLabel(label, child: Container(
        decoration: BoxDecoration(
          color: trafficPanelMuted, borderRadius: BorderRadius.circular(5),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Text(
          key == 'applicant_employee'
              ? 'دریافت خودکار از پرونده پرسنلی'
              : isEmptyValue(v)
                  ? f['default_source'] == 'employee_number' ? 'ثبت نشده' : 'دریافت خودکار'
                  : f['type'] == 'Date' ? formatJalaliIso('$v')
                  : settlement && key == 'applicant_code' ? toPersianDigits('$v') : '$v',
          style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
        ),
      ));
    }
    if (_compactEntry && f['type'] == 'Display' &&
        (key == 'approval_flow_notice' ||
          (employmentCertificate && key == 'workflow_notice') ||
          (settlement && key == 'review_steps_info') ||
          (training && key == 'review_flow_info') ||
          (equipment && key == 'review_flow_notice') ||
          (shiftChange && key == 'workflow_note'))) {
      const standard = 'مسیر بررسی از گردش کار تعریف‌شده تعیین می‌شود.';
      return TrafficApprovalGuide(
        salaryAdvance: salaryAdvance,
        employmentCertificate: employmentCertificate,
        shiftChange: shiftChange,
        settlement: settlement,
        training: training,
        equipment: equipment,
        periodKind: periodKind,
        policy: isEmptyValue(v) || v == standard
            ? (salaryAdvance
                ? 'مراحل واقعی از گردش‌کار تعیین می‌شوند؛ ثبت درخواست به معنی پرداخت نیست.'
                : (employmentCertificate || shiftChange)
                    ? 'مراحل قطعی از گردش‌کار موجود آسود دریافت می‌شوند.'
                    : null)
            : '$v',
      );
    }
    return _withNotEqual(f, computed, _typedInput(context, f, computed, v, required, label, editable, set));
  }

  Widget _withNotEqual(FormMap f, FormMap computed, Widget input) {
    if ('${f['not_equal'] ?? ''}'.isEmpty && '${f['time_after'] ?? ''}'.isEmpty) return input;
    bool visible(FormMap other) => formFlag(other, schema, computed, 'visible');
    return FormField<dynamic>(
      validator: (_) =>
          notEqualProblem(f, computed, schema: schema, otherVisible: visible) ??
          timeOrderProblem(f, computed, schema: schema, otherVisible: visible),
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          input,
          if (state.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                state.errorText!,
                style: TextStyle(color: Theme.of(state.context).colorScheme.error, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fetchedInput(FormMap f, dynamic value, String label) {
    final text = isEmptyValue(value)
        ? '—'
        : switch ('${f['type']}') {
            'Date' => formatJalaliIso('$value'),
            'Time' => toPersianDigits('$value'),
            'DateTime' => () {
                final d = DateTime.tryParse('$value');
                return d == null
                    ? '$value'
                    : '${formatJalaliIso('$value')} ${toPersianDigits('${d.hour}:${d.minute.toString().padLeft(2, '0')}')}';
              }(),
            _ => '$value',
          };
    return InputDecorator(
      decoration: InputDecoration(labelText: label, enabled: false),
      child: Text(text),
    );
  }

  Widget _typedInput(BuildContext context, FormMap f, FormMap computed, dynamic v, bool required, String label, bool editable, ValueChanged<dynamic> set) {
    final key = '${f['key']}';

    if (f['type'] == 'Schedule') {
      return ScheduleField(
        field: f,
        values: computed,
        repository: repository,
        formName: formName,
        compact: shiftChange,
      );
    }

    final readonlyWidget = buildReadonlyDisplayInput(
      f: f,
      value: v,
      values: computed,
      label: label,
      editable: editable,
    );
    if (readonlyWidget != null) {
      return _withAutomaticPlaceholder(f, v, readonlyWidget);
    }

    final choiceWidget = buildChoiceInput(
      context: context,
      f: (salaryAdvance && key == 'installment_count') || (training && key == 'training_goal')
          ? {...f, 'style': 'dropdown'} : f,
      value: v,
      label: label,
      required: required,
      onChanged: set,
      compact: _compactEntry,
      segmented: (employmentCertificate &&
          const {'certificate_language', 'include_compensation'}.contains(key)) ||
          (shiftChange && key == 'duration_mode') || (training && key == 'delivery_method') ||
          (equipment && key == 'equipment_request_type'),
    );
    if (choiceWidget != null) {
      return _withAutomaticPlaceholder(f, v, choiceWidget);
    }

    if (shiftChange && editable && key == 'requested_shifts' &&
        f['type'] == 'Table' && computed['duration_mode'] == 'single_day') {
      final columns = formMaps(f['columns']);
      final shift = columns.where((column) =>
        column['key'] == 'shift_type' && column['type'] == 'Link' &&
        column['source'] == 'Shift Type').firstOrNull;
      final rows = formMaps(v);
      if (columns.length == 2 && shift != null &&
          columns.any((column) => column['key'] == 'date' && column['type'] == 'Date') &&
          rows.length <= 1 && ((f['min_rows'] as num?) ?? 0) <= 1) {
        final day = '${computed['change_date'] ?? ''}';
        final selected = rows.where((row) => row['date'] == day).firstOrNull?['shift_type'];
        const label = 'شیفت جایگزین درخواستی *';
        return FormField<dynamic>(
          key: ValueKey('requested-shift-day:$day'),
          validator: (_) =>
              (required || ((f['min_rows'] as num?) ?? 0) > 0) && isEmptyValue(selected)
                  ? 'شیفت جایگزین را انتخاب کنید.' : null,
          builder: (state) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (day.isEmpty)
              TrafficFieldLabel(label, child: InputDecorator(
                decoration: trafficInputDecoration(),
                child: const Text('ابتدا تاریخ تغییر شیفت را انتخاب کنید.'),
              ))
            else buildLinkInput(
              context: context, f: shift, computed: computed, value: selected,
              label: label, repository: repository, formName: formName,
              compact: true, hint: 'انتخاب از شیفت‌های مجاز',
              onChanged: (value) {
                state.didChange(value);
                set([{'date': day, 'shift_type': value}]);
              },
            )!,
            if (state.hasError)
              Text(state.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        );
      }
    }

    final tableWidget = buildTableField(
      context: context,
      f: f,
      value: v,
      label: label,
      editable: editable,
      snapshot: snapshot,
      inlineColumn: equipment && const {'requested_equipment', 'returnable_equipment'}.contains(key)
          ? (column, row, change) {
              final required = column['required'] == true;
              return _withHelp(column, _typedInput(
                context, column, row, row[column['key']], required,
                '${column['label']}${required ? ' *' : ''}', column['readonly'] != true, change,
              ));
            }
          : null,
      repository: repository,
      formName: formName,
      onChanged: set,
    );
    if (tableWidget != null) {
      final minRows = (f['min_rows'] as num?)?.toInt() ?? 0;
      return _withAutomaticPlaceholder(f, v, FormField<dynamic>(
        validator: (_) {
          final count = formMaps(v).length;
          final needed = minRows > 0 ? minRows : (required ? 1 : 0);
          if (count < needed) {
            return 'حداقل ${toPersianDigits(needed)} ردیف لازم است.';
          }
          return uniqueColumnProblem(f, v);
        },
        builder: (state) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          tableWidget,
          if (state.hasError) Padding(padding: const EdgeInsets.only(top: 4), child: Text(state.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      ));
    }

    if (trafficEntry && editable && f['type'] == 'Time') {
      return TrafficTimeInput(
        key: ValueKey(key),
        label: key.startsWith('proposed_') ? 'ساعت صحیح مورد درخواست${required ? ' *' : ''}' : label,
        value: v,
        required: required,
        onChanged: set,
        nextDay: computed['${f['key']}__next_day'] == true,
        onNextDayChanged: f['next_day_allowed'] == true
            ? (selected) => onChanged({...computed, '${f['key']}__next_day': selected})
            : null,
      );
    }
    final dateTimeWidget = buildDateTimeInput(
      context: context,
      f: f,
      value: v,
      label: label,
      required: required,
      compact: _compactEntry,
      values: computed,
      onChanged: set,
      nextDay: computed['${f['key']}__next_day'] == true,
      onNextDayChanged: f['next_day_allowed'] == true
          ? (selected) => onChanged({...computed, '${f['key']}__next_day': selected})
          : null,
    );
    if (dateTimeWidget != null) {
      return _withAutomaticPlaceholder(f, v, dateTimeWidget);
    }

    final linkWidget = buildLinkInput(
      context: context,
      f: f,
      computed: computed,
      value: v,
      label: label,
      repository: repository,
      formName: formName,
      compact: shiftChange || (training && key == 'training_course') || equipment ||
          (periodKind == 'mission' && key == 'shift'),
      onChanged: set,
      onPicked: (name, extra) =>
          onChanged(applyFieldChange(schema, computed, key, name, extra: extra)),
    );
    if (linkWidget != null) {
      return _withAutomaticPlaceholder(f, v, linkWidget);
    }

    final fileWidget = buildFileInput(
      enabled: editable,
      compact: _compactEntry,
      context: context,
      f: f,
      value: v,
      label: label,
      repository: repository,
      formName: formName,
      onChanged: set,
    );
    if (fileWidget != null) {
      return _withAutomaticPlaceholder(f, v, fileWidget);
    }

    final input = buildTextNumberInput(
      f: ((salaryAdvance && const {'requested_amount', 'additional_notes'}.contains(key)) ||
              ((employmentCertificate || shiftChange) && key == 'additional_notes'))
          ? {
              ...f,
              'help': key == 'requested_amount'
                  ? 'مبلغ را وارد کنید'
                  : 'در صورت نیاز، توضیحات بیشتری بنویسید…',
            } : f,
      value: v,
      label: label,
      required: required,
      compact: _compactEntry,
      onChanged: set,
    )!;
    return _withAutomaticPlaceholder(f, v, input);
  }

  Widget _withHelp(FormMap field, Widget input) {
    final help = '${field['help'] ?? ''}'.trim();
    if (settlement && field['key'] == 'proposed_end_date') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        input, const SizedBox(height: 6),
        _compactNote(help.isEmpty
            ? 'این تاریخ پیشنهادی است و تا تأیید مرجع مجاز، تاریخ قطعی پایان همکاری نیست.'
            : help, caution: true),
      ]);
    }
    if (trafficEntry && field['type'] == 'Time') return input;
    if (help.isEmpty || ['Text', 'LongText', 'Integer', 'Decimal', 'Money', 'Rating'].contains(field['type'])) return input;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [input, const SizedBox(height: 4), Text(help, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)))]);
  }

  Widget _compactNote(String text, {bool caution = false}) => Container(
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: caution ? const Color(0xFFFFF5E5) : trafficPanelMuted,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(text, style: TextStyle(
      fontSize: 11,
      color: caution ? const Color(0xFF784A12) : const Color(0xFF475569),
    )),
  );

  Widget _withAutomaticPlaceholder(FormMap field, dynamic value, Widget input) {
    if (value != null || '${field['default_source'] ?? ''}'.trim().isEmpty) return input;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      input,
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(field['default_source'] == 'employee_number' ? 'ثبت نشده' : 'دریافت خودکار',
            style: const TextStyle(fontSize: 10, color: Color(0xFF64748B))),
      ),
    ]);
  }
}

IconData sectionIconForName(String icon) => switch (icon) {
  'person' || 'employee' => Icons.person_outline,
  'event' || 'calendar' || 'schedule' || 'clock' => Icons.event_outlined,
  'description' || 'document' || 'assignment' || 'assignment_turned_in' || 'fact_check' => Icons.description_outlined,
  'payments' || 'money' => Icons.payments_outlined,
  'school' || 'training' => Icons.school_outlined,
  'inventory' || 'inventory_2' || 'equipment' || 'box' => Icons.inventory_2_outlined,
  'swap_horiz' => Icons.swap_horiz,
  'notes' || 'edit_note' => Icons.notes_outlined,
  'wallet' => Icons.account_balance_wallet_outlined,
  'badge' => Icons.badge_outlined,
  'download' => Icons.download_outlined,
  'account_tree' => Icons.account_tree_outlined,
  'attach_file' => Icons.attach_file_outlined,
  'receipt' => Icons.receipt_long_outlined,
  _ => Icons.folder_outlined,
};
