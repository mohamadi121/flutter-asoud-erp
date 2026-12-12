import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_registers.dart';
import 'create_secretariat_register_page.dart';
import 'secretariat_form_widgets.dart';
import 'secretariat_register_details_page.dart';

const _title = 'دفاتر ثبت و شماره‌گذاری';
const _officeError =
    'دفتر جاری تغییر کرده است. از «دفترهای من» دوباره دفتر را انتخاب کنید.';
const _searchHint = 'جست‌وجوی نام یا کد دفتر ثبت...';

class SecretariatRegistersPage extends StatefulWidget {
  const SecretariatRegistersPage({
    required this.company,
    required this.secretariatId,
    required this.title,
    required this.repository,
    this.currentOffice,
    this.initialType = RegisterType.all,
    this.showNumberingHint = false,
    super.key,
  });
  final String company, secretariatId, title;
  final SecretariatRegistersRepository repository;
  final ValueListenable<String>? currentOffice;
  final RegisterType initialType;
  final bool showNumberingHint;

  @override
  State<SecretariatRegistersPage> createState() =>
      _SecretariatRegistersPageState();
}

class _SecretariatRegistersPageState extends State<SecretariatRegistersPage> {
  final search = TextEditingController();
  final scroll = ScrollController();
  RegisterStatus status = RegisterStatus.all;
  late RegisterType type = widget.initialType;
  SecretariatRegisterPageData? page;
  List<SecretariatRegister> rows = [];
  Timer? debounce;
  Object? failure;
  bool loading = true, paging = false, routeOpen = false;
  int ticket = 0, contextRevision = 0;

  bool get current =>
      widget.currentOffice == null ||
      widget.currentOffice!.value == widget.company;

  @override
  void initState() {
    super.initState();
    widget.currentOffice?.addListener(reset);
    unawaited(load());
  }

