part of 'organization_page.dart';

class _OrgSheetTheme extends StatelessWidget {
  const _OrgSheetTheme({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Theme(
      data: Theme.of(context).copyWith(
          scaffoldBackgroundColor: _orgCanvas,
          outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xff73777c),
                  side: const BorderSide(color: Color(0xffd9d9df)),
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 48))),
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xff191919),
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 48)))),
      child: child);
}

class _OrgPanel extends StatelessWidget {
  const _OrgPanel({required this.children, this.form = false, this.background});
  final List<Widget> children;
  final bool form;
  final Color? background;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(14),
      decoration: form ? _orgWhiteCard().copyWith(color: background,
          borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xff83aaff))) : _orgWhiteCard(),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: children));
}

class _OrgDetailPage extends StatelessWidget {
  const _OrgDetailPage(
      {required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: _orgCanvas,
      appBar: _OrganizationReferenceHeader(title: title, form: true),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
              padding: const EdgeInsets.all(20),
              decoration: _orgWhiteCard(),
              child: Row(children: [
                AsoudIconBox(
                    icon: Icons.inventory_2_outlined,
                    color: _orgAccents[0],
                    size: 52),
                const SizedBox(width: 14),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(context.read<OrganizationCubit>().company,
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: _orgInk)),
                      const SizedBox(height: 8),
                      const Text('مدیریت ساختار سازمانی',
                          style: TextStyle(
                              fontSize: 12, color: Color(0xff858b96))),
                    ])),
              ])),
        const SizedBox(height: 16),
        Container(
              padding: const EdgeInsets.all(16),
              decoration: _orgWhiteCard(),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children)),
        const SizedBox(height: 16),
        OutlinedButton(
            onPressed: () => Navigator.maybePop(context),
            child: const Text('بازگشت به ساختار سازمانی')),
        const _OrgTabFooter(),
      ]));
}

class _OrgDetailIdentity extends StatelessWidget {
  const _OrgDetailIdentity(
      {required this.title, required this.subtitle, this.position = false});
  final String title, subtitle;
  final bool position;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(children: [
        AsoudIconBox(
            icon: position ? Icons.work_outline : Icons.business_outlined,
            color: _orgAccents[position ? 1 : 0],
            size: 54),
        const SizedBox(width: 14),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 19, fontWeight: FontWeight.bold, color: _orgInk)),
          const SizedBox(height: 10),
          Text(subtitle,
              style: const TextStyle(
                  fontSize: 13, height: 1.8, color: Color(0xff777d87))),
        ])),
      ]));
}

class _OrgDetailSection extends StatelessWidget {
  const _OrgDetailSection({required this.title, this.onAdd, this.addKey, this.icon, this.color});
  final IconData? icon;
  final Color? color;
  final String title;
  final VoidCallback? onAdd;
  final Key? addKey;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(children: [
        if (icon != null) ...[
          AsoudIconBox(icon: icon!, color: color ?? _orgAccents[0], size: 30),
          const SizedBox(width: 8),
        ],
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.bold))),
        if (onAdd != null)
          OutlinedButton.icon(
              key: addKey,
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 20),
              label: const Text('افزودن')),
      ]));
}

class _OrgDetailRow extends StatelessWidget {
  const _OrgDetailRow(
      {required this.title, required this.onTap, this.position = false});
  final String title;
  final VoidCallback onTap;
  final bool position;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
          color: _orgTints[position ? 2 : 1],
          borderRadius: BorderRadius.circular(18),
          child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              leading: Icon(
                  position ? Icons.work_outline : Icons.business_outlined,
                  color: _orgAccents[position ? 2 : 1]),
              title: Text(title),
              trailing: const Icon(Icons.chevron_left, size: 20),
              onTap: onTap)));
}

class _OrgTabHeading extends StatelessWidget {
  const _OrgTabHeading(
      {required this.title,
      required this.action,
      required this.canManage,
      required this.onCreate});
  final String title, action;
  final bool canManage;
  final VoidCallback? onCreate;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _orgInk))),
        if (canManage) ...[
          const SizedBox(width: 8),
          FilledButton.icon(
              onPressed: onCreate,
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xff191919),
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(0, 48)),
              icon: const Icon(Icons.add, size: 19),
              label: Text(action, style: const TextStyle(fontSize: 12))),
        ],
      ]);
}

