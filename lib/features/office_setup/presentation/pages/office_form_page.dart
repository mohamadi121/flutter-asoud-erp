import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/widgets/app_fields.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../auth/presentation/pages/sign_out.dart';
import '../../../dashboard/presentation/pages/dashboard_page.dart';
import '../../domain/entities/office.dart';
import '../../domain/repositories/office_repository.dart';
import '../bloc/office_form_bloc.dart';

class OfficeFormPage extends StatelessWidget {
  const OfficeFormPage({
    required this.officeType,
    this.office,
    this.allowOfflinePreview = AppConfig.offlineDemoMode,
    this.onCreated,
    this.firstOffice = false,
    super.key,
  });
  final OfficeType officeType;
  final bool firstOffice;
  final Office? office;
  final bool allowOfflinePreview;

  /// Replaces the default "open the dashboard" step after a new office is
  /// saved. The first-login flow uses it to continue with the admin profile.
  final void Function(BuildContext context, Office office)? onCreated;
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (context) => OfficeFormBloc(
          officeType: officeType,
          repository: context.read<OfficeRepository>(),
          office: office,
          allowOfflinePreview: allowOfflinePreview,
          firstOffice: firstOffice,
        ),
        child: _OfficeFormView(editing: office != null, firstOffice: firstOffice,
            parentCompany: office?.parentCompany, onCreated: onCreated),
      );
}

class _OfficeFormView extends StatefulWidget {
  const _OfficeFormView({required this.editing, required this.firstOffice, this.parentCompany, this.onCreated});
  final bool editing;
  final bool firstOffice;
  final String? parentCompany;
  final void Function(BuildContext context, Office office)? onCreated;
  @override
  State<_OfficeFormView> createState() => _OfficeFormViewState();
}

class _OfficeFormViewState extends State<_OfficeFormView> {
  final _scrollController = ScrollController();
  bool _allowClose = false;
  bool _confirmingClose = false;
  late final OfficeFormState _initialState;
  Future<List<OfficeOrganization>>? _organizations;

  @override
  void initState() {
    super.initState();
    _initialState = context.read<OfficeFormBloc>().state;
    final repository = context.read<OfficeRepository>();
    if (!widget.editing && !widget.firstOffice && repository is OfficeOrganizationOptions) {
      _organizations = (repository as OfficeOrganizationOptions).officeOrganizations();
    }
  }

