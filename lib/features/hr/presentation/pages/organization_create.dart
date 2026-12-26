part of 'organization_page.dart';

/// Route shell only: all fields and mutations belong to the inline editor.
class _OrganizationEditorPage extends StatefulWidget {
  const _OrganizationEditorPage({required this.action, this.position, this.parent});
  final _OrgEdit action;
  final OrgPosition? position, parent;
  @override
  State<_OrganizationEditorPage> createState() => _OrganizationEditorPageState();
}

class _OrganizationEditorPageState extends State<_OrganizationEditorPage> {
  final editor = GlobalKey<_OrganizationInlineEditorState>();
  List<Map<String, dynamic>> units = [];
  bool loading = true, busy = false, allowed = false, allowClose = false;
  String? error;

  @override
  void initState() { super.initState(); load().ignore(); }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    final cubit = context.read<OrganizationCubit>();
    try {
      final result = await cubit.repository.units(cubit.company);
      if (!mounted) return;
      setState(() {
        units = (result['units'] as List).map((u) => Map<String, dynamic>.from(u as Map)).toList();
        allowed = result['can_manage'] == true;
      });
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> close() async {
    if (busy) return;
    if (editor.currentState?.dirty == true && !await _confirmOrgDiscard(context)) return;
    if (!mounted) return;
    setState(() => allowClose = true);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: allowClose,
    onPopInvokedWithResult: (didPop, result) { if (!didPop) close().ignore(); },
    child: Scaffold(
      backgroundColor: _orgCanvas,
      appBar: _OrganizationReferenceHeader(form: true,
        title: _OrganizationInlineEditorState.labels[widget.action]!),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (loading) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!),
          TextButton(onPressed: loading || busy ? null : load, child: const Text('تلاش دوباره')),
        ],
        if (!loading && error == null && !allowed)
          const Text('مجوز ویرایش ساختار سازمانی ندارید.'),
        if (!loading && error == null && allowed)
          _OrganizationInlineEditor(
            key: editor, action: widget.action, units: units,
            unit: units.where((u) => u['name'] == widget.position?.departmentId).firstOrNull ?? const {},
            position: widget.position, root: true, rootPosition: widget.parent,
            standalone: true, initialParent: widget.parent?.code,
            onBusy: (value) { if (mounted) setState(() => busy = value); },
            onCancel: close,
            onSaved: (newId, fallback) async {
              if (!mounted) return;
              setState(() => allowClose = true);
              Navigator.pop(context, true);
            },
          ),
      ]),
    ),
  );
}
