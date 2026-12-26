import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:asoud_erp/features/office_setup/data/models/office_model.dart';
import 'package:asoud_erp/features/office_setup/domain/repositories/office_repository.dart';
import 'package:asoud_erp/features/office_setup/presentation/cubit/offices_cubit.dart';
import 'package:asoud_erp/features/office_setup/presentation/pages/office_details_page.dart';
import 'package:asoud_erp/features/office_setup/presentation/pages/offices_page.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_local_record_store.dart';
import '../helpers/fake_office_repository.dart';

class _Client extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    if (method.endsWith('setup.list_offices')) {
      return {
        'offices': [
          {
            'company': _Personnel.company,
            'company_name': _Personnel.company,
            'branches': ['مرکز تهران', 'شمال تهران'],
          },
        ],
      };
    }
    if (method.endsWith('get_form_options')) {
      return {
        'personnel_registration': true,
        'gender': ['Female', 'Male'],
        'employment_type': ['Full-time'],
        'employment_type_labels': {'Full-time': 'تمام وقت'},
        'coding_policy': {'allow_override': true},
      };
    }
    return <String, dynamic>{};
  }
}

class _People extends Fake implements PartyRepository {
  @override
  Future<List<PartyProfile>> list(
          {String? company, PartyRole? role, String? search}) async =>
      const [];
}

class _Personnel extends PersonnelRepository {
  _Personnel() : super(_Client(), local: FakeLocalRecordStore());

  static const company = 'آسود گستر';
  static const profileId = 'PARTY-42';
  static const profile = <String, dynamic>{
    'id': profileId,
    'profile_id': profileId,
    'employee_id': 'HR-EMP-00042',
    'person_id': 'PI-0042',
    'employee_code': 'HR-EMP-00042',
    'personnel_number': '00042',
    'employee_number': '0042',
    'shared_person_code': '0042',
    'company_id': company,
    'office_label': company,
    'organization_label': 'گروه آسود',
    'display_name': 'سارا رضایی',
    'first_name': 'سارا',
    'last_name': 'رضایی',
    'department': 'واحد منابع انسانی',
    'job_title': 'کارشناس منابع انسانی',
    'position_label': 'سرپرست گروه جذب',
    'branch': 'مرکز تهران',
    'branch_label': 'مرکز تهران',
    'date_of_joining': '2024-04-21',
    'birth_date': '1995-05-04',
    'employee_gender': 'Female',
    'mobile': '09120000000',
    'city': 'تهران',
    'employment_type': 'تمام وقت',
  };

  @override
  Future<Map<String, dynamic>> list(String company) async => {
        'can_edit': true,
        'rows': [
          profile,
          {
            ...profile,
            'id': 'PARTY-43',
            'profile_id': 'PARTY-43',
            'employee_id': 'HR-EMP-00043',
            'person_id': 'PI-0043',
            'employee_code': 'HR-EMP-00043',
            'employee_number': '0043',
            'shared_person_code': '0043',
            'display_name': 'علی احمدی',
            'personnel_number': '00043'
          },
        ],
      };

  @override
  Future<Map<String, dynamic>> detail(String id) async =>
      {'profile': profile, 'can_edit': true, 'revision': 'v1', 'records': []};

  @override
  Future<Map<String, dynamic>> profileOptions(String id) async => {};
}

void main() {
  final output = Platform.environment['ASOUD_SCREENSHOT_DIR'];
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  final group = OfficeModel.fromSetup({
    'company': 'گروه آسود',
    'office_type': 'Legal',
    'is_group': true,
    'fiscal_year': '1405',
  });
  final office = OfficeModel.fromSetup({
    'company': _Personnel.company,
    'owner_full_name': 'مدیریت منابع انسانی',
    'office_type': 'Legal',
    'fiscal_year': '1405',
    'province': 'Tehran',
    'parent_company': group.name,
    'branches': ['مرکز تهران', 'شمال تهران'],
    'coding_policy': {
      'source': 'floating_detail',
      'scope': 'site',
      'allocation': 'automatic',
      'start': '5',
      'width': 5,
      'prefix': 'HR-',
      'suffix': '',
      'allow_override': true,
      'manual_role': 'System Manager',
      'personnel_default': 'shared',
      'revision': 'v1',
      'can_edit': true,
    },
  });
  final personnel = _Personnel();
  final pages = <String, Widget Function()>{
    'personnel-list': () =>
        PersonnelPage(company: _Personnel.company, repository: personnel),
    'personnel-create': () =>
        PersonnelCreatePage(company: _Personnel.company, repository: personnel),
    'personnel-file': () =>
        PersonnelDetailPage(id: _Personnel.profileId, repository: personnel),
    'personnel-sections': () =>
        PersonnelDetailPage(id: _Personnel.profileId, repository: personnel),
    'offices': () => OfficesPage(
        initialState: OfficesState(
            status: OfficesStatus.success, offices: [group, office])),
    'office-policy': () => OfficeDetailsPage(office: office),
  };

  for (final entry in pages.entries) {
    testWidgets('capture ${entry.key} at 390 px RTL', (tester) async {
      final boundary = GlobalKey();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previousErrorHandler = FlutterError.onError;
      final baseline = Platform.environment['ASOUD_SCREENSHOT_BASELINE'] == '1';
      if (baseline && entry.key == 'office-policy') {
        FlutterError.onError = (details) {
          if (!details.exceptionAsString().startsWith(
              'ListTile background color or ink splashes may be invisible.')) {
            previousErrorHandler?.call(details);
          }
        };
      }
      try {
        await tester.pumpWidget(MultiRepositoryProvider(
          providers: [
            RepositoryProvider<OfficeRepository>.value(
                value: FakeOfficeRepository(offices: [group, office])),
            RepositoryProvider<PartyRepository>.value(value: _People()),
          ],
          child: MaterialApp(
            theme: AsoudTheme.light,
            builder: (_, child) => RepaintBoundary(
                key: boundary,
                child: Directionality(
                    textDirection: TextDirection.rtl, child: child!)),
            home: entry.value(),
          ),
        ));
        await tester.pumpAndSettle();
        if (entry.key == 'personnel-sections') {
          await tester.tap(find.text('اطلاعات پرسنلی'));
          await tester.pumpAndSettle();
        }
      } finally {
        FlutterError.onError = previousErrorHandler;
      }
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()
            as RenderRepaintBoundary;
        final frame = await render.toImage();
        try {
          final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
          await Directory(output!).create(recursive: true);
          await File('$output/${entry.key}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
        } finally {
          frame.dispose();
        }
      });
    }, skip: output == null, tags: 'golden');
  }
}
