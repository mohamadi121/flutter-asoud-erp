/// The lightweight offline copy intentionally omits financial, medical and
/// identity document values. The live response remains unchanged.
const _privateFields = {
  'account_holder', 'bank_ac_no', 'bank_name', 'account_number', 'iban',
  'card_number', 'content_base64', 'file_base64', 'photo_base64', 'image_base64',
  'base64', 'file_content', 'national_id',
  'birth_certificate_number', 'insurance_number', 'health_insurance_no',
  'salary', 'base_salary', 'housing_allowance', 'transport_allowance',
  'other_allowances', 'deductions', 'net_salary', 'terms',
  'access_permissions', 'document_number',
  'amount', 'base', 'variable', 'previous_amount', 'new_amount',
  'comparison_table', 'structure_components', 'fixed_drafts', 'change_history',
  'salary_history', 'fixed_history', 'future_assignments', 'earnings', 'currency',
};

Object? personnelCacheValue(Object? input) {
  if (input is Map) {
    return <String, dynamic>{
      for (final entry in input.entries)
        if (entry.key is String &&
            !_privateFields.contains(entry.key) &&
            !(entry.key == 'file' && entry.value is String))
          entry.key as String: personnelCacheValue(entry.value),
    };
  }
  if (input is List) {
    return [
      for (final item in input)
        if (item is! Map ||
            (item['document_category'] != 'Financial' && item['category'] != 'Financial' &&
             item['kind'] != 'salary' && item['type'] != 'salary' &&
             !const {'Salary Structure Assignment', 'Additional Salary', 'Salary Slip', 'ASOUD Salary Change Order'}
               .contains(item['ref_doctype'] ?? item['reference_doctype'])))
          personnelCacheValue(item),
    ];
  }
  if (input is String && (input.startsWith('/private/files/') || input.startsWith('data:image/'))) return null;
  return input;
}

Map<String, dynamic> personnelCacheMap(Map input) =>
    personnelCacheValue(input) as Map<String, dynamic>;