class _OrgTabFooter extends StatelessWidget {
  const _OrgTabFooter();
  @override
  Widget build(BuildContext context) => const Padding(
      padding: EdgeInsets.only(top: 14, bottom: 18),
      child: Column(children: [
        Divider(color: Color(0xffe6e6ed)),
        SizedBox(height: 18),
        Row(children: [
          Icon(Icons.info_outline, size: 15, color: Color(0xff858b96)),
          SizedBox(width: 8),
          Expanded(
              child: Text(
                  'اطلاعات واقعی سازمان؛ تغییرات پس از ثبت ذخیره می‌شوند.',
                  style: TextStyle(
                      fontSize: 10, height: 1.8, color: Color(0xff777d87))))
        ]),
      ]));
}

class _OrganizationUnitList extends StatefulWidget {
  const _OrganizationUnitList(
      {required this.units, required this.canManage, required this.onOpen});
  final List<Map<String, dynamic>> units;
  final bool canManage;
  final ValueChanged<Map<String, dynamic>> onOpen;
  @override
  State<_OrganizationUnitList> createState() => _OrganizationUnitListState();
}

class _OrganizationUnitListState extends State<_OrganizationUnitList> {
  String query = '';
  int view = 0;
  final path = <String>[];
  final collapsed = <String>{};

  void back() => setState(() {
        path.removeLast();
        query = '';
      });

  @override
  Widget build(BuildContext context) {
    final nav = OrganizationUnitNavigation(widget.units);
    final current = nav.byId(path.lastOrNull);
    final direct = <String?, List<Map<String, dynamic>>>{};
    for (final unit in widget.units) {
      final parent = nav.byId(unit['parent_department']?.toString());
      direct.putIfAbsent(parent?['name'] as String?, () => []).add(unit);
    }
    final matchedIds = widget.units
        .where((u) => organizationUnitLabel(u).contains(query))
        .map((unit) => unit['name'] as String)
        .toSet();
    final visibleIds = {
      for (final id in matchedIds)
        for (final ancestor in nav.path(id)) ancestor['name'],
    };
    final visible = <(Map<String, dynamic>, int)>[];
    final seen = <String>{};
    void walk(String? parent, int depth) {
      for (final unit in direct[parent] ?? const <Map<String, dynamic>>[]) {
        final id = unit['name'] as String;
        if (!seen.add(id) || !(view == 0 ? visibleIds : matchedIds).contains(id)) {
          continue;
        }
        visible.add((unit, depth));
        if (view == 0 && (query.isNotEmpty || !collapsed.contains(id))) {
          walk(id, depth + 1);
        }
      }
    }

    walk(view == 1 ? (current?['name'] as String?) : null, 0);
    return PopScope(
      canPop: view == 0 || path.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && view == 1 && path.isNotEmpty) back();
      },
      child: ListView(padding: const EdgeInsets.all(16), children: [
      _OrgTabHeading(
          title: 'واحدهای سازمانی',
          action: 'واحد جدید',
          canManage: widget.canManage,
          onCreate: () => _openOrganizationPage<bool>(
              context, const _OrganizationEditorPage(action: _OrgEdit.addUnit))),
      const SizedBox(height: 16),
      _OrgViewSwitch(value: view, onChanged: (value) => setState(() {
        view = value;
        query = '';
      })),
      const SizedBox(height: 12),
      TextField(
          key: ValueKey('org-unit-search-$view-${path.join('/')}'),
          onChanged: (value) => setState(() => query = value.trim()),
          decoration: InputDecoration(
              hintText: 'جست‌وجو در واحدها...',
              hintStyle:
                  const TextStyle(fontSize: 12, color: Color(0xff8b8d96)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              filled: false,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(color: Color(0xffd7d8df))),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(color: Color(0xffd7d8df))))),
      const SizedBox(height: 14),
      if (view == 1)
        Row(children: [
          if (path.isNotEmpty)
            IconButton(onPressed: back, tooltip: 'بازگشت به سطح قبل',
              icon: const Icon(Icons.arrow_forward_rounded)),
          Expanded(child: Text(current == null ? 'واحدهای اصلی'
              : 'زیرمجموعه‌های ${organizationUnitLabel(current)}',
            style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
      if (visible.isEmpty)
        Padding(
            padding: const EdgeInsets.all(20),
            child: Text(query.isEmpty
                ? (current == null ? 'هنوز واحدی تعریف نشده است.' : 'هنوز زیرواحدی تعریف نشده است.')
                : 'واحدی مطابق جست‌وجو یافت نشد.')),
      for (final (unit, depth) in visible)
        Padding(
            key: ValueKey('org-unit-tree-${unit['name']}'),
            padding: EdgeInsetsDirectional.only(
              start: depth.clamp(0, 4) * 8.0, bottom: 12),
            child: Container(
                decoration: _orgWhiteCard(),
                child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () {
                          if (view == 1 && (direct[unit['name']]?.isNotEmpty ?? false)) {
                            setState(() {
                              path.add(unit['name'] as String);
                              query = '';
                            });
                          } else {
                            widget.onOpen(unit);
                          }
                        },
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 22),
                            child: Row(children: [
                              AsoudIconBox(
                                  icon: Icons.business_outlined,
                                  color: _orgAccents[
                                      widget.units.indexOf(unit) %
                                          _orgAccents.length],
                                  size: 48),
                              const SizedBox(width: 14),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(organizationUnitLabel(unit),
                                        style: const TextStyle(
                                            fontSize: 16, color: _orgInk)),
                                    const SizedBox(height: 10),
                                    Text(
                                        'بالادستی: ${widget.units.where((u) => u['name'] == unit['parent_department']).map((u) => organizationUnitLabel(u)).firstOrNull ?? 'ریشه ساختار'}',
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xff777d87))),
                                    if (unit['disabled'] == 1)
                                      const Text('غیرفعال',
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: Color(0xff777d87))),
                                  ])),
                              if (view == 0 && (direct[unit['name']]?.isNotEmpty ?? false))
                                IconButton(
                                  tooltip: collapsed.contains(unit['name'])
                                      ? 'نمایش زیرواحدها' : 'بستن زیرواحدها',
                                  icon: Icon(collapsed.contains(unit['name'])
                                      ? Icons.chevron_left : Icons.expand_more),
                                  onPressed: query.isNotEmpty ? null : () => setState(() {
                                    final id = unit['name'] as String;
                                    if (!collapsed.add(id)) collapsed.remove(id);
                                  }),
                                )
                              else if (view == 1 && (direct[unit['name']]?.isNotEmpty ?? false))
                                IconButton(
                                  tooltip: 'جزئیات واحد',
                                  icon: const Icon(Icons.info_outline),
                                  onPressed: () => widget.onOpen(unit),
                                )
                              else const Icon(Icons.chevron_left,
                                  color: Color(0xffa0a4ad), size: 22),
                            ])))))),
      const _OrgTabFooter(),
    ]));
  }
}

