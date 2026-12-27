import 'package:asoud_erp/features/form_builder/form_repository.dart';
import 'package:asoud_erp/features/form_builder/form_runtime/form_fields_view.dart';
import 'package:asoud_erp/features/form_builder/forms_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Forms extends Fake implements FormRepository {
  FormMap? draft;
  @override
  String get company => 'A';
  @override
  Future<FormMap?> entryDraft(String name) async => draft;
  @override
  Future<dynamic> call(String method, [FormMap data = const {}]) async => {};
}

void main() {
  for (final hasDraft in [false, true]) {
    testWidgets('attendance date prefill preserves existing draft: $hasDraft', (tester) async {
      final repository = _Forms();
      if (hasDraft) {
        repository.draft = {'revision': 'r1', 'values': {'work_date': '2026-03-20'},
          'subject': 'درخواست موجود', 'request_key': 'existing'};
      }
      await tester.pumpWidget(MaterialApp(home: FormEntryPage(
        repository: repository, periodKind: 'overtime', attendanceDate: '2026-03-21',
        record: {'name': 'request', 'revision': 'r1', 'schema': {
          'schema_version': 2, 'kind': 'Request', 'title': 'اضافه‌کار',
          'sections': [{'id': 'dates', 'fields': [
            {'key': 'work_date', 'type': 'Date', 'label': 'روز کار'},
            {'key': 'locked', 'type': 'Date', 'label': 'روز ثابت', 'readonly': true, 'execution_key': 'date'},
          ]}],
        }},
      )));
      await tester.pumpAndSettle();
      final fields = tester.widget<FormFieldsView>(find.byType(FormFieldsView));
      expect(fields.values['work_date'], hasDraft ? '2026-03-20' : '2026-03-21');
      expect(fields.values.containsKey('locked'), false);
      expect(tester.takeException(), isNull);
    });
  }
}
