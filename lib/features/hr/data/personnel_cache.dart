/// The lightweight offline copy intentionally omits financial, medical and
/// identity document values. The live response remains unchanged.
const _privateFields = {
  'account_holder', 'bank_ac_no', 'bank_name', 'account_number', 'iban',
  'card_number', 'content_base64', 'file_base64', 'national_id',
  'birth_certificate_number', 'insurance_number', 'health_insurance_no',
  'salary', 'base_salary', 'housing_allowance', 'transport_allowance',
  'other_allowances', 'deductions', 'net_salary', 'terms',
  'access_permissions', 'document_number',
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
            (item['document_category'] != 'Financial' && item['category'] != 'Financial'))
          personnelCacheValue(item),
    ];
  }
  return input;
}

Map<String, dynamic> personnelCacheMap(Map input) =>
    personnelCacheValue(input) as Map<String, dynamic>;