  bool _dirty(OfficeFormState state) {
    final a = state.inputValues, b = _initialState.inputValues;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return true;
    }
    return false;
  }
  static const _locations = {
    'تهران': ['تهران', 'ری', 'شمیرانات'],
    'اصفهان': ['اصفهان', 'کاشان', 'نجف‌آباد'],
    'فارس': ['شیراز', 'مرودشت', 'کازرون'],
    'خراسان رضوی': ['مشهد', 'نیشابور', 'سبزوار'],
    'آذربایجان شرقی': ['تبریز', 'مراغه', 'مرند'],
  };

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<OfficeFormBloc, OfficeFormState>(
        listenWhen: (a, b) => a.status != b.status || a.message != b.message,
        listener: (context, state) async {
          if (state.status == OfficeFormStatus.invalid) {
            _scrollController.animateTo(0,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOut);
          }
          if (state.message != null) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(state.message!),
                backgroundColor: state.status == OfficeFormStatus.failure
                    ? AsoudColors.warning
                    : null));
          }
          if ((state.status == OfficeFormStatus.success ||
                  state.status == OfficeFormStatus.offlinePreview) &&
              state.createdOffice != null) {
            if (widget.editing) {
              await _finishEditing(state.createdOffice!);
              return;
            }
            if (widget.onCreated != null &&
                state.status == OfficeFormStatus.success) {
              widget.onCreated!(context, state.createdOffice!);
              return;
            }
            final offline = state.status == OfficeFormStatus.offlinePreview;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute<void>(
                builder: (_) => DashboardPage(
                  office: state.createdOffice,
                  officeName: state.createdOffice!.companyId,
                  offlinePreview: offline,
                ),
              ),
              (route) => false,
            );
          }
        },
        builder: (context, state) => PopScope(
          canPop: _allowClose || (!_dirty(state) && state.status != OfficeFormStatus.submitting),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _cancel();
          },
          child: Scaffold(
            appBar: AsoudHeader(
              title: widget.editing ? 'ویرایش دفتر کار' : 'ایجاد دفتر کار',
              subtitle: widget.editing
                  ? 'ویرایش اطلاعات ثبت‌شدهٔ دفتر'
                  : 'تعریف یک دفتر کاری جدید',
              action: const AsoudIconBox(
                  icon: Icons.person_outline_rounded,
                  color: AsoudColors.primary),
            ),
            body: SafeArea(
              child: ListView(
                controller: _scrollController,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (!widget.editing)
                    Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                            onPressed:
                                state.status == OfficeFormStatus.submitting
                                    ? null
                                    : () => context
                                        .read<OfficeFormBloc>()
                                        .add(const OfficeSuggestionRequested()),
                            icon: const Icon(Icons.auto_awesome_outlined),
                            label: const Text('پیشنهاد اطلاعات نمونه'))),
                  _TypeSelector(value: state.officeType),
                  if (!widget.editing && !widget.firstOffice)
                    const Text('برای ثبت شعبه، جزئیات شرکت مربوط را باز کنید.'),
                  const SizedBox(height: 10),
                  _BaseSection(state: state, organizations: _organizations,
                    parentCompany: widget.parentCompany,
                    onRetryOrganizations: () {
                      final repository = context.read<OfficeRepository>() as OfficeOrganizationOptions;
                      setState(() => _organizations = repository.officeOrganizations());
                    }),
                  const SizedBox(height: 10),
                  _ContactSection(state: state, locations: _locations),
                  const SizedBox(height: 10),
                  _LogoSection(state: state, onPick: _pickLogo),
                  const SizedBox(height: 10),
                  _DescriptionSection(state: state),
                ],
              ),
            ),
            bottomNavigationBar: AsoudBottomActions(
              primaryLabel: state.status == OfficeFormStatus.submitting
                  ? 'در حال ارسال…'
                  : widget.editing ? 'ذخیرهٔ تغییرات' : 'ایجاد دفتر کار',
              onPrimary: state.status == OfficeFormStatus.submitting
                  ? null
                  : () => context
                      .read<OfficeFormBloc>()
                      .add(const OfficeFormSubmitted()),
              secondaryLabel: 'انصراف',
              onSecondary: state.status == OfficeFormStatus.submitting ? null : _cancel,
            ),
          ),
        ),
      );

  Future<void> _pickLogo() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || file == null) {
      return;
    }
    final bytes = await file.readAsBytes();
    if (!mounted) {
      return;
    }
    if (bytes.length > 2 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('حجم لوگو باید کمتر از ۲ مگابایت باشد.')));
      return;
    }
    context
        .read<OfficeFormBloc>()
        .add(OfficeLogoChanged(name: file.name, bytes: bytes));
  }

  Future<void> _finishEditing(Office office) async {
    setState(() => _allowClose = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop(office);
  }

  Future<void> _cancel() async {
    final state = context.read<OfficeFormBloc>().state;
    if (_confirmingClose || state.status == OfficeFormStatus.submitting) return;
    _confirmingClose = true;
    final root = !Navigator.of(context).canPop();
    try {
      if (_dirty(state) || root) {
        final leave = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(widget.editing
                  ? 'انصراف از ویرایش دفتر؟'
                  : 'انصراف از ایجاد دفتر؟'),
              content: Text(root && !widget.editing
                  ? 'دفتر ایجاد نمی‌شود و به صفحه ورود برمی‌گردید. اطلاعات ثبت‌نشده کنار گذاشته می‌شوند.'
                  : 'اطلاعات واردشده ذخیره نشده‌اند.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false),
                    child: const Text('ادامه ویرایش')),
                FilledButton(onPressed: () => Navigator.pop(c, true),
                    child: Text(root ? 'خروج از حساب' : 'خروج')),
              ],
            ));
        if (leave != true || !mounted) return;
      }
      setState(() => _allowClose = true);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      if (root) {
        await signOutToLogin(context);
      } else {
        Navigator.of(context).pop();
      }
    } finally {
      _confirmingClose = false;
    }
  }
}

class _TypeSelector extends StatelessWidget {
  const _TypeSelector({required this.value});
  final OfficeType value;
  @override
  Widget build(BuildContext context) => Container(
        height: 48,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AsoudColors.border),
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          _item(context, OfficeType.personal, 'شخص حقیقی',
              Icons.person_outline_rounded),
          _item(
              context, OfficeType.legal, 'شخص حقوقی', Icons.apartment_outlined),
        ]),
      );
  Widget _item(
      BuildContext context, OfficeType type, String label, IconData icon) {
    final selected = type == value;
    return Expanded(
        child: InkWell(
      key: ValueKey('office-type-${type.name}'),
      onTap: () => context.read<OfficeFormBloc>().add(OfficeTypeChanged(type)),
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
          constraints: const BoxConstraints.expand(),
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
              color: selected ? AsoudColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(9)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon,
                size: 20, color: selected ? Colors.white : AsoudColors.text),
            const SizedBox(width: 7),
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AsoudColors.text))
          ])),
    ));
  }
}

