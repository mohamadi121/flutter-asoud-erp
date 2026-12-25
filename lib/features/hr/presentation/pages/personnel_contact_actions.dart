part of 'personnel_page.dart';

const _contactFields = {
  'mobile',
  'phone',
  'secondary_phone',
  'email',
  'company_email',
  'website',
  'emergency_phone'
};

Uri? _contactUri(String field, String value) {
  if (field == 'email' || field == 'company_email') {
    return RegExp(r'^[^\s@?]+@[^\s@?]+\.[^\s@?]+$').hasMatch(value)
        ? Uri(scheme: 'mailto', path: value)
        : null;
  }
  if (field == 'website') {
    final parsed =
        Uri.tryParse(value.contains('://') ? value : 'https://$value');
    return parsed != null &&
            {'http', 'https'}.contains(parsed.scheme) &&
            parsed.host.isNotEmpty &&
            parsed.userInfo.isEmpty
        ? parsed
        : null;
  }
  final digits = toLatinDigits(value).replaceAll(RegExp(r'[\s()-]'), '');
  return RegExp(r'^\+?[0-9]{3,20}$').hasMatch(digits)
      ? Uri(scheme: 'tel', path: digits)
      : null;
}

Uri? _residenceMap(String latitude, String longitude) {
  final lat = double.tryParse(toLatinDigits(latitude));
  final lon = double.tryParse(toLatinDigits(longitude));
  if (lat == null ||
      lon == null ||
      !lat.isFinite ||
      !lon.isFinite ||
      lat.abs() > 90 ||
      lon.abs() > 180) {
    return null;
  }
  return Uri.https(
          'www.openstreetmap.org', '/', {'mlat': '$lat', 'mlon': '$lon'})
      .replace(fragment: 'map=17/$lat/$lon');
}

Future<void> _launchPersonnelUri(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } on PlatformException {
    // The target may be unavailable on this device.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:
            Text('برنامهٔ لازم برای باز کردن این پیوند در دستگاه پیدا نشد.')));
  }
}

Future<void> _copyPersonnelValue(BuildContext context, String value) async {
  try {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('کپی شد.')));
    }
  } on PlatformException {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('کپی انجام نشد.')));
    }
  }
}

class _PersonnelContactActions extends StatelessWidget {
  const _PersonnelContactActions(
      {required this.field,
      required this.label,
      required this.value,
      this.link});

  final String field, label, value;
  final Uri? link;

  @override
  Widget build(BuildContext context) {
    final target = link ??
        (_contactFields.contains(field) ? _contactUri(field, value) : null);
    return Wrap(spacing: 8, runSpacing: 4, children: [
      if (target != null)
        OutlinedButton.icon(
            icon: Icon(
                switch (target.scheme) {
                  'tel' => Icons.call_outlined,
                  'mailto' => Icons.mail_outline,
                  _ => field == 'map'
                      ? Icons.map_outlined
                      : Icons.open_in_new_outlined,
                },
                size: 17),
            label: Text(switch (target.scheme) {
              'tel' => 'تماس با $label',
              'mailto' => 'ارسال ایمیل',
              _ => field == 'map' ? 'نمایش موقعیت سکونت' : 'باز کردن وب‌سایت',
            }),
            onPressed: () => _launchPersonnelUri(context, target)),
      if (value.isNotEmpty)
        TextButton.icon(
            icon: const Icon(Icons.copy_outlined, size: 16),
            label: Text('کپی $label'),
            onPressed: () => _copyPersonnelValue(context, value)),
    ]);
  }
}