  @override
  void didUpdateWidget(covariant SecretariatRegistersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentOffice != widget.currentOffice) {
      oldWidget.currentOffice?.removeListener(reset);
      widget.currentOffice?.addListener(reset);
    }
    if (oldWidget.company != widget.company ||
        oldWidget.secretariatId != widget.secretariatId ||
        oldWidget.initialType != widget.initialType ||
        oldWidget.currentOffice != widget.currentOffice ||
        oldWidget.repository != widget.repository) {
      reset();
    }
  }

  @override
  void dispose() {
    widget.currentOffice?.removeListener(reset);
    debounce?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void reset() {
    ++ticket;
    ++contextRevision;
    debounce?.cancel();
    setState(() {
      page = null;
      rows = [];
      search.clear();
      status = RegisterStatus.all;
      type = widget.initialType;
      loading = true;
      paging = false;
      failure = null;
    });
    if (current) unawaited(load());
  }

  Future<void> load({bool more = false, bool preserve = false}) async {
    if (!current || (more && (page?.next == null || loading || paging))) return;
    debounce?.cancel();
    final serial = ++ticket;
    final start = more ? page!.next! : 0;
    final count = preserve ? rows.length : 0;
    final offset = preserve && scroll.hasClients ? scroll.offset : null;
    setState(() {
      loading = !more;
      paging = more;
      if (!more && !preserve) rows = [];
      failure = null;
    });
    try {
      final result = await widget.repository.registers(
          widget.company, widget.secretariatId,
          status: status, type: type, search: search.text.trim(), start: start);
      if (!mounted || !current || serial != ticket) return;
      final items = [...result.items];
      var latest = result;
      while (items.length < count && latest.next != null) {
        latest = await widget.repository.registers(
            widget.company, widget.secretariatId,
            status: status,
            type: type,
            search: search.text.trim(),
            start: latest.next!);
        if (!mounted || !current || serial != ticket) return;
        items.addAll(latest.items);
      }
      setState(() {
        page = latest;
        rows = [if (more) ...rows, ...items];
      });
      if (offset != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && serial == ticket && scroll.hasClients) {
            scroll.jumpTo(offset.clamp(0.0, scroll.position.maxScrollExtent));
          }
        });
      }
    } catch (error) {
      if (!mounted || !current || serial != ticket) return;
      setState(() {
        failure = error;
        if (!more || !failureCanRetry(error)) {
          page = null;
          rows = [];
        }
      });
    } finally {
      if (mounted && serial == ticket) setState(() => loading = paging = false);
    }
  }

  void searchChanged(String _) {
    ++ticket;
    debounce?.cancel();
    setState(() {
      rows = [];
      loading = true;
      paging = false;
      failure = null;
    });
    debounce =
        Timer(const Duration(milliseconds: 300), () => unawaited(load()));
  }

  Future<void> chooseType() async {
    final revision = contextRevision;
    final result = await showModalBottomSheet<RegisterType>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => _TypeFilter(type));
    if (!mounted ||
        !current ||
        revision != contextRevision ||
        result == null ||
        result == type) {
      return;
    }
    setState(() => type = result);
    await load();
  }

  Future<void> open({SecretariatRegister? register}) async {
    final header = page?.secretariat;
    if (header == null ||
        routeOpen ||
        !current ||
        (register == null && page?.canManage != true)) {
      return;
    }
    final office = widget.currentOffice;
    final repository = widget.repository;
    final revision = contextRevision;
    routeOpen = true;
    try {
      if (register == null) {
        if (repository is! SecretariatRegisterCreateRepository) return;
        final result = await Navigator.of(context)
            .push<SecretariatRegister>(MaterialPageRoute(
                builder: (_) => CreateSecretariatRegisterPage(
                      header: header,
                      repository:
                          repository as SecretariatRegisterCreateRepository,
                      currentOffice: office,
                    )));
        if (mounted &&
            current &&
            revision == contextRevision &&
            result != null) {
          clearFilters();
          if (scroll.hasClients) scroll.jumpTo(0);
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('دفتر ثبت با موفقیت ایجاد شد.')));
        }
        return;
      }
      var edited = false;
      await Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => SecretariatRegisterDetailsPage(
              parent: header,
              id: register.id,
              repository: repository,
              currentOffice: office,
              onEdited: () => edited = true)));
      if (edited && mounted && current && revision == contextRevision) {
        await load(preserve: true);
      }
    } finally {
      routeOpen = false;
    }
  }

  void clearFilters() {
    setState(() {
      search.clear();
      status = RegisterStatus.all;
      type = RegisterType.all;
    });
    unawaited(load());
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = page;
    return _RegisterShell(
      title: _title,
      subtitle: current ? (snapshot?.secretariat.title ?? widget.title) : '',
      body: !current
          ? const ErrorState(failure: _officeError)
          : snapshot == null
              ? loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error(failure, load)
              : ListView.builder(
                  controller: scroll,
                  padding: const EdgeInsets.all(14),
                  itemCount: rows.length + 2,
                  itemBuilder: (_, index) {
                    if (index == 0) return heading(snapshot);
                    if (index <= rows.length) return _row(rows[index - 1]);
                    return tail(snapshot);
                  }),
    );
  }

  Widget heading(SecretariatRegisterPageData snapshot) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _secretariat(snapshot.secretariat),
          if (widget.showNumberingHint)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('یک دفتر ثبت را باز کنید؛ تنظیم شماره‌گذاری در جزئیات همان دفتر قرار دارد.'),
            ),
          Row(children: [
            for (final filter in RegisterStatus.values)
              Expanded(
                  child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _stat(filter, snapshot.counts[filter]!),
              )),
          ]),
          const SizedBox(height: 10),
          if (snapshot.canManage) ...[
            FilledButton.icon(
              style:
                  FilledButton.styleFrom(backgroundColor: AsoudColors.primary),
              onPressed: () => open(),
              icon: const Icon(Icons.library_add_outlined),
              label: const Text('ایجاد دفتر ثبت جدید'),
            ),
            const SizedBox(height: 8),
          ],
          Row(children: [
            Expanded(
                child: AppTextField(
              label: '',
              hint: _searchHint,
              controller: search,
              maxLength: 120,
              counterText: '',
              prefixIcon: const Icon(Icons.search),
              onChanged: searchChanged,
            )),
            const SizedBox(width: 6),
            IconButton.outlined(
                tooltip: 'فیلتر نوع دفتر ثبت',
                icon: const Icon(Icons.tune),
                onPressed: chooseType),
          ]),
          if (type != RegisterType.all)
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: InputChip(
                  label: Text(type.filterLabel),
                  onDeleted: () {
                    setState(() => type = RegisterType.all);
                    unawaited(load());
                  },
                )),
          const SizedBox(height: 9),
          Row(children: [
            const Icon(Icons.menu_book_outlined,
                color: AsoudColors.warning, size: 20),
            const SizedBox(width: 6),
            const Expanded(child: AsoudSectionTitle(title: 'فهرست دفاتر ثبت')),
            if (!loading)
              Text('${toPersianDigits(snapshot.total)} دفتر ثبت',
                  style:
                      const TextStyle(color: AsoudColors.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 6),
        ],
      );

  Widget _stat(RegisterStatus filter, int count) {
    final (icon, color) = switch (filter) {
      RegisterStatus.all => (Icons.local_library_outlined, AsoudColors.primary),
      RegisterStatus.active => (
          Icons.bookmark_added_outlined,
          AsoudColors.success
        ),
      RegisterStatus.inactive => (
          Icons.bookmark_remove_outlined,
          AsoudColors.warning
        ),
    };
    return Semantics(
        button: true,
        selected: filter == status,
        child: Material(
          color: color.withValues(alpha: .09),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                  color: filter == status ? color : AsoudColors.border)),
          child: InkWell(
            key: ValueKey('register-status-${filter.name}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              if (status == filter) return;
              setState(() => status = filter);
              unawaited(load());
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
              child: Column(children: [
                Icon(icon, color: color, size: 19),
                Text(toPersianDigits(count),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(filter.label, style: const TextStyle(fontSize: 12)),
              ]),
            ),
          ),
        ));
  }

  Widget _row(SecretariatRegister row) {
    final incoming = row.type == RegisterType.incoming;
    final color = incoming ? AsoudColors.success : AsoudColors.primary;
    return Card(
      color: Colors.white,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AsoudColors.border)),
      child: InkWell(
        onTap: () => open(register: row),
        child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              Row(children: [
                AsoudIconBox(
                    icon: incoming
                        ? Icons.mark_email_read_outlined
                        : Icons.send_outlined,
                    color: color),
                const SizedBox(width: 8),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(row.title,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(row.code,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              color: AsoudColors.muted, fontSize: 12)),
                    ])),
                const SizedBox(width: 6),
                _status(row.active),
              ]),
              const Divider(height: 18, color: AsoudColors.border),
              Row(children: [
                const Icon(Icons.layers_outlined,
                    size: 17, color: AsoudColors.purple),
                const SizedBox(width: 6),
                const Expanded(child: Text('نوع دفتر ثبت')),
                Text(row.type.label),
              ]),
              const SizedBox(height: 8),
              const Row(children: [
                Expanded(
                    child: Text('مشاهده مشخصات دفتر',
                        style: TextStyle(color: AsoudColors.primary))),
                Icon(Icons.chevron_left, color: AsoudColors.primary, size: 20),
              ]),
            ])),
      ),
    );
  }

  Widget tail(SecretariatRegisterPageData snapshot) {
    if (loading || paging) return const LinearProgressIndicator();
    if (failure != null) {
      return _error(failure, () => load(more: snapshot.next != null));
    }
    if (rows.isEmpty && snapshot.counts[RegisterStatus.all] == 0) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(children: [
          const AsoudIconBox(
              icon: Icons.menu_book_outlined,
              color: AsoudColors.warning,
              size: 52),
          const SizedBox(height: 10),
          const Text('هنوز دفتر ثبتی ایجاد نشده است',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
              snapshot.canManage
                  ? 'برای شروع تنظیمات ثبت رسمی مکاتبات، یک دفتر ثبت ایجاد کنید.'
                  : 'در حال حاضر دفتری برای مشاهده وجود ندارد.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AsoudColors.muted)),
          if (snapshot.canManage) ...[
            const SizedBox(height: 12),
            SizedBox(
                width: double.infinity,
                child: FilledButton(
                    onPressed: open,
                    child: const Text('ایجاد اولین دفتر ثبت'))),
          ],
        ]),
      );
    }
    if (rows.isEmpty) {
      return EmptyState(
        icon: Icons.search,
        title: 'دفتر ثبتی یافت نشد',
        description: 'عبارت جست‌وجو یا فیلترها را تغییر دهید.',
        primaryActionLabel: 'پاک کردن فیلترها',
        onPrimaryAction: clearFilters,
      );
    }
    if (snapshot.next != null) {
      return TextButton(
          onPressed: () => load(more: true),
          child: const Text('نمایش موارد بیشتر'));
    }
    return const SizedBox.shrink();
  }
}

