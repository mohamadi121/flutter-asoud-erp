import 'package:asoud_erp/features/office_setup/presentation/pages/person_policy_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('save scoped manual policy at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Map<String, dynamic>? sent;
      await tester.pumpWidget(MaterialApp(
          home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                  body: SingleChildScrollView(
                child: PersonPolicyEditor(
                    policy: const {
                      'allocation': 'automatic',
                      'can_edit': true,
                      'start': 'group_code',
                      'width': 'group_code',
                      'revision': 'v1'
                    },
                    save: (policy) async {
                      sent = policy;
                      return {...policy, 'revision': 'v2'};
                    }),
              )))));
      await tester.tap(find.text('تخصیص دستی'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('start')), '۰۰۷');
      await tester.tap(find.text('ذخیرهٔ سیاست'));
      await tester.pumpAndSettle();
      expect(sent?['allocation'], 'manual');
      expect(sent?['start'], '007');
      expect(tester.takeException(), isNull);
    });
  }
}
