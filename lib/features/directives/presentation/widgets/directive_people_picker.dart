import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/frappe_client.dart';
import '../../data/directive_repository.dart';
import '../../domain/directive_models.dart';
import 'directive_widgets.dart';

Future<List<DirectivePerson>?> pickPagedDirectivePeople(BuildContext context,
        DirectivePeopleRepository repository, String company,
        {List<DirectivePerson> selected = const [], String? directive}) =>
    showModalBottomSheet<List<DirectivePerson>>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _Picker(
            repository: repository,
            company: company,
            selected: selected,
            directive: directive));

class _Picker extends StatefulWidget {
  const _Picker(
      {required this.repository,
      required this.company,
      required this.selected,
      this.directive});
  final DirectivePeopleRepository repository;
  final String company;
  final List<DirectivePerson> selected;
  final String? directive;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late final selected = {for (final p in widget.selected) p.id: p};
  List<DirectivePerson> rows = [];
  String query = '';
  String? cursor, error;
  bool loading = false;
  int generation = 0;
  Timer? debounce;
  StreamSubscription<void>? scope;

  @override
  void initState() {
    super.initState();
    final repository = widget.repository;
    if (repository is ApiDirectiveRepository &&
        repository.client is FrappeClient) {
      scope = (repository.client as FrappeClient).accessChanges.listen((_) {
        if (mounted) Navigator.pop(context);
      });
    }
    _load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    scope?.cancel();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final page = await widget.repository.people(widget.company,
          query: query,
          cursor: more ? cursor : null,
          directive: widget.directive);
      if (!mounted || request != generation) return;
      setState(() {
        rows = more ? [...rows, ...page.items] : page.items;
        cursor = page.nextCursor;
      });
    } catch (e) {
      if (mounted && request == generation) {
        setState(() {
          rows = [];
          cursor = null;
          error = directiveError(e);
        });
      }
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: Padding(
              padding: EdgeInsets.fromLTRB(
                  16, 16, 16, MediaQuery.viewInsetsOf(context).bottom),
              child: Column(children: [
                TextField(
                    decoration: const InputDecoration(
                        labelText: 'جست‌وجوی نام، واحد یا سمت',
                        prefixIcon: Icon(Icons.search)),
                    onChanged: (value) {
                      debounce?.cancel();
                      generation++;
                      setState(() {
                        query = value;
                        rows = [];
                        cursor = null;
                        loading = true;
                      });
                      debounce =
                          Timer(const Duration(milliseconds: 300), _load);
                    }),
                if (loading) const LinearProgressIndicator(),
                if (error != null) DirectiveError(error!, onRetry: _load),
                Expanded(
                    child: rows.isEmpty
                        ? Center(
                            child: Text(loading
                                ? 'در حال دریافت…'
                                : 'فرد مجازی یافت نشد.'))
                        : ListView.builder(
                            itemCount: rows.length,
                            itemBuilder: (_, index) {
                              final person = rows[index];
                              if (widget.directive != null) {
                                return ListTile(
                                    title: Text(person.name),
                                    subtitle: Text(person.description),
                                    onTap: () =>
                                        Navigator.pop(context, [person]));
                              }
                              return CheckboxListTile(
                                  title: Text(person.name),
                                  subtitle: Text(person.description),
                                  value: selected.containsKey(person.id),
                                  onChanged: (value) => setState(() {
                                        if (value == true) {
                                          selected[person.id] = person;
                                        } else {
                                          selected.remove(person.id);
                                        }
                                      }));
                            })),
                if (cursor != null)
                  TextButton(
                      onPressed: loading ? null : () => _load(more: true),
                      child: const Text('افراد بیشتر')),
                if (widget.directive == null)
                  FilledButton(
                      onPressed: error != null
                          ? null
                          : () =>
                              Navigator.pop(context, selected.values.toList()),
                      child: Text('تأیید انتخاب (${selected.length})')),
              ]))));
}
