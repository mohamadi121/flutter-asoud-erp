import 'package:flutter/material.dart';

import '../../../core/theme/asoud_colors.dart';
import '../../../core/widgets/template_text.dart';
import '../../hr/presentation/pages/contracts/hr_contract_builder_widgets.dart';
import '../form_repository.dart';
import '../form_runtime/request_review_text.dart';

class RequestReviewEditor extends StatefulWidget {
  const RequestReviewEditor({
    required this.schema,
    required this.change,
    this.field,
    super.key,
  });

  final FormMap schema;
  final FormMap? field;
  final void Function(VoidCallback fn) change;

  @override
  State<RequestReviewEditor> createState() => _RequestReviewEditorState();
}

class _RequestReviewEditorState extends State<RequestReviewEditor>
    with AutomaticKeepAliveClientMixin {
  final _labels = <String, String>{};
  late final _controller = TemplateTextController(_labels);
  bool _editing = false;
  String get _title => widget.field == null ? 'متن خلاصهٔ بازبینی' : 'متن قالبی';
  FormMap get _storage => widget.field ?? widget.schema;
  String get _key => widget.field == null ? 'review_text' : 'template_body';
  Iterable<FormMap> get _fields => widget.field == null
      ? reviewFields(widget.schema)
      : templateFields(widget.schema);

  @override
  bool get wantKeepAlive => _editing;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setEditing(bool editing) {
    setState(() => _editing = editing);
    updateKeepAlive();
  }

  void _edit() {
    _controller.loadSource('${_storage[_key] ?? ''}');
    _setEditing(true);
  }

  void _save() {
    widget.change(() {
      final text = _controller.source;
      if (text.trim().isEmpty && widget.field == null) {
        _storage.remove(_key);
      } else {
        _storage[_key] = text;
      }
    });
    _setEditing(false);
  }

  Future<void> _insert() async {
    final catalog = <String, List<String>>{};
    for (final field in _fields) {
      final source =
          '${field['default_source'] ?? ''}' != '' ? 'system' : 'form';
      (catalog[source] ??= []).add('{{form.${field['key']}}}');
    }
    if (catalog.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => InsertFieldDrawer(
        catalog: catalog,
        groupLabels: {
          if (catalog.containsKey('system')) 'system': 'اطلاعات سیستمی فرم',
          if (catalog.containsKey('form'))
            'form': widget.field == null ? 'فیلدهای فرم درخواست' : 'فیلدهای همین فرم',
        },
        fieldLabel: (token) => _labels[token] ?? 'فیلد ناشناخته',
        resolveTag: (_, token) => token,
        onFieldSelected: _controller.insertToken,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    _labels
      ..clear()
      ..addEntries(_fields.map((field) =>
          MapEntry('{{form.${field['key']}}}', '${field['label']}')));
    final saved = '${_storage[_key] ?? ''}';
    return Card(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
            color: _editing ? AsoudColors.primary : const Color(0xFFE2E8F0)),
      ),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                  child: Text(_title,
                      style: const TextStyle(fontWeight: FontWeight.bold))),
              if (!_editing)
                TextButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('ویرایش'),
                ),
            ]),
            if (!_editing)
              Text(saved.trim().isEmpty
                  ? (widget.field == null
                      ? 'هنوز متنی برای بازبینی درخواست نوشته نشده است.'
                      : 'هنوز متن قالبی وارد نشده است.')
                  : displayTemplateText(saved, _labels))
            else ...[
              const SizedBox(height: 8),
              TextField(
                controller: _controller,
                decoration:
                    InputDecoration(labelText: _title),
                minLines: 3,
                maxLines: 7,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _labels.isEmpty ? null : _insert,
                icon: const Icon(Icons.add, size: 17),
                label: const Text('درج فیلد در متن'),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: FilledButton(
                  onPressed: _save,
                  child: const Text('ذخیره تغییرات'),
                )),
                const SizedBox(width: 8),
                Expanded(
                    child: OutlinedButton(
                  onPressed: () => _setEditing(false),
                  child: const Text('انصراف'),
                )),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