class _OrganizationReferenceHeader extends StatelessWidget
    implements PreferredSizeWidget {
  const _OrganizationReferenceHeader(
      {this.title = 'ساختار سازمانی', this.form = false, this.compact = false});
  final String title;
  final bool form;
  final bool compact;
  @override
  Size get preferredSize => Size.fromHeight(compact ? 66 : 94);
  @override
  Widget build(BuildContext context) => SafeArea(
      bottom: false,
      child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 20, vertical: compact ? 8 : 12),
          child: Row(children: [
            AsoudIconBox(
                icon: Icons.account_tree_outlined,
                color: Color(0xff3778b7),
                size: compact ? 36 : 50),
            const SizedBox(width: 8),
            Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                  Flexible(
                      flex: 2,
                      child: Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: compact ? 16 : 20,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: _orgInk))),
                  SizedBox(height: 6),
                  Flexible(
                      child: Text('مدیریت ساختار | آسود ERP',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11,
                              height: 1.4,
                              color: Color(0xff777d87)))),
                ])),
            IconButton(
                tooltip: 'بازگشت',
                icon: Icon(
                    form
                        ? Icons.arrow_forward_rounded
                        : Icons.business_outlined,
                    color: Color(0xff9099a4),
                    size: 20),
                onPressed: () => Navigator.of(context).maybePop()),
          ])));
}

const _orgCanvas = Color(0xfff8f8fc);
const _orgInk = Color(0xff293956);
const _orgTints = [
  Color(0xffeaf2ff),
  Color(0xfff1eafb),
  Color(0xffe5f5ef),
  Color(0xfffff1e1),
  Color(0xffffece8)
];
const _orgAccents = [
  Color(0xff3679b5),
  Color(0xff8965af),
  Color(0xff348b76),
  Color(0xffb18443),
  Color(0xffba7063)
];

BoxDecoration _orgWhiteCard() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(22),
    border: Border.all(color: const Color(0xffe5e5eb)));
