import 'package:asoud_erp/core/data/geo_repository.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/iran_address_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

const _method = 'asoud_erp.api.v1.party.get_geo_options';

// Copied from docs/api/party.md in the backend repo (get_geo_options).
const _response = {
  'source': {'name': 'ahmadazizi/iran-cities v3.0'},
  'provinces': [
    {
      'name': 'آذربایجان شرقی',
      'cities': ['آبش احمد', 'آذرشهر', 'آقکند']
    },
    {
      'name': 'آذربایجان غربی',
      'cities': ['آواجیق', 'ارومیه', 'اشنویه']
    },
  ],
};

Future<List<IranProvince>> _load() async => const [
      IranProvince(name: 'تهران', cities: ['تهران', 'ورامین']),
      IranProvince(name: 'فارس', cities: ['شیراز', 'مرودشت']),
    ];

Future<void> _pump(WidgetTester tester, Widget child,
    {double width = 390, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AsoudTheme.light,
    builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: app!)),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('the list is read once per client and a failure is asked again',
      () async {
    final client = _Client();
    var calls = 0;
    when(() => client.callAsoudMethod(_method)).thenAnswer((_) async {
      if (++calls == 1) {
        throw const ApiException(
            kind: ApiFailureKind.network, message: 'offline');
      }
      return _response;
    });
    await expectLater(
        GeoRepository(client).provinces(), throwsA(isA<ApiException>()));
    final first = await GeoRepository(client).provinces();
    await GeoRepository(client).provinces();
    expect(calls, 2);
    expect(first.first.name, 'آذربایجان شرقی');
    expect(first.first.cities, contains('آذرشهر'));
    expect(FrappeClient.isReadOnlyMethod(_method), isTrue);
  });

  testWidgets('changing the province clears a city that is not in it',
      (tester) async {
    final province = TextEditingController(text: 'تهران');
    final city = TextEditingController(text: 'ورامین');
    await _pump(
        tester,
        IranProvinceCityFields(
            province: province, city: city, iran: true, load: _load));
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('تهران').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'فارس');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'فارس'));
    await tester.pumpAndSettle();
    expect(province.text, 'فارس');
    expect(city.text, isEmpty);
    await tester.tap(find.text('انتخاب شهر'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'ورامین'), findsNothing);
    await tester.tap(find.widgetWithText(ListTile, 'شیراز'));
    await tester.pumpAndSettle();
    expect(city.text, 'شیراز');
  });

  testWidgets('a city missing from the list can be typed', (tester) async {
    final province = TextEditingController(text: 'فارس');
    final city = TextEditingController();
    await _pump(
        tester,
        IranProvinceCityFields(
            province: province, city: city, iran: true, load: _load));
    await tester.tap(find.text('انتخاب شهر'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'شهر نو');
    await tester.pumpAndSettle();
    await tester.tap(find.text('استفاده از «شهر نو»'));
    await tester.pumpAndSettle();
    expect(city.text, 'شهر نو');
  });

  testWidgets('old values outside the list are kept and stay editable',
      (tester) async {
    final province = TextEditingController(text: 'Tehran');
    final city = TextEditingController(text: 'Rey');
    var changes = 0;
    await _pump(
        tester,
        IranProvinceCityFields(
            province: province,
            city: city,
            iran: true,
            load: _load,
            onChanged: () => changes++));
    expect(province.text, 'Tehran');
    expect(city.text, 'Rey');
    expect(changes, 0);
    expect(find.byType(TextField), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).first, 'Tehran 2');
    expect(province.text, 'Tehran 2');
    expect(city.text, 'Rey');
  });

  testWidgets('abroad both fields are free text and nothing is loaded',
      (tester) async {
    var loads = 0;
    await _pump(
        tester,
        IranProvinceCityFields(
            province: TextEditingController(),
            city: TextEditingController(),
            iran: false,
            load: () {
              loads++;
              return _load();
            }));
    expect(find.byType(TextField), findsNWidgets(2));
    expect(loads, 0);
  });

  testWidgets('a failed load shows the reason, a retry and free text',
      (tester) async {
    var fail = true;
    final province = TextEditingController();
    await _pump(
        tester,
        IranProvinceCityFields(
            province: province,
            city: TextEditingController(),
            iran: true,
            load: () async {
              if (fail) {
                throw const ApiException(
                    kind: ApiFailureKind.network, message: 'x');
              }
              return _load();
            }),
        width: 320,
        scale: 1.3);
    expect(find.textContaining('ارتباط با سرور برقرار نشد'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    fail = false;
    await tester.tap(find.text('تلاش دوباره'));
    await tester.pumpAndSettle();
    expect(find.text('انتخاب استان'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('coordinates are both or neither and can be cleared',
      (tester) async {
    final latitude = TextEditingController();
    final longitude = TextEditingController();
    final form = GlobalKey<FormState>();
    await _pump(
        tester,
        Form(
            key: form,
            child: CoordinateFields(
                latitude: latitude, longitude: longitude)),
        width: 320,
        scale: 1.3);
    expect(form.currentState!.validate(), isTrue);
    expect(coordinateValue(latitude), isNull);
    await tester.enterText(find.byType(TextField).first, '۳۵٫۷');
    expect(latitude.text, '35.7');
    expect(form.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('هر دو مختصات را وارد کنید.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '200');
    expect(form.currentState!.validate(), isFalse);
    await tester.enterText(find.byType(TextField).last, '51.4');
    expect(form.currentState!.validate(), isTrue);
    await tester.tap(find.text('پاک کردن موقعیت'));
    await tester.pumpAndSettle();
    expect(latitude.text, isEmpty);
    expect(longitude.text, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
