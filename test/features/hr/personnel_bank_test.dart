import 'dart:async';

import 'package:asoud_erp/core/data/bank_repository.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/bank_fields.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Shapes copied from docs/api/personnel_bank.md in the backend repo; the numbers are synthetic.
const _melli = 'بانک ملی ایران';
const _iban = '470120000000000000000123';
final _banks = [
  {
    'id': 'بانک انصار',
    'label': 'بانک انصار',
    'key': 'ansar',
    'name_en': 'Ansar Bank',
    'iban_code': '063',
    'card_bins': ['627381'],
    'former_names': <String>[],
    'active': false,
    'merged_into': 'بانک سپه',
    'account_lengths': <int>[],
  },
  {
    'id': _melli,
    'label': _melli,
    'key': 'melli',
    'name_en': 'Bank Melli Iran',
    'iban_code': '017',
    'card_bins': ['603799', '170019'],
    'former_names': <String>[],
    'active': true,
    'merged_into': null,
    'account_lengths': <int>[],
  },
];

Map<String, dynamic> _stored({bool mismatch = false, String revision = 'r1'}) => {
      'profile_id': 'P-1',
      'state': 'ok',
      'masked': true,
      'can_edit': true,
      'can_reveal': true,
      'source': 'employee',
      'bank_name': _melli,
      'account_holder': 'نام آزمایشی',
      'iban': 'IR********************0123',
      'account_number': '***2345',
      'card_number': '************0006',
      'revision': revision,
      'party_mismatch': mismatch,
      'mismatch_fields': mismatch ? ['iban'] : <String>[],
      'warnings': [
        {
          'field': 'iban',
          'code': 'iban_bank_mismatch',
          'message': 'کد بانک داخل شماره شبا با بانک انتخاب‌شده یکسان نیست.'
        }
      ],
    };

const _empty = {
  'profile_id': 'P-1',
  'state': 'not_recorded',
  'masked': true,
  'can_edit': true,
  'can_reveal': true,
  'source': 'employee',
  'bank_name': '',
  'account_holder': '',
  'iban': '',
  'account_number': '',
  'card_number': '',
  'revision': 'r0',
  'party_mismatch': false,
  'mismatch_fields': <String>[],
  'warnings': <Map>[],
};

class _Client extends Fake implements FrappeApiClient {
  Object details = _stored();
  Object? saveFailure;
  Completer<void>? revealGate;
  final calls = <(String, Map<String, dynamic>)>[];

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    final action = method.split('.').last;
    calls.add((action, data ?? const {}));
    switch (action) {
      case 'list_banks':
        return _banks;
      case 'get_bank_details':
        if (details is ApiException) throw details;
        return details;
      case 'get_full_bank_details':
        await revealGate?.future;
        return {
          'profile_id': 'P-1',
          'masked': false,
          'source': 'employee',
          'bank_name': _melli,
          'account_holder': 'نام آزمایشی',
          'iban': 'IR$_iban',
          'account_number': '0012345',
          'card_number': '6037990000000006'
        };
      case 'save_bank_details':
        if (saveFailure case final failure?) throw failure;
        return _stored(revision: 'r2');
    }
    throw StateError(method);
  }

  Iterable<Map<String, dynamic>> get saves =>
      calls.where((c) => c.$1 == 'save_bank_details').map((c) => c.$2);
}

class _People extends Fake implements PersonnelRepository {
  _People(this.client);
  @override
  final _Client client;
}

