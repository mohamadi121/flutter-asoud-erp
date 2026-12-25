import 'dart:convert';

/// Identities in the personnel API. The route id preserves the legacy profile
/// route when the server supplies one, and can represent a native Employee.
class PersonnelReference {
  PersonnelReference.fromJson(Map<String, dynamic> json)
      : identityLinkConflict = json['identity_link_conflict'] == true,
        personId = json['identity_link_conflict'] == true ? null : _text(json['person_id']),
        profileId = json['identity_link_conflict'] == true
            ? null : _text(json.containsKey('profile_id') ? json['profile_id'] : json['party_profile']),
        employeeId = _text(json['employee_id'] ?? json['employee']),
        sharedPersonCode = json['identity_link_conflict'] == true ? null : _text(json['shared_person_code']),
        personnelNumber = _text(json['personnel_number']),
        effectivePersonnelNumber = _text(json['effective_personnel_number']),
        hasEffectivePersonnelNumber = json.containsKey('effective_personnel_number'),
        companyId = _text(json['company_id'] ?? json['company']),
        branchId = _text(json['branch_id'] ?? json['branch']),
        userId = _text(json['user_id']),
        recordState = _text(json['record_state']),
        revision = _text(json['revision']),
        _id = _text(json['id']),
        _legacyDisplayNumber = _text(json['employee_number']);

  final String? personId, profileId, employeeId, sharedPersonCode;
  final String? personnelNumber, companyId, branchId, userId, recordState;
  final String? effectivePersonnelNumber;
  final bool identityLinkConflict, hasEffectivePersonnelNumber;
  final String? revision, _id, _legacyDisplayNumber;

  String? get routeId => identityLinkConflict ? employeeId : _id ?? employeeId ?? profileId;

  /// Older list payloads sometimes use employee_number for the shared code.
  String? get displayPersonnelNumber => identityLinkConflict
      ? personnelNumber
      : hasEffectivePersonnelNumber
          ? effectivePersonnelNumber
          : personnelNumber ?? _legacyDisplayNumber ?? sharedPersonCode;

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;
}

/// The record kinds the server accepts, in the order the UI offers them.
///
/// `validate_record` in `asoud_erp/services/personnel_contract.py` rejects
/// anything else and the `ASOUD Personnel Record` `kind` Select offers
/// exactly these. Education and experience are deliberately not kinds of their
/// own: they arrive as `personal.education` and `personal.previous_work`, and
/// an education or employment certificate is a `document` under the Education
/// or Employment category.
const personnelRecordKinds = [
  'attendance',
  'evaluation',
  'document',
  'photo',
  'history'
];

const personnelRecordKindLabels = {
  'attendance': 'کارکرد و سوابق حضور',
  'evaluation': 'ارزیابی عملکرد',
  'document': 'مدارک و مستندات',
  'photo': 'تصویر پرسنل',
  'history': 'تاریخچه'
};

/// A kind the app cannot create — a native or legacy row — still has to read
/// as itself rather than as an empty string.
String personnelRecordKindLabel(String kind) =>
    personnelRecordKindLabels[kind] ?? kind;

void validatePersonnelRecord(Map<String, dynamic> value) {
  final kind = value['kind'];
  if (!personnelRecordKinds.contains(kind)) {
    throw const FormatException('نوع سابقه نامعتبر است.');
  }
  final title = '${value['title'] ?? ''}'.trim();
  if (title.isEmpty || title.length > 140) {
    throw const FormatException('عنوان باید بین ۱ تا ۱۴۰ نویسه باشد.');
  }
  final date = '${value['date'] ?? ''}';
  final parsed = DateTime.tryParse(date);
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
      parsed == null ||
      parsed.toIso8601String().substring(0, 10) != date) {
    throw const FormatException('تاریخ معتبر با قالب YYYY-MM-DD وارد کنید.');
  }
  if ('${value['notes'] ?? ''}'.length > 5000) {
    throw const FormatException('توضیحات بیش از حد طولانی است.');
  }
  if (kind == 'attendance') {
    int minutes(String key) {
      final text = '${value[key] ?? ''}';
      if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(text)) {
        throw const FormatException('ساعت معتبر HH:mm وارد کنید.');
      }
      return int.parse(text.substring(0, 2)) * 60 +
          int.parse(text.substring(3));
    }

    if (minutes('end') <= minutes('start')) {
      throw const FormatException('خروج باید بعد از ورود باشد.');
    }
  }
  if (kind == 'evaluation') {
    final score = value['score'];
    if (score is! num || !score.isFinite || score < 0 || score > 100) {
      throw const FormatException('امتیاز باید بین صفر و صد باشد.');
    }
  }
  // A document payload without `file` edits metadata and keeps the stored one.
  if (kind == 'photo' || (kind == 'document' && value.containsKey('file'))) {
    final bytes = base64Decode('${value['file'] ?? ''}');
    bool starts(List<int> header) =>
        bytes.length >= header.length &&
        List.generate(header.length, (i) => bytes[i] == header[i])
            .every((v) => v);
    final image =
        starts([255, 216, 255]) || starts([137, 80, 78, 71, 13, 10, 26, 10]);
    if (bytes.isEmpty ||
        bytes.length > 5 * 1024 * 1024 ||
        (!image && !(kind == 'document' && starts([37, 80, 68, 70, 45])))) {
      throw const FormatException(
          'فایل معتبر JPG، PNG یا PDF تا ۵ مگابایت انتخاب کنید.');
    }
  }
}
