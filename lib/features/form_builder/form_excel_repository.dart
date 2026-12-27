import '../../core/network/frappe_client.dart';
import 'form_repository.dart';

class FormExcelRepository {
  const FormExcelRepository(this.client, this.company, {this.workflowMode = false});

  final FrappeApiClient client;
  final String company;
  final bool workflowMode;

  Future<FormMap> _call(String method, [FormMap data = const {}]) async =>
      formMap(await client.callAsoudMethod('asoud_erp.api.v1.form_excel.$method',
          data: {...data, 'company': company, if (workflowMode) 'mode': 'workflow'}));

  Future<FormMap> hrTemplate() => _call('get_template', {'include_hr': 1});

  Future<FormMap> template() => _call('get_template');
  Future<FormMap> catalog(int start) => _call('get_catalog', {'start': start});
  Future<FormMap> export(List<String> names, String basis) =>
      _call('export_workbook', {'selections': names, 'basis': basis});
  Future<FormMap> preview(String content) =>
      _call('preview_workbook', {'content': content});
  Future<FormMap> commit(String content, String confirmation) =>
      _call('commit_workbook', {'content': content, 'confirmation': confirmation});
  Future<FormMap> history(int start) => _call('list_history', {'start': start});
}
