import '../../../core/utils/jalali_date.dart';
import 'secretariat_registers.dart';

final _outer = RegExp(
    r'^[ \u00a0\u1680\u2000-\u200a\u202f\u205f\u3000]+|[ \u00a0\u1680\u2000-\u200a\u202f\u205f\u3000]+$');
final _letters =
    RegExp(r'[A-Z0-9آابپتثجچحخدذرزژسشصضطظعغفقکگلمنوهیءأإؤئۀ]{1,10}');
const maximumNumberingStart = 999999999;

String trimRegisterInput(String value) => value.replaceAll(_outer, '');

String canonicalRegisterCode(String value) {
  const source = '۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩يىكabcdefghijklmnopqrstuvwxyz';
  const target = '01234567890123456789ییکABCDEFGHIJKLMNOPQRSTUVWXYZ';
  return trimRegisterInput(value).replaceAllMapped(
      RegExp('[$source]'), (match) => target[source.indexOf(match[0]!)]);
}

bool validNumberingMark(String mark) =>
    mark.isNotEmpty && _letters.matchAsPrefix(mark)?.end == mark.length;

int? parseNumberingStart(String raw) {
  final text = toLatinDigits(raw);
  if (text.length > 12 ||
      RegExp(r'[0-9]+').matchAsPrefix(text)?.end != text.length) {
    return null;
  }
  final parsed = int.tryParse(text);
  return parsed != null && parsed > 0 && parsed <= maximumNumberingStart
      ? parsed
      : null;
}

List<String> numberingSamples(int year, NumberingValues values) => [
      for (var i = 0; i < 3 && values.start + i <= maximumNumberingStart; i++)
        [
          year.toString().padLeft(4, '0'),
          values.shared,
          values.mark,
          (values.start + i).toString().padLeft(values.width, '0')
        ].join(values.separator),
    ];