Widget _error(Object? error, VoidCallback retry) => ErrorState(
      failure: failureDetail(error),
      onRetry: failureCanRetry(error) ? retry : null,
    );

Widget _status(bool active) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: active ? AsoudColors.successSurface : const Color(0xFFEFF1F4),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(active ? 'فعال' : 'غیرفعال',
          style: TextStyle(
              fontSize: 11,
              color: active ? AsoudColors.success : AsoudColors.muted)),
    );

Widget _secretariat(RegisterSecretariat value) => secretariatSection(
      value.title,
      Icons.domain_outlined,
      AsoudColors.primary,
      [
        Row(children: [
          Expanded(
              child: Text(value.code,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right)),
          _status(value.active),
        ]),
        const SizedBox(height: 6),
        Text(value.office),
      ],
    );

class _RegisterShell extends StatelessWidget {
  const _RegisterShell(
      {required this.title, required this.subtitle, required this.body});
  final String title, subtitle;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final header = AsoudHeader(
        title: title,
        subtitle: subtitle,
        action: const AsoudIconBox(
            icon: Icons.menu_book_outlined, color: AsoudColors.warning));
    return Scaffold(
      backgroundColor: AsoudColors.background,
      appBar: PreferredSize(
          preferredSize: header.preferredSize,
          child: DecoratedBox(
            decoration: const BoxDecoration(
                color: AsoudColors.surface,
                border: Border(bottom: BorderSide(color: AsoudColors.border))),
            child: header,
          )),
      body: SafeArea(top: false, child: body),
    );
  }
}

