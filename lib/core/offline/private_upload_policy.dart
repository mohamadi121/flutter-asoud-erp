import 'dart:convert';

/// Private upload bytes must never enter the general-purpose offline database.
const privateQueueMarker = '_asoud_private_quarantine';

const privateUploadOnlineMessage =
    'فایل خصوصی فقط با اتصال به سرور ارسال می‌شود. فایل انتخاب‌شده را نگه دارید و دوباره تلاش کنید.';
const privateUploadReviewMessage =
    'این کار دارای فایل خصوصی است و خودکار ارسال نمی‌شود. فایل و مقصد را در فرم اصلی بررسی و دوباره ارسال کنید.';

bool containsPrivateUpload(Object? value) {
  if (value is String) return value.startsWith('/private/files/');
  if (value is List) return value.any(containsPrivateUpload);
  if (value is! Map) return false;
  if (value[privateQueueMarker] == true) return true;
  for (final entry in value.entries) {
    final key = entry.key.toString().toLowerCase();
    if (const {'restore_attachments', 'remove_attachments'}.contains(key) &&
        entry.value is List && (entry.value as List).isNotEmpty) return true;
    if (const {'content_base64', 'file_base64', 'base64', 'file_content'}.contains(key) &&
        entry.value != null && entry.value != '') return true;
    if (key == 'file' && (value['kind'] == 'photo' || value['kind'] == 'document' ||
        value.containsKey('filename')) && entry.value != null && entry.value != '') return true;
    if (const {'attachments', 'files', 'data', 'values', 'response'}.contains(key) && entry.value is String) {
      try {
        if (containsPrivateUpload(jsonDecode(entry.value as String))) return true;
      } on FormatException {
        // Ordinary text remains ordinary text.
      }
    }
    if (key == 'content' && (value.containsKey('filename') || value.containsKey('file_name')) &&
        entry.value != null && entry.value != '') return true;
    if (containsPrivateUpload(entry.value)) return true;
  }
  return false;
}


bool privateUploadOperation(String target, Object? payload) =>
    target.split('.').last.startsWith('upload') || target == 'File' ||
    const {'remove_temporary_attachment', 'restore_temporary_attachment'}.contains(target.split('.').last) ||
    (target.endsWith('.update_request') && payload is Map &&
      (payload.containsKey('restore_attachments') || payload.containsKey('remove_attachments'))) ||
    containsPrivateUpload(payload);
