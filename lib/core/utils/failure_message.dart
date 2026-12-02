import '../network/api_exception.dart';

const _genericFailure = 'دریافت اطلاعات ممکن نشد. دوباره تلاش کنید.';

/// The Persian reason shown when the server refuses access to a section.
/// Exposed so callers that only keep the localised string can still detect
/// an authorization failure (see [failureIsForbidden]).
const forbiddenFailureMessage = 'اجازه دسترسی به این بخش را ندارید';

/// The reason shown when the server sends a body larger than the client will
/// buffer (see the response-size cap in `frappe_client.dart`).
const oversizedResponseFailureMessage = 'پاسخ سرور بیش از حد بزرگ است.';

/// A user-facing explanation for failures returned by the server or network.
///
/// Accepts an [ApiException] or a non-empty string. Strings are passed through
/// unchanged so cubits that already format a specific Persian reason keep their
/// wording instead of being replaced by the generic message.
///
/// Validation refusals (HTTP 417) carry the server's own sentence in
/// [ApiException.message] (see `docs/api/README.md` in the backend repo: the
/// 417 `_server_messages` entry is written for the user). It is shown verbatim
/// only when it is a Persian sentence — i.e. it contains at least one
/// Arabic/Persian letter (U+0600–U+06FF). The backend still has English-only
/// error strings (e.g. `ValueError` messages), and the app rule is that every
/// failure shown to a user is Persian, so an English-only 417 falls back to
/// the generic «اطلاعات واردشده را بررسی کنید.»
final _hasArabicLetter = RegExp(r'[\u0600-\u06FF]');

String failureMessage(Object? failure) {
  if (failure is String) {
    final message = failure.trim();
    return message.isEmpty ? _genericFailure : message;
  }
  if (failure is! ApiException) {
    return _genericFailure;
  }
  if (failure.kind == ApiFailureKind.validation) {
    final message = failure.message.trim();
    if (message.isNotEmpty && _hasArabicLetter.hasMatch(message)) {
      return message;
    }
  }
  if (const {
    'REPLAY_RESULT_UNAVAILABLE',
    'INVALID_RESPONSE',
    'REQUEST_IN_PROGRESS',
    'QUEUE_CONTEXT_CHANGED',
  }.contains(failure.code)) {
    return failure.message;
  }
  return switch (failure.kind) {
    ApiFailureKind.invalidCredentials => 'نام کاربری یا گذرواژه درست نیست.',
    ApiFailureKind.unauthenticated =>
      'نشست شما پایان یافته است. دوباره وارد شوید.',
    ApiFailureKind.forbidden => forbiddenFailureMessage,
    ApiFailureKind.validation => 'اطلاعات واردشده را بررسی کنید.',
    ApiFailureKind.conflict =>
      'این اطلاعات قبلاً تغییر کرده است. دوباره بررسی کنید.',
    ApiFailureKind.rateLimited =>
      'تعداد درخواست‌ها زیاد است. کمی بعد دوباره تلاش کنید.',
    ApiFailureKind.timeout => 'پاسخ سرور طول کشید. دوباره تلاش کنید.',
    ApiFailureKind.network =>
      'ارتباط با سرور برقرار نشد. اتصال اینترنت را بررسی کنید.',
    ApiFailureKind.server => 'خطایی در سرور رخ داد. کمی بعد دوباره تلاش کنید.',
    ApiFailureKind.protocol =>
      'اطلاعات موردنظر پیدا نشد یا پاسخ سرور قابل پردازش نیست.',
    ApiFailureKind.cancelled => 'عملیات لغو شد.',
    ApiFailureKind.responseTooLarge => oversizedResponseFailureMessage,
  };
}

/// Whether the failure was an authorization refusal. Works both for a raw
/// [ApiException] and for a message string produced by [failureMessage].
bool failureIsForbidden(Object? failure) =>
    (failure is ApiException && failure.kind == ApiFailureKind.forbidden) ||
    (failure is String && failure.trim() == forbiddenFailureMessage);

bool failureCanRetry(Object? failure) {
  if (failure is String) {
    return failure.trim() != forbiddenFailureMessage;
  }
  if (failure is ApiException && failure.code == 'REPLAY_RESULT_UNAVAILABLE') {
    return false;
  }
  return failure is! ApiException ||
      !{
        ApiFailureKind.forbidden,
        ApiFailureKind.unauthenticated,
        ApiFailureKind.validation,
        ApiFailureKind.conflict,
        ApiFailureKind.cancelled,
      }.contains(failure.kind);
}

/// Like [failureMessage], but keeps the server's own Persian sentence for
/// validation and conflict answers (HTTP 417 / 409 from `frappe.throw`), so a
/// form can tell the user exactly what to fix.
String failureDetail(Object? failure) {
  if (failure is ApiException &&
      (failure.kind == ApiFailureKind.validation ||
          failure.kind == ApiFailureKind.conflict) &&
      failure.message.trim().isNotEmpty) {
    return failure.message.trim();
  }
  return failureMessage(failure);
}

/// The server's own sentence, shown only when it is written for the user —
/// i.e. it contains at least one Persian/Arabic letter (U+0600–U+06FF).
/// Otherwise [fallback] is returned, so an English-only server sentence never
/// reaches the screen. Applied at the source (where a validation
/// [ApiException] is built from a server sentence) so every direct `e.message`
/// use downstream is safe.
String persianOrFallback(String? text, String fallback) {
  final message = text ?? '';
  return RegExp(r'[؀-ۿ]').hasMatch(message) ? message : fallback;
}