class _TypeFilter extends StatefulWidget {
  const _TypeFilter(this.initial);
  final RegisterType initial;
  @override
  State<_TypeFilter> createState() => _TypeFilterState();
}

class _TypeFilterState extends State<_TypeFilter> {
  late RegisterType selected = widget.initial;
  @override
  Widget build(BuildContext context) => SafeArea(
          child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                const Expanded(
                    child: AsoudSectionTitle(title: 'فیلتر نوع دفتر ثبت')),
                IconButton(
                    tooltip: 'بستن',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close)),
              ]),
              for (final value in RegisterType.values)
                Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Material(
                      color: selected == value
                          ? const Color(0xFFF0F7FF)
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                          side: BorderSide(
                              color: selected == value
                                  ? AsoudColors.primary
                                  : AsoudColors.border)),
                      child: ListTile(
                        dense: true,
                        selected: selected == value,
                        title: Text(value.filterLabel),
                        leading: Icon(
                            switch (value) {
                              RegisterType.all => Icons.menu_book_outlined,
                              RegisterType.incoming =>
                                Icons.mark_email_read_outlined,
                              RegisterType.outgoing => Icons.send_outlined,
                            },
                            color: value == RegisterType.incoming
                                ? AsoudColors.success
                                : AsoudColors.primary),
                        trailing: Icon(
                            selected == value
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            size: 19),
                        onTap: () => setState(() => selected = value),
                      ),
                    )),
              FilledButton(
                  onPressed: () => Navigator.pop(context, selected),
                  child: const Text('تأیید فیلتر')),
            ]),
      ));
}
