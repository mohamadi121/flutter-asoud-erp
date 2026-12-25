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
    if (identity == null || records == null) return page;
    return _DossierScope(profile: identity, repository: records, child: page);
  }));
}

class _DossierIdentityHeader extends StatelessWidget {
  const _DossierIdentityHeader(
      {required this.profile, required this.repository});

  final Map<String, dynamic> profile;
  final PersonnelRepository repository;

  @override
  Widget build(BuildContext context) {
    final job = _jobOf(profile, '');
    final unit = _unitOf(profile, '');
    final subtitle = [job, if (unit != job) unit]
        .where((value) => value.isNotEmpty)
        .join(' · ');
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          color: const Color(0xFFE8F2FD),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(spacing: 10, children: [
            _PersonnelPhoto(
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _ink,
                          fontSize: 13)),
                  if (subtitle.isNotEmpty)
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _ink, fontSize: 11)),
                  capValueText(_valueOf(profile, 'employee_code'),
                      maxLines: 1,
                      style: const TextStyle(color: _ink, fontSize: 11)),
                ])),
            Flexible(child: _collaborationStatus(profile)),
          ]),
        ));
  }
}