class _BaseSection extends StatelessWidget {
  const _BaseSection({required this.state, this.organizations, this.parentCompany,
    required this.onRetryOrganizations});
  final OfficeFormState state;
  final String? parentCompany;
  final Future<List<OfficeOrganization>>? organizations;
  final VoidCallback onRetryOrganizations;
  @override
  Widget build(BuildContext context) {
    final legal = state.officeType == OfficeType.legal;
    return _SectionCard(
        number: '۱',
        title: 'اطلاعات پایه',
        icon: Icons.badge_outlined,
        children: [
          _field(context, 'officeName', 'نام دفتر *', state.officeName),
          const SizedBox(height: 8),
          _ResponsivePair(
              children: legal
                  ? [
                      _field(context, 'registrationNumber', 'شماره ثبت',
                          state.registrationNumber,
                          numeric: true),
                      _field(
                          context, 'nationalId', 'شناسه ملی', state.nationalId,
                          numeric: true, maxLength: 11),
                    ]
                  : [
                      _field(context, 'ownerFullName',
                          'نام و نام خانوادگی صاحب دفتر', state.ownerFullName),
                      _field(
                          context, 'nationalId', 'شماره ملی', state.nationalId,
                          numeric: true, maxLength: 10),
                    ]),
          const SizedBox(height: 8),
          _select(
              context,
              legal ? 'companyType' : 'activityType',
              legal ? 'نوع شرکت' : 'نوع فعالیت',
              legal ? state.companyType : state.activityType,
              legal
                  ? const ['سهامی خاص', 'مسئولیت محدود', 'تعاونی', 'مؤسسه']
                  : const ['خدماتی', 'بازرگانی', 'تولیدی', 'پیمانکاری']),
          CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              value: state.hasIndependentPersonality,
              onChanged: (v) => context
                  .read<OfficeFormBloc>()
                  .add(OfficeFieldChanged('independent', v ?? false)),
              title: Text(
                  legal
                      ? 'این دفتر شخصیت حقوقی مستقل دارد'
                      : 'این دفتر شخصیت مستقل دارد',
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700)),
              subtitle: const Text(
                  'در صورت استقلال، اطلاعات مالی دفتر جداگانه نگهداری می‌شود.',
                  style: TextStyle(fontSize: 9))),
          if (parentCompany case final parent?)
            Text('گروه بالادستی: $parent')
          else if (organizations == null)
            _select(
              context,
              'parentOffice',
              legal ? 'شرکت بالادستی' : 'دفتر بالادستی',
              state.parentOffice,
              const ['ندارد'],
              required: false),
          if (organizations != null)
            FutureBuilder<List<OfficeOrganization>>(
              future: organizations,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return TextButton.icon(
                    onPressed: onRetryOrganizations,
                    icon: const Icon(Icons.refresh),
                    label: const Text('دریافت سازمان‌های بالادستی؛ تلاش دوباره'),
                  );
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final options = snapshot.data!.map((entry) => entry.id).toList();
                return _select(context, 'parentOffice', 'گروه شرکت‌های بالادستی',
                    state.parentOffice, ['ندارد', ...options], required: false,
                    labels: {for (final entry in snapshot.data!) entry.id: entry.label});
              },
            ),
        ]);
  }
}

class _ContactSection extends StatelessWidget {
  const _ContactSection({required this.state, required this.locations});
  final OfficeFormState state;
  final Map<String, List<String>> locations;
  @override
  Widget build(BuildContext context) => _SectionCard(
          number: '۲',
          title: 'اطلاعات تماس و نشانی',
          icon: Icons.location_on_outlined,
          children: [
            _ResponsivePair(children: [
              _field(context, 'phone', 'شماره موبایل', state.phone,
                  numeric: true, maxLength: 11),
              _field(context, 'email', 'ایمیل', state.email,
                  keyboard: TextInputType.emailAddress)
            ]),
            const SizedBox(height: 8),
            _field(context, 'landline', 'تلفن ثابت (اختیاری)', state.landline,
                numeric: true, maxLength: 11),
            const SizedBox(height: 8),
            _field(context, 'website', 'وب‌سایت (اختیاری)', state.website,
                keyboard: TextInputType.emailAddress),
            const SizedBox(height: 8),
            _ResponsivePair(children: [
              _select(context, 'province', 'استان', state.province,
                  locations.keys.toList()),
              _select(context, 'city', 'شهر', state.city,
                  locations[state.province] ?? const [],
                  enabled: state.province.isNotEmpty)
            ]),
            const SizedBox(height: 8),
            _field(context, 'address', 'آدرس قانونی', state.address),
            const SizedBox(height: 8),
            _field(context, 'postalCode', 'کد پستی', state.postalCode,
                numeric: true),
          ]);
}

