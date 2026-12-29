import 'package:flutter/material.dart';

import '../../../../core/utils/failure_message.dart';
import '../../domain/entities/party_profile.dart';
import '../../domain/repositories/party_repository.dart';
import 'party_scope_guard.dart';

class PartyAvailableCodes extends StatefulWidget {
  const PartyAvailableCodes({required this.repository, this.group, super.key});
  final PartyRepository repository;
  final String? group;

  @override
  State<PartyAvailableCodes> createState() => _PartyAvailableCodesState();
}

class _PartyAvailableCodesState extends State<PartyAvailableCodes> {
  List<FloatingDetail> rows = [];
  bool loading = false;
  String search = '';
  String? error;
  int start = 0;
  int version = 0;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int offset) async {
    final request = ++version;
    setState(() {
      loading = true;
      rows = [];
      error = null;
      start = offset;
    });
    try {
      final Object repository = widget.repository;
      final result = repository is PartyDirectoryRepository
          ? await repository.availableDetails(
              group: widget.group, search: search, start: offset)
          : (await widget.repository
                  .listDetails(detailGroup: widget.group, search: search))
              .where((row) =>
                  row.linkedDocument == null || row.linkedDocument!.isEmpty)
              .skip(offset)
              .take(30)
              .toList();
      if (mounted && request == version) setState(() => rows = result);
    } catch (failure) {
      if (mounted && request == version) {
        setState(() => error = failureMessage(failure));
      }
    } finally {
      if (mounted && request == version) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => PartyScopeGuard(
          child: SafeArea(
              child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              const Text('انتخاب کد آزاد و قابل اتصال'),
              TextField(
                  decoration:
                      const InputDecoration(labelText: 'جست‌وجوی عنوان یا کد'),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (value) {
                    search = value.trim();
                    _load(0);
                  }),
              if (loading) const LinearProgressIndicator(),
              if (error != null) ...[
                Text(error!),
                TextButton(
                    onPressed: () => _load(start),
                    child: const Text('تلاش دوباره'))
              ],
              if (!loading && error == null && rows.isEmpty)
                const Text('کد آزادی با این شرایط پیدا نشد.'),
              Expanded(
                  child: ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return ListTile(
                            title: Text(row.title),
                            subtitle: Text(row.code,
                                textDirection: TextDirection.ltr),
                            onTap: () => Navigator.pop(context, row));
                      })),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                TextButton(
                    onPressed: loading || start == 0
                        ? null
                        : () => _load((start - 30).clamp(0, start).toInt()),
                    child: const Text('قبلی')),
                TextButton(
                    onPressed: loading || rows.length < 30
                        ? null
                        : () => _load(start + 30),
                    child: const Text('بعدی')),
              ]),
            ])),
      )));
}
