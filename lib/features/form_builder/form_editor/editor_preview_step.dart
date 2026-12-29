import 'package:flutter/material.dart';

import 'design/designer_preview_header.dart';

import '../../../../core/offline/offline_failure.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/persian_format.dart';
import '../form_repository.dart';
import '../form_runtime.dart';
import 'editor_widgets.dart';

class EditorPreviewStep extends StatelessWidget {
  const EditorPreviewStep({
    required this.schema,
    required this.record,
    required this.options,
    required this.preview,
    required this.previewKey,
    required this.repository,
    required this.busy,
    required this.change,
    required this.save,
    required this.onPreviewChanged,
    required this.onError,
    required this.onNotice,
    super.key,
  });

  final FormMap schema;
  final FormMap record;
  final FormMap options;
  final FormMap preview;
  final GlobalKey<FormState> previewKey;
  final FormRepository repository;
  final bool busy;
  final void Function(VoidCallback fn) change;
  final Future<void> Function([String? action]) save;
  final ValueChanged<FormMap> onPreviewChanged;
  final ValueChanged<String?> onError;
  final ValueChanged<String?> onNotice;

  @override
  Widget build(BuildContext context) {
    final access = formMap(schema['access']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMobilePreviewCard(context),
        const SizedBox(height: 16),
        ExpansionTile(
          title: const Text('مجوز استفاده'),
          children: [
            formSelect(
              'روش دسترسی',
              '${access['mode'] ?? 'all'}',
              const {
                'all': 'کاربران مجاز دفتر',
                'roles': 'نقش‌های مشخص',
                'departments': 'واحدهای مشخص',
                'and': 'نقش و واحد (هر دو)',
                'or': 'نقش یا واحد',
              },
              (v) => change(() {
                access['mode'] = v;
                schema['access'] = access;
              }),
            ),
            for (final group in ['roles', 'departments'])
              if (access['mode'] != 'all')
                ExpansionTile(
                  title: Text(group == 'roles' ? 'نقش‌ها' : 'واحدها'),
                  children: [
                    if ((options[group] as List? ?? []).isEmpty)
                      const Text(
                        'گزینه‌ای دریافت نشده است؛ اتصال و مجوز را بررسی کنید.',
                      ),
                    for (final name in options[group] as List? ?? [])
                      CheckboxListTile(
                        title: Text('$name'),
                        value: (access[group] as List? ?? []).contains(name),
                        onChanged: (selected) => change(() {
                          final chosen = [...access[group] as List? ?? []];
                          selected == true
                              ? chosen.add(name)
                              : chosen.remove(name);
                          access[group] = chosen;
                          schema['access'] = access;
                        }),
                      ),
                  ],
                ),
            const Text(
              'این انتخاب مجوزهای پایه سیستم یا محرمانگی سند را افزایش نمی‌دهد.',
            ),
          ],
        ),
        ExpansionTile(
          title: const Text('ذخیره و انتشار'),
          children: [
            TextFormField(
              initialValue: '${schema['change_note'] ?? ''}',
              decoration: const InputDecoration(
                labelText: 'توضیح تغییرات نسخه',
              ),
              maxLength: 500,
              onChanged: (v) => change(() => schema['change_note'] = v),
            ),
            Text(
              'نسخه فعال: ${record['version'] ?? 0} — نسخه قبلی هنگام ویرایش تغییر نمی‌کند.',
            ),
            OutlinedButton(
              onPressed: busy ? null : () => save('review'),
              child: const Text('ارسال برای تأیید'),
            ),
            FilledButton(
              onPressed: busy || options['can_publish'] != true
                  ? null
                  : () => save('publish'),
              child: const Text('انتشار فرم'),
            ),
            if (options['can_publish'] != true)
              const Text('انتشار به مجوز مدیر سیستم و اتصال سرور نیاز دارد.'),
          ],
        ),
        ExpansionTile(
          title: const Text('تاریخچه نسخه‌ها'),
          children: [
            TextButton(
              onPressed: record['name'] == null
                  ? null
                  : () async {
                      try {
                        final rows = formMaps(
                          await repository.call('get_history', {
                            'name': record['name'],
                          }),
                        );
                        if (!context.mounted) {
                          return;
                        }
                        await formSheet<void>(
                          context,
                          'تاریخچه نسخه‌ها',
                          (sheet, update) => Column(
                            children: [
                              for (final r in rows)
                                ListTile(
                                  title: Text('نسخه ${r['version']}'),
                                  subtitle: Text(
                                    '${formatJalaliDateTimeIso('${r['published_on']}')} · ${r['published_by']}\n${r['change_note'] ?? ''}',
                                  ),
                                  onTap: () async {
                                    try {
                                      final result = formMap(
                                        await repository.call(
                                          'get_form',
                                          {
                                            'name': record['name'],
                                            'manage': 1,
                                            'revision_name': r['name'],
                                          },
                                        ),
                                      );
                                      if (!sheet.mounted) {
                                        return;
                                      }
                                      await formSheet<void>(
                                        sheet,
                                        'نسخه ${r['version']} (فقط مشاهده)',
                                        (c, s) => FormFieldsView(
                                          schema: formMap(result['schema']),
                                          values: const {},
                                          repository: repository,
                                          enabled: false,
                                          onChanged: (_) {},
                                        ),
                                      );
                                    } catch (e) {
                                      if (sheet.mounted) {
                                        ScaffoldMessenger.of(sheet)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              offlineFailureMessage(e),
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                                ),
                            ],
                          ),
                        );
                      } catch (e) {
                        if (context.mounted) {
                          onError(offlineFailureMessage(e));
                        }
                      }
                    },
              child: const Text('دریافت تاریخچه'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMobilePreviewCard(BuildContext context) {
    final title =
        '${schema['title'] ?? record['title'] ?? 'درخواست خرید کالا'}';
    final module = '${schema['module'] ?? record['module'] ?? ''}';
    final subtitle =
        module.isNotEmpty ? 'نمای آزمایشی $module' : 'نمای آزمایشی پرسنل';

    return DesignerPreviewFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignerPreviewHeader(title: title, subtitle: subtitle),
          const SizedBox(height: 16),

          // Form fields view
          Form(
            key: previewKey,
            child: FormFieldsView(
              designerReview: true,
              schema: schema,
              values: preview,
              repository: repository,
              formName: record['name'] as String?,
              onChanged: onPreviewChanged,
            ),
          ),
          const SizedBox(height: 16),

          // Bottom action bar: «نمای چاپ» and «آزمایش ثبت»
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AsoudColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FormPrintPreviewPage(
                            schema: schema,
                            values: preview,
                            repository: repository,
                            formName: record['name'] as String?,
                          ),
                        ),
                      );
                    },
                    child: const Text(
                      'نمای چاپ',
                      style: TextStyle(
                        color: AsoudColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1876D2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: busy ? null : () async {
                      final problems = schemaProblems(schema);
                      final formValid =
                          previewKey.currentState?.validate() ?? true;

                      final tableProblems = <String>[];
                      for (final sec in formMaps(schema['sections'])) {
                        for (final f in formMaps(sec['fields'])) {
                          if (f['type'] == 'Table') {
                            final minRows = (f['min_rows'] as num?)?.toInt();
                            final rows = formMaps(preview['${f['key']}']);
                            if (minRows != null && rows.length < minRows) {
                              tableProblems.add(
                                'جدول «${f['label']}» حداقل نیازمند ${toPersianDigits(minRows)} ردیف است.',
                              );
                            }
                          }
                        }
                      }

                      if (problems.isNotEmpty ||
                          !formValid ||
                          tableProblems.isNotEmpty) {
                        final allErrors = [
                          ...problems,
                          ...tableProblems,
                          if (!formValid)
                            'لطفاً خطاهای فیلدهای فرم را برطرف کنید.',
                        ];
                        onError(allErrors.join('\n'));
                      } else {
                        try {
                          if (!repository.client.isAuthenticated) {
                            onNotice('کنترل محلی انجام شد؛ برای اعتبارسنجی سرور وارد حساب شوید.');
                            return;
                          }
                          final result = formMap(await repository.call('get_validation', {
                            'company': repository.company,
                            'schema': schema,
                            'values': preview,
                            if (record['name'] != null && record['local'] != true) 'form': record['name'],
                          }));
                          if (!context.mounted) return;
                          if (result['valid'] != true) {
                            onError('اعتبارسنجی فرم با موفقیت انجام نشد.');
                            return;
                          }
                          onNotice('ساختار و مقادیر فرم در سرور اعتبارسنجی شدند؛ هیچ داده‌ای ثبت نشد.');
                        } catch (e) {
                          if (context.mounted) onError(offlineFailureMessage(e));
                        }
                      }
                    },
                    icon: const Icon(
                      Icons.arrow_circle_down_outlined,
                      size: 20,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'آزمایش ثبت',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
