part of 'personnel_page.dart';

class _DossierScope extends InheritedWidget {
  const _DossierScope(
      {required this.profile, required this.repository, required super.child});

  final Map<String, dynamic> profile;
  final PersonnelRepository repository;

  static _DossierScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_DossierScope>();

  @override
  bool updateShouldNotify(_DossierScope oldWidget) =>
      oldWidget.profile != profile || oldWidget.repository != repository;
}

Future<T?> _openDossierPage<T>(BuildContext context, Widget page,
    {Map<String, dynamic>? profile, PersonnelRepository? repository}) {
  final scope = _DossierScope.of(context);
  final identity = profile ?? scope?.profile;
  final records = repository ?? scope?.repository;
  return Navigator.push<T>(context, MaterialPageRoute<T>(builder: (_) {
    final child = ColoredBox(color: _canvas, child: SafeArea(top: false, child: page));
    if (identity == null || records == null) return child;
    return _DossierScope(profile: identity, repository: records, child: child);
  }));
}

String _dossierWorkplace(Map profile) {
  final company = '${profile['office_label'] ?? profile['company_name'] ??
      profile['company'] ?? profile['company_id'] ?? ''}'.trim();
  final parent = '${profile['organization_label'] ?? ''}'.trim();
  final branch = _valueOf(profile, 'branch', '');
  return [
    if (parent.isNotEmpty && parent != company && parent != branch) 'سازمان: $parent',
    if (company.isNotEmpty)
      branch.isEmpty || branch == company ? 'شرکت و محل خدمت: $company' : 'شرکت: $company',
    if (branch.isNotEmpty && branch != company) 'محل خدمت: $branch',
  ].join(' · ');
}

double _dossierIdentityHeight(BuildContext context) {
  final profile = _DossierScope.of(context)?.profile ?? const <String, dynamic>{};
  final lines = 2 + (_jobOf(profile, '').isNotEmpty ? 1 : 0) +
      (_positionOf(profile).isNotEmpty ? 1 : 0) +
      (_unitOf(profile, '').isNotEmpty ? 1 : 0) +
      (_dossierWorkplace(profile).isNotEmpty ? 2 : 0);
  return (12 + MediaQuery.textScalerOf(context).scale(17) * lines)
      .clamp(84.0, double.infinity).toDouble();
}

class _DossierAssignmentLines extends StatelessWidget {
  const _DossierAssignmentLines({required this.profile, this.compact = false});

  final Map<String, dynamic> profile;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final job = _jobOf(profile, '');
    final position = _positionOf(profile);
    final unit = _unitOf(profile, '');
    final workplace = _dossierWorkplace(profile);
    final style = TextStyle(color: _ink, fontSize: compact ? 11 : 12, height: compact ? 1.3 : null);
    Widget line(String value, {int maxLines = 1}) =>
        Text(value, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (job.isNotEmpty) line('عنوان شغلی: $job'),
        if (position.isNotEmpty) line('جایگاه: $position'),
        if (unit.isNotEmpty) line(compact ? 'واحد: $unit' : unit),
        if (workplace.isNotEmpty) line(workplace, maxLines: 2),
      ],
    );
  }
}

class _DossierIdentityHeader extends StatelessWidget {
  const _DossierIdentityHeader(
      {required this.profile, required this.repository, this.circularPhoto = false});

  final Map<String, dynamic> profile;
  final PersonnelRepository repository;
  final bool circularPhoto;

  @override
  Widget build(BuildContext context) {
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          color: const Color(0xFFE8F2FD),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(spacing: 10, children: [
            if (circularPhoto) ClipOval(child: _PersonnelPhoto(
                recordId: profile['photo_record'] as String?, repository: repository, size: 46))
            else _PersonnelPhoto(
                recordId: profile['photo_record'] as String?,
                repository: repository,
                size: 42,
                portrait: true),
            Expanded(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(_valueOf(profile, 'display_name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _ink,
                          height: 1.3,
                          fontSize: 13)),
                  _DossierAssignmentLines(profile: profile, compact: true),
                  capValueText(circularPhoto
                      ? personnelDisplayCode(profile['effective_personnel_number'] as String?) ?? 'شماره پرسنلی ثبت نشده'
                      : _valueOf(profile, 'employee_code'),
                      maxLines: 1,
                      style: const TextStyle(color: _ink, fontSize: 11, height: 1.3)),
                ])),
            ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: _collaborationStatus(profile)),
          ]),
        ));
  }
}
