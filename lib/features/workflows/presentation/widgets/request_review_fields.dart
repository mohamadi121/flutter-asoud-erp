import '../../../../core/utils/persian_format.dart';
import '../../../form_builder/form_runtime/request_review_dialog.dart';
import 'request_form_controller.dart';

({List<ReviewLine> rows, List<ReviewLine> notes}) requestReviewFields(
    RequestFormController form, Map<String, dynamic> entered) {
  final rows = <ReviewLine>[], notes = <ReviewLine>[];
  for (final field in form.fields) {
    final value = entered[field.key];
    if (value == null || value == '' || value is List && value.isEmpty ||
        field.type == 'Attachment') {
      continue;
    }
    final display = form.labelFor(field.key) ?? switch (field.type) {
      'Choice' => field.optionLabel('$value'),
      'Multi Choice' when value is List => value.map((v) => field.optionLabel('$v')).join('، '),
      'Date' => formatJalaliIso('$value'),
      'Time' => toPersianDigits('$value'),
      'Currency' => formatNumber(value),
      'Check' => value == true || value == 1 ? 'بله' : 'خیر',
      'Table' when value is List => value.whereType<Map>().map((row) =>
          row.values.where((v) => v != null && '$v'.isNotEmpty).join('، ')).join('\n'),
      _ => '$value',
    };
    (const {'Small Text', 'Text', 'Long Text'}.contains(field.type) &&
        (field.type != 'Text' || display.length > 100) ? notes : rows)
        .add((label: field.label, value: display));
  }
  return (rows: rows, notes: notes);
}
