import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/utils/failure_message.dart';
import '../data/letter_repository.dart';

Future<Map<String, dynamic>?> pickLetterOption(
        BuildContext context,
        LetterRepository repository,
        String title,
        Map<String, dynamic> parameters) =>
    showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _Options(
            repository: repository, title: title, parameters: parameters));

class _Options extends StatefulWidget {
  const _Options(
      {required this.repository,
      required this.title,
      required this.parameters});
  final LetterRepository repository;
  final String title;
  final Map<String, dynamic> parameters;
  @override
  State<_Options> createState() => _OptionsState();
}

class _OptionsState extends State<_Options> {
  List<Map<String, dynamic>> rows = [];
  String query = '';
  Object? error;
  int? next;
  int generation = 0;
  bool loading = false;
  Timer? debounce;
  StreamSubscription<bool>? scope;
  @override
  void initState() {
    super.initState();
    scope = widget.repository.accessChanges.listen((_) {
      if (mounted) Navigator.pop(context);
    });
    load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    scope?.cancel();
    super.dispose();
  }

  Future<void> load({bool more = false}) async {
    final version = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.repository.call('get_options', {
        ...widget.parameters,
        'search': query,
        'start': more ? next : 0,
      });
      if (!mounted || generation != version) return;
      setState(() {
        rows = [
          ...(more ? rows : <Map<String, dynamic>>[]),
          ...letterRows(result['items'])
        ];
        next = result['next_start'] as int?;
      });
    } catch (e) {
      if (mounted && generation == version) {
        setState(() {
          error = e;
          rows = [];
          next = null;
        });
      }
    } finally {
      if (mounted && generation == version) setState(() => loading = false);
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
                Text(widget.title,
                    style: Theme.of(context).textTheme.titleMedium),
                TextField(
                    decoration: const InputDecoration(labelText: 'جست‌وجو'),
                    onChanged: (value) {
                      debounce?.cancel();
                      generation++;
                      setState(() {
                        query = value;
                        rows = [];
                        next = null;
                        loading = true;
                      });
                      debounce = Timer(const Duration(milliseconds: 300), load);
                    }),
                if (loading) const LinearProgressIndicator(),
                if (error != null) Text(failureMessage(error!)),
                if (error != null)
                  TextButton(onPressed: load, child: const Text('تلاش دوباره')),
                Expanded(
                    child: ListView(children: [
                  for (final row in rows)
                    ListTile(
                        title: Text('${row['title']}'),
                        onTap: () => Navigator.pop(context, row)),
                  if (!loading && error == null && rows.isEmpty)
                    const Text('گزینه مجازی یافت نشد.'),
                ])),
                if (next != null)
                  TextButton(
                      onPressed: loading ? null : () => load(more: true),
                      child: const Text('بیشتر')),
              ]))));
}