class _LogoSection extends StatelessWidget {
  const _LogoSection({required this.state, required this.onPick});
  final OfficeFormState state;
  final VoidCallback onPick;
  @override
  Widget build(BuildContext context) => _SectionCard(
          number: '۳',
          title: 'بارگذاری لوگو',
          icon: Icons.image_outlined,
          children: [
            CustomPaint(
                painter: _DashedBorderPainter(),
                child: InkWell(
                    onTap: onPick,
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                        height: 86,
                        width: double.infinity,
                        child: state.logoBytes == null
                            ? const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                    Icon(Icons.add_photo_alternate_outlined,
                                        color: AsoudColors.primary),
                                    SizedBox(height: 5),
                                    Text('برای بارگذاری لوگو کلیک کنید',
                                        style: TextStyle(
                                            fontSize: 10,
                                            color: AsoudColors.primary,
                                            fontWeight: FontWeight.w700)),
                                    Text('PNG یا JPG، حداکثر ۲ مگابایت',
                                        style: TextStyle(
                                            fontSize: 8,
                                            color: AsoudColors.muted))
                                  ])
                            : _LogoPreview(
                                bytes: state.logoBytes!,
                                name: state.logoName ?? 'logo')))),
          ]);
}

class _LogoPreview extends StatelessWidget {
  const _LogoPreview({required this.bytes, required this.name});
  final Uint8List bytes;
  final String name;
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child:
                Image.memory(bytes, width: 56, height: 56, fit: BoxFit.cover)),
        const SizedBox(width: 10),
        Flexible(
            child: Text(name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10))),
        IconButton(
            tooltip: 'حذف لوگو',
            onPressed: () =>
                context.read<OfficeFormBloc>().add(const OfficeLogoChanged()),
            icon: const Icon(Icons.delete_outline_rounded,
                color: AsoudColors.danger))
      ]);
}

class _DescriptionSection extends StatelessWidget {
  const _DescriptionSection({required this.state});
  final OfficeFormState state;
  @override
  Widget build(BuildContext context) => _SectionCard(
          number: '۴',
          title: 'توضیحات',
          icon: Icons.description_outlined,
          children: [
            _field(context, 'description', 'توضیحات خود را وارد کنید…',
                state.description,
                maxLines: 4, maxLength: 500)
          ]);
}

class _SectionCard extends StatelessWidget {
  const _SectionCard(
      {required this.number,
      required this.title,
      required this.icon,
      required this.children});
  final String number, title;
  final IconData icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(10),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              AsoudIconBox(icon: icon, color: AsoudColors.primary, size: 28),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '$number. $title',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            ]),
            const SizedBox(height: 10),
            ...children
          ])));
}

class _ResponsivePair extends StatelessWidget {
  const _ResponsivePair({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 320
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: children[0]),
              const SizedBox(width: 8),
              Expanded(child: children[1])
            ])
          : Column(
              children: [children[0], const SizedBox(height: 8), children[1]]));
}

Widget _field(BuildContext context, String key, String label, String value,
        {bool numeric = false,
        TextInputType? keyboard,
        int maxLines = 1,
        int? maxLength}) {
  final state = context.watch<OfficeFormBloc>().state;
  final type = keyboard ??
      (numeric
          ? TextInputType.number
          : maxLines > 1
              ? TextInputType.multiline
              : TextInputType.text);
  return AppTextField(
    key: ValueKey('office-$key-${state.suggestionRevision}'),
    initialValue: value,
    label: label,
    required: label.endsWith(' *'),
    maxLines: maxLines,
    maxLength: maxLength,
    keyboardType: type,
    inputFormatters: numeric ? [FilteringTextInputFormatter.allow(
      RegExp('[0-9۰-۹٠-٩]'))] : null,
    hintLocales: numeric || keyboard != null
        ? const [Locale('en')] : const [Locale('fa', 'IR')],
    enabled: state.status != OfficeFormStatus.submitting,
    ltr: type == TextInputType.emailAddress ||
        type == TextInputType.url ||
        type == TextInputType.number,
    textInputAction:
        maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
    errorText: state.errors[key],
    counterText: maxLength == null ? null : '',
    onChanged: (v) =>
        context.read<OfficeFormBloc>().add(OfficeFieldChanged(key, v)),
  );
}

Widget _select(BuildContext context, String key, String label, String value,
        List<String> items,
        {bool required = true, bool enabled = true, Map<String, String> labels = const {}}) {
  final current = items.contains(value) ? value : '';
  return AppSelectField(
    key: ValueKey('office-$key-$value'),
    label: label,
    value: current,
    displayValue: current.isEmpty ? null : labels[current] ?? current,
    hint: 'انتخاب کنید',
    required: required,
    enabled: enabled,
    errorText: context.watch<OfficeFormBloc>().state.errors[key],
    onPick: enabled
        ? () => showAppOptionSheet(context,
            title: label,
            current: current,
            options: [for (final v in items) AppOption(v, labels[v] ?? v)])
        : null,
    onChanged: (v) =>
        context.read<OfficeFormBloc>().add(OfficeFieldChanged(key, v)),
  );
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFBFD2F5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(10)));
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
