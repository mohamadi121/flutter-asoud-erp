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
    super.key,
  });

  final FormMap schema;
  final void Function(VoidCallback fn) change;

  @override
  State<RequestReviewEditor> createState() => _RequestReviewEditorState();
}

class _RequestReviewEditorState extends State<RequestReviewEditor>
    with AutomaticKeepAliveClientMixin {
  final _labels = <String, String>{};
  late final _controller = TemplateTextController(_labels);
  bool _editing = false;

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
    _controller.loadSource('${widget.schema['review_text'] ?? ''}');
    _setEditing(true);
  }

  void _save() {
    widget.change(() {
      final text = _controller.source;
      if (text.trim().isEmpty) {
        widget.schema.remove('review_text');
      } else {
        widget.schema['review_text'] = text;
      }
    });
    _setEditing(false);
  }

  Future<void> _insert() async {
    final catalog = <String, List<String>>{};
    for (final field in reviewFields(widget.schema)) {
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
          if (catalog.containsKey('form')) 'form': 'فیلدهای فرم درخواست',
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
      ..addAll(requestReviewLabels(widget.schema));
    final saved = '${widget.schema['review_text'] ?? ''}';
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
              const Expanded(
                  child: Text('متن خلاصهٔ بازبینی',
                      style: TextStyle(fontWeight: FontWeight.bold))),
              if (!_editing)
                TextButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('ویرایش'),
                ),
            ]),
            if (!_editing)
              Text(saved.trim().isEmpty
                  ? 'هنوز متنی برای بازبینی درخواست نوشته نشده است.'
                  : displayTemplateText(saved, _labels))
            else ...[
              const SizedBox(height: 8),
              TextField(
                controller: _controller,
                decoration:
                    const InputDecoration(labelText: 'متن خلاصهٔ بازبینی'),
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
