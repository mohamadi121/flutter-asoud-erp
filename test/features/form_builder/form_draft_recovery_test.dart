import 'dart:convert';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/form_builder/form_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FormClient extends Fake implements FrappeApiClient {
  final rows = <String, List<FormMap>>{};
  bool offline = false;
  FormMap? saved;

  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
      userId: 'draft-fixture',
      fullName: 'کاربر آزمایشی',
      roles: ['System Manager']);

  @override
  Future<Map<String, dynamic>> callMethod(String method,
      {FormMap? data}) async {
    if (offline) {
      throw const ApiException(
          kind: ApiFailureKind.network, message: 'قطع آزمایشی');
    }
    if (method.endsWith('save_form')) {
      saved = data;
      return {
        'message': {
          'ok': true,
          'data': {
            'name': data!['name'],
            'draft_version': 4,
            'schema': jsonDecode(data['schema'] as String),
          }
        }
      };
    }
    return {
      'message': {'ok': true, 'data': rows[data?['company']] ?? []}
    };
  }
}

FormMap _record(String title, int version,
        {String name = 'form-1', String id = 'client-1'}) =>
    {
      'name': name,
      'title': title,
      'kind': 'Document',
      'client_id': id,
      'draft_version': version,
      'schema': {
        'title': title,
        'kind': 'Document',
        'sections': [
          {
            'id': 'main',
            'fields': [
              {
                'key': 'summary',
                'label': 'خلاصه',
                'type': 'Display',
                'readonly': true,
                'template_body': 'متن فارسی {{form.title}}'
              },
            ]
          },
        ]
      },
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
      'server stays primary and conflicted text stays local, including after reload',
      () async {
    final client = _FormClient()..rows['A'] = [_record('سرور', 3)];
    final repo = FormRepository(client, 'A');
    await repo.keepDraft(_record('دستگاه', 2));
    final row = (await repo.list('Document')).single;
    expect(row['title'], 'سرور');
    expect(row['draft_conflict'], true);
    final pending = formMap(row['pending_draft']);
    expect(pending['title'], 'دستگاه');
    await repo.save({...pending, 'draft_local_only': true});
    expect(client.saved, isNull);
    expect(
        (await FormRepository(client, 'A').drafts()).single['title'], 'دستگاه');
    expect((await repo.list('Document')).single['title'], 'سرور');
  });

  test('same revision can save the exact raw body and clear its confirmed copy',
      () async {
    final client = _FormClient()..rows['A'] = [_record('سرور', 3)];
    final repo = FormRepository(client, 'A');
    await repo.keepDraft(_record('دستگاه', 3));
    final row = (await repo.list('Document')).single;
    expect(row['draft_conflict'], isNull);
    final saved = await repo.save(formMap(row['pending_draft']));
    expect(client.saved?['expected_version'], 3);
    final sections = formMaps(formMap(saved['schema'])['sections']);
    expect(formMaps(sections.single['fields']).single['template_body'],
        'متن فارسی {{form.title}}');
    expect(await repo.drafts(), isEmpty);
  });

  test(
      'cached specialist identity wins over an older draft, with separate office storage',
      () async {
    final client = _FormClient()
      ..rows['A'] = [
        {
          ..._record('قالب تخصصی', 3),
          'template_family': 'hiring',
          'module_key': 'hiring_order'
        }
      ]
      ..rows['B'] = [_record('فرم دفتر ب', 3)];
    final a = FormRepository(client, 'A');
    final b = FormRepository(client, 'B');
    await a.keepDraft(_record('دستگاه الف', 2));
    await a.list('Document');
    await b.list('Document');
    client.offline = true;
    final cached = (await FormRepository(client, 'A').list('Document')).single;
    expect(cached['template_family'], 'hiring');
    expect(cached['cached'], true);
    expect(formMap(cached['pending_draft'])['title'], 'دستگاه الف');
    expect((await FormRepository(client, 'B').list('Document')).single['title'],
        'فرم دفتر ب');
    expect(await b.drafts(), isEmpty);
    await expectLater(a.save(cached), throwsA(isA<ApiException>()));
    expect((await a.drafts()).single['title'], 'دستگاه الف');
  });

  test(
      'an old cached contract id still has a specialized identity in its own office',
      () {
    const form = {
      'name': '64d04cfcc3df0552dad09a97ec0b1a09',
      'module_key': 'HR'
    };
    expect(cachedHrTemplateFamily('Other office', form), isNull);
    expect(
        cachedHrTemplateFamily(
            'A', {'name': 'legacy', 'module_key': 'salary_change_order'}),
        'salary');
  });
}
