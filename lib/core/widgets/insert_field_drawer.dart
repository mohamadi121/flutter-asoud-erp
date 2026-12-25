import 'package:flutter/material.dart';

import '../theme/asoud_colors.dart';
import '../utils/jalali_date.dart';

class InsertFieldDrawer extends StatefulWidget {
  const InsertFieldDrawer({
    required this.catalog,
    required this.onFieldSelected,
    this.resolveTag,
    this.groupLabels,
    this.fieldLabel,
    super.key,
  });

  final Map<String, List<String>> catalog;
  final void Function(String fieldTag) onFieldSelected;
  final String Function(String group, String label)? resolveTag;
  final Map<String, String>? groupLabels;
  final String Function(String field)? fieldLabel;

  @override
  State<InsertFieldDrawer> createState() => _InsertFieldDrawerState();
}

class _InsertFieldDrawerState extends State<InsertFieldDrawer> {
  late String selectedGroup = (widget.groupLabels ?? _groupLabels).keys.first;
  String searchQuery = '';
  bool showAll = false;

  static const _groupLabels = {
    'personnel': 'اطلاعات پرسنل',
    'company': 'مشخصات شرکت',
    'contract': 'اطلاعات قرارداد',
    'payroll': 'حقوق و دستمزد',
  };

  @override
  Widget build(BuildContext context) {
    final fields = widget.catalog[selectedGroup] ?? const [];
    final filtered = fields
        .where((f) => (widget.fieldLabel?.call(f) ?? f).contains(searchQuery.trim()))
        .toList();
    final displayed = showAll ? filtered : filtered.take(8).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.storage_rounded,
                            size: 18, color: AsoudColors.primary),
                        SizedBox(width: 8),
                        Text(
                          'انتخاب فیلد موجود',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedGroup,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'گروه فیلدها',
                    isDense: true,
                  ),
                  items: (widget.groupLabels ?? _groupLabels).entries
                      .map((e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        selectedGroup = v;
                        showAll = false;
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'نام فیلد را جست‌وجو کنید...',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => searchQuery = v),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.separated(
                    itemCount: displayed.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final field = displayed[i];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.add_circle_outline,
                            size: 18, color: AsoudColors.primary),
                        title: Text(widget.fieldLabel?.call(field) ?? field,
                            style: const TextStyle(fontSize: 13)),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('درج',
                              style: TextStyle(
                                  fontSize: 11, color: AsoudColors.primary)),
                        ),
                        onTap: () {
                          final tag = widget.resolveTag?.call(selectedGroup, field) ?? (selectedGroup == 'personnel'
                              ? '[$field پرسنل]'
                              : '[$field]');
                          widget.onFieldSelected(tag);
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
                if (filtered.length > 8)
                  TextButton(
                    onPressed: () => setState(() => showAll = !showAll),
                    child: Text(showAll
                        ? 'نمایش کمتر'
                        : 'نمایش همه ${toPersianDigits('${filtered.length}')} فیلد'),
                  ),
                const SizedBox(height: 6),
                const Text(
                  'فیلد انتخابی در محل نشانگر متن قرار می‌گیرد.',
                  style: TextStyle(fontSize: 11, color: AsoudColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