Future<void> _open(WidgetTester tester, _Client client,
    {bool canEdit = true, double width = 390, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      theme: AsoudTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(textDirection: TextDirection.rtl, child: child!)),
      home: Builder(
          builder: (context) => TextButton(
              onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                      builder: (_) => PersonnelBankPage(
                          profileId: 'P-1',
                          canEdit: canEdit,
                          repository: _People(client)))),
              child: const Text('باز کردن')))));
  await tester.tap(find.text('باز کردن'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Finder _input(Type field) => find.descendant(
    of: find.byType(field), matching: find.byType(TextFormField));

String _text(WidgetTester tester, Type field) =>
    tester.widget<TextFormField>(_input(field)).controller!.text;

void main() {
  group('rules', () {
    test('structural checks follow the server', () {
      expect(ibanError(''), isNull);
      expect(ibanError('IR$_iban'), isNull);
      expect(ibanError(_iban), isNull);
      expect(ibanError('IR${_iban.substring(1)}4'), ibanErrorMessage);
      expect(ibanError('IR${_iban.substring(1)}'), ibanErrorMessage);
      expect(cardError('۶۰۳۷-۹۹۰۰ ۰۰۰۰ ۰۰۰۶'), isNull);
      expect(cardError('6037990000000007'), cardErrorMessage);
      expect(cardError('1111111111111111'), cardErrorMessage);
      expect(accountError('٠٠١٢-٣.٤/٥'), isNull);
      expect(accountError('12-'), accountErrorMessage);
      expect(accountError('1' * 35), accountErrorMessage);
      expect(normalizeAccount('۰۰۱۲'), '0012');
    });

    test('mismatches are warnings and an unknown prefix says nothing', () {
      final banks = _banks.map(BankOption.fromJson).toList();
      List<String> codes({String bank = _melli, String iban = '', String card = ''}) =>
          bankMismatchWarnings(
                  banks: banks, bankName: bank, iban: iban, cardNumber: card)
              .map((warning) => warning.code)
              .toList();
      expect(codes(card: '6037990000000006'), isEmpty);
      expect(codes(card: '9999990000000000'), isEmpty);
      expect(codes(card: '6273810000000000'), ['card_bank_mismatch']);
      expect(codes(iban: 'IR$_iban'), ['iban_bank_mismatch']);
      expect(codes(bank: 'بانک انصار'), ['bank_inactive']);
    });

    testWidgets('the IBAN box takes pasted and Persian text and never cuts it',
        (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: IbanField(controller: controller))));
      await tester.enterText(find.byType(TextFormField),
          'IR47 0120 0000 0000 0000 0001 23');
      expect(controller.text, _iban);
      await tester.enterText(find.byType(TextFormField), '${_iban}9');
      expect(controller.text, _iban, reason: 'too long is refused, not cut');
      await tester.enterText(find.byType(TextFormField), '۰۰۱۲');
      expect(controller.text, '0012');
      expect(find.text('IR'), findsOneWidget);
      expect(tester.widget<EditableText>(find.byType(EditableText)).keyboardType,
          TextInputType.number);
    });
  });

  testWidgets('not permitted, not recorded and a failure are three screens',
      (tester) async {
    final client = _Client()
      ..details = {
        'profile_id': 'P-1',
        'state': 'not_permitted',
        'masked': true,
        'can_edit': false,
        'can_reveal': false
      };
    await _open(tester, client);
    expect(find.textContaining('مجاز نیست'), findsOneWidget);
    expect(find.text('اطلاعات بانکی ثبت نشده است.'), findsNothing);
    expect(find.text('نمایش کامل'), findsNothing);
    expect(find.text('ویرایش اطلاعات بانکی'), findsNothing);
  });

  testWidgets('not recorded offers entry', (tester) async {
    await _open(tester, _Client()..details = _empty);
    expect(find.text('اطلاعات بانکی ثبت نشده است.'), findsOneWidget);
    expect(find.text('ثبت اطلاعات بانکی'), findsOneWidget);
    expect(find.text('نمایش کامل'), findsNothing);
  });

  testWidgets('a failed load shows its reason and retries', (tester) async {
    final client = _Client()
      ..details = const ApiException(
          kind: ApiFailureKind.network, message: 'offline');
    await _open(tester, client);
    expect(find.text('اطلاعات بانکی ثبت نشده است.'), findsNothing);
    client.details = _stored();
    await _tap(tester, 'تلاش دوباره');
    expect(find.text('IR********************0123'), findsOneWidget);
  });

  testWidgets('full numbers only on request and gone after leaving',
      (tester) async {
    final client = _Client()..details = _stored(mismatch: true);
    await _open(tester, client);
    expect(find.text('IR********************0123'), findsOneWidget);
    expect(find.text('IR$_iban'), findsNothing);
    expect(client.calls.map((c) => c.$1), isNot(contains('get_full_bank_details')));
    expect(find.textContaining('کپی نمی‌شود'), findsOneWidget);
    expect(find.text('کد بانک داخل شماره شبا با بانک انتخاب‌شده یکسان نیست.'),
        findsOneWidget);
    expect(find.textContaining('تأیید مالکیت'), findsNothing);

    await _tap(tester, 'نمایش کامل');
    expect(find.text('IR$_iban'), findsOneWidget);
    await _tap(tester, 'پنهان کردن');
    expect(find.text('IR$_iban'), findsNothing);
    await _tap(tester, 'نمایش کامل');
    await tester.tap(find.byTooltip('بازگشت'));
    await tester.pumpAndSettle();
    await _tap(tester, 'باز کردن');
    expect(find.text('IR$_iban'), findsNothing);
    expect(find.text('IR********************0123'), findsOneWidget);
  });

  testWidgets('a read-only file has no edit button', (tester) async {
    await _open(tester, _Client(), canEdit: false);
    expect(find.text('ویرایش اطلاعات بانکی'), findsNothing);
    expect(find.text('نمایش کامل'), findsOneWidget);
  });

  testWidgets('a normal bank response never renders a raw number even if marked masked',
      (tester) async {
    final client = _Client()..details = {..._stored(), 'iban': 'IR$_iban'};
    await _open(tester, client);
    expect(find.text('IR$_iban'), findsNothing);
    expect(find.text('****'), findsOneWidget);
    expect(find.text('نمایش کامل'), findsOneWidget);
  });

  testWidgets('an audited response arriving after backgrounding must be revealed again',
      (tester) async {
    final client = _Client()..revealGate = Completer<void>();
    await _open(tester, client);
    await tester.tap(find.text('نمایش کامل'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    client.revealGate!.complete();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('IR$_iban'), findsNothing);
    expect(find.text('IR********************0123'), findsOneWidget);
    await _tap(tester, 'نمایش کامل');
    expect(find.text('IR$_iban'), findsOneWidget);
    expect(client.calls.where((entry) => entry.$1 == 'get_full_bank_details'), hasLength(2));
  });

  testWidgets('saves only what changed, with the revision, and no masked value',
      (tester) async {
    final client = _Client();
    await _open(tester, client);
    await _tap(tester, 'ویرایش اطلاعات بانکی');
    expect(_text(tester, IbanField), '');
    expect(_text(tester, CardNumberField), '');
    for (final word in ['CVV', 'رمز', 'انقضا']) {
      expect(find.textContaining(word), findsNothing);
    }

    await _tap(tester, 'ذخیره');
    expect(find.text('تغییری برای ذخیره وجود ندارد.'), findsOneWidget);
    expect(client.saves, isEmpty);

    await tester.enterText(_input(AccountNumberField), '۰۰۹۹');
    await _tap(tester, 'پاک کردن شماره کارت');
    await _tap(tester, 'ذخیره');
    expect(client.saves.single, {
      'name': 'P-1',
      'revision': 'r1',
      'account_number': '0099',
      'card_number': '',
    });
    expect(find.text('اطلاعات بانکی ذخیره شد.'), findsOneWidget);
  });

  testWidgets('a wrong number blocks with the exact reason', (tester) async {
    final client = _Client();
    await _open(tester, client);
    await _tap(tester, 'ویرایش اطلاعات بانکی');
    await tester.enterText(_input(CardNumberField), '6037990000000007');
    await _tap(tester, 'ذخیره');
    expect(find.text(cardErrorMessage), findsOneWidget);
    expect(client.saves, isEmpty);
    expect(find.text('اطلاعات بانکی ذخیره شد.'), findsNothing);
  });

  testWidgets('a stale revision offers reload and keeps the typed number',
      (tester) async {
    const reason =
        'اطلاعات بانکی تغییر کرده است؛ پیش از ذخیره دوباره بارگذاری کنید.';
    final client = _Client()
      ..saveFailure = const ApiException(
          kind: ApiFailureKind.validation, message: reason, statusCode: 417);
    await _open(tester, client);
    await _tap(tester, 'ویرایش اطلاعات بانکی');
    await tester.enterText(_input(AccountNumberField), '0099');
    await _tap(tester, 'ذخیره');
    expect(find.text(reason), findsOneWidget);
    client
      ..details = _stored(revision: 'r9')
      ..saveFailure = null;
    await _tap(tester, 'بارگذاری دوباره');
    expect(_text(tester, AccountNumberField), '0099');
    await _tap(tester, 'ذخیره');
    expect(client.saves.last['revision'], 'r9');
  });

  testWidgets('a save without a server answer is not reported as saved',
      (tester) async {
    final client = _Client()
      ..saveFailure = const ApiException(
          kind: ApiFailureKind.network, message: 'offline');
    await _open(tester, client);
    await _tap(tester, 'ویرایش اطلاعات بانکی');
    await tester.enterText(_input(AccountNumberField), '0099');
    await _tap(tester, 'ذخیره');
    expect(find.textContaining('ذخیره تأیید نشد'), findsOneWidget);
    expect(find.text('اطلاعات بانکی ذخیره شد.'), findsNothing);
    expect(_text(tester, AccountNumberField), '0099');
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('fits $width px with large text', (tester) async {
      await _open(tester, _Client()..details = _stored(mismatch: true),
          width: width, scale: 1.3);
      await _tap(tester, 'نمایش کامل');
      await _tap(tester, 'ویرایش اطلاعات بانکی');
      await tester.tap(find.text('بانک').hitTestable().first,
          warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
