import 'package:asoud_erp/features/office_setup/presentation/pages/person_policy_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('preview keeps zeros and explains the scope of changes', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PersonPolicyEditor(
            policy: const {
              'can_edit': true, 'revision': 'v1', 'prefix': 'HR-',
              'start': '007', 'width': 5,
            },
            save: (policy) async => policy,
          ),
        ),
      ),
    ));
    expect(find.text('HR-00007'), findsOneWidget);
    expect(find.textContaining('شماره‌های قبلی'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('width')), '۲');
    await tester.pump();
    expect(find.text('HR-007'), findsOneWidget);
  });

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
