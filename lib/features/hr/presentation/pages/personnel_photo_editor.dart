part of 'personnel_page.dart';

class PersonnelPortraitControls extends StatefulWidget {
  const PersonnelPortraitControls({
    required this.id, required this.photo, required this.repository,
    required this.canAdd, required this.canRemove, required this.onSaved,
    this.imagePicker, this.iconOnly = false, super.key,
  });
  final String id;
  final String? photo;
  final PersonnelRepository repository;
  final bool canAdd, canRemove;
  final VoidCallback onSaved;
  final ImagePicker? imagePicker;
  final bool iconOnly;

  @override
  State<PersonnelPortraitControls> createState() => _PersonnelPortraitControlsState();
}

class _PersonnelPortraitControlsState extends State<PersonnelPortraitControls> {
  var busy = false;

  Future<void> _run(Future<bool> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (await action() && mounted) widget.onSaved();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _remove(String photo) async {
    final confirmed = await showDialog<bool>(context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('حذف عکس فعلی؟'),
          content: const Text('عکس از سربرگ برداشته می‌شود؛ سابقهٔ پرونده باقی می‌ماند.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('حذف عکس')),
          ],
        ));
    if (!mounted || confirmed != true) return false;
    try {
      await widget.repository.removePortrait(widget.id, photo);
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('حذف عکس انجام نشد؛ ${failureDetail(error)}')));
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    if (!widget.canAdd && (!widget.canRemove || photo == null)) {
      return const SizedBox.shrink();
    }
    if (widget.iconOnly) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        if (widget.canAdd) IconButton(tooltip: photo == null ? 'افزودن عکس' : 'تعویض عکس',
          icon: const Icon(Icons.add_a_photo_outlined, size: 19),
          onPressed: busy ? null : () => _run(() =>
            _pickPersonnelPhoto(context, widget.repository, widget.id, widget.imagePicker))),
        if (photo != null && widget.canRemove) IconButton(tooltip: 'برداشتن عکس فعلی',
          icon: const Icon(Icons.delete_outline, size: 19),
          onPressed: busy ? null : () => _run(() => _remove(photo))),
      ]);
    }
    return Row(children: [
      if (widget.canAdd) Expanded(child: OutlinedButton(
        onPressed: busy ? null : () => _run(() =>
          _pickPersonnelPhoto(context, widget.repository, widget.id, widget.imagePicker)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          side: const BorderSide(color: Color(0xFFBFD1E7)),
        ),
        child: Text(photo == null ? 'افزودن عکس' : 'تعویض عکس',
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
      )),
      if (photo != null && widget.canRemove)
        IconButton(tooltip: 'برداشتن عکس فعلی',
          icon: const Icon(Icons.delete_outline, size: 18),
          onPressed: busy ? null : () => _run(() => _remove(photo))),
    ]);
  }
}

/// Reuse the HR portrait widget and server gates in the existing party form.
class PersonnelPortraitFormSection extends StatefulWidget {
  const PersonnelPortraitFormSection({required this.id, super.key});
  final String id;

  @override
  State<PersonnelPortraitFormSection> createState() => _PersonnelPortraitFormSectionState();
}

class _PersonnelPortraitFormSectionState extends State<PersonnelPortraitFormSection> {
  late final client = context.read<FrappeApiClient?>();
  PersonnelRepository? _owned;
  late final repository = context.read<PersonnelRepository?>() ??
      (client == null ? null : (_owned = PersonnelRepository(client!)));
  late Future<Map<String, dynamic>>? detail = _load();

  Future<Map<String, dynamic>>? _load() => client?.isAuthenticated == true
      ? repository?.detail(widget.id) : null;

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: detail,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final repo = repository;
      if (data == null || repo == null || data['offline'] == true ||
          client?.isAuthenticated != true ||
          (data['can_add_portrait'] != true && data['can_remove_portrait'] != true)) {
        return const SizedBox.shrink();
      }
      final photo = (data['profile'] as Map?)?['photo_record'] as String?;
      return Row(children: [
        _PersonnelPhoto(recordId: photo, repository: repo, size: 64, portrait: true),
        const SizedBox(width: 8),
        Expanded(child: PersonnelPortraitControls(
          id: widget.id, photo: photo, repository: repo,
          canAdd: data['can_add_portrait'] == true,
          canRemove: data['can_remove_portrait'] == true,
          onSaved: () => setState(() => detail = _load()),
        )),
      ]);
    },
  );
}

Future<bool> _pickPersonnelPhoto(
    BuildContext context,
    PersonnelRepository repository,
    String personId,
    ImagePicker? picker) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(
        leading: const Icon(Icons.photo_library_outlined),
        title: const Text('انتخاب از گالری'),
        onTap: () => Navigator.pop(sheet, ImageSource.gallery),
      ),
      ListTile(
        leading: const Icon(Icons.photo_camera_outlined),
        title: const Text('گرفتن عکس'),
        onTap: () => Navigator.pop(sheet, ImageSource.camera),
      ),
    ])),
  );
  if (source == null || !context.mounted) return false;
  try {
    final picked = await (picker ?? ImagePicker()).pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (picked == null || !context.mounted) return false;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return false;
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      try {
        if (!context.mounted) return false;
        return await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _PersonnelPhotoEditor(
                image: frame.image,
                repository: repository,
                personId: personId,
              ),
            ) ??
            false;
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'باز کردن عکس ممکن نشد. دسترسی دوربین یا فایل را بررسی کنید.')),
      );
    }
    return false;
  }
}

class _PersonnelPhotoEditor extends StatefulWidget {
  const _PersonnelPhotoEditor({
    required this.image,
    required this.repository,
    required this.personId,
  });
  final ui.Image image;
  final PersonnelRepository repository;
  final String personId;

  @override
  State<_PersonnelPhotoEditor> createState() => _PersonnelPhotoEditorState();
}

class _PersonnelPhotoEditorState extends State<_PersonnelPhotoEditor> {
  final _capture = GlobalKey();
  late final ui.Image _image;
  double zoom = 1;
  double _startZoom = 1;
  Offset offset = Offset.zero;
  Offset _lastTouch = Offset.zero;
  int turns = 0;
  bool busy = false;
  String? error;
  late String _requestId = _newRequestId();

  String _newRequestId() => 'portrait-${DateTime.now().microsecondsSinceEpoch}';

  @override
  void initState() {
    super.initState();
    _image = widget.image.clone();
  }

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  Size _fitted(double side) {
    final width = (turns.isEven ? _image.width : _image.height).toDouble();
    final height = (turns.isEven ? _image.height : _image.width).toDouble();
    final scale = side * zoom / (width < height ? width : height);
    return Size(width * scale, height * scale);
  }

  void _clamp(double side) {
    final size = _fitted(side);
    final x = ((size.width - side) / 2).clamp(0.0, double.infinity);
    final y = ((size.height - side) / 2).clamp(0.0, double.infinity);
    offset = Offset(offset.dx.clamp(-x, x), offset.dy.clamp(-y, y));
  }

  void _change(VoidCallback update, double side) => setState(() {
        update();
        _clamp(side);
        error = null;
        _requestId = _newRequestId();
      });

  Future<void> _save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final boundary =
          _capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image =
          await boundary.toImage(pixelRatio: 512 / boundary.size.width);
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw StateError('تصویر آماده نشد.');
        await widget.repository.savePortrait(
            widget.personId,
            base64Encode(
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes)),
            _requestId);
      } finally {
        image.dispose();
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          error =
              'ذخیره عکس تأیید نشد؛ اتصال و دسترسی را بررسی کنید یا دوباره تلاش کنید.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !busy,
        child: Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Color(0xFFBDD9FC))),
            child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(builder: (context, constraints) {
              final side = constraints.maxWidth.clamp(0.0, 250.0).toDouble();
              _clamp(side);
              final fitted = _fitted(side);
              final frame = turns.isEven ? fitted : fitted.flipped;
              return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      const Icon(Icons.photo_camera_outlined,
                          color: _blue, size: 18),
                      const Expanded(
                          child: Text('ویرایش و برش عکس',
                              textAlign: TextAlign.center)),
                      IconButton(
                          tooltip: 'انصراف از ویرایش عکس',
                          onPressed: busy ? null : () => Navigator.pop(context),
                          icon: const Icon(Icons.close)),
                    ]),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F2FD),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Center(
                          child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                            border: Border.all(color: _blue),
                            borderRadius: BorderRadius.circular(10)),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: GestureDetector(
                            onScaleStart: busy
                                ? null
                                : (event) {
                                    _startZoom = zoom;
                                    _lastTouch = event.localFocalPoint;
                                  },
                            onScaleUpdate: busy
                                ? null
                                : (event) => _change(() {
                                      zoom = (_startZoom * event.scale)
                                          .clamp(1.0, 4.0);
                                      offset +=
                                          event.localFocalPoint - _lastTouch;
                                      _lastTouch = event.localFocalPoint;
                                    }, side),
                            child: Stack(children: [
                              RepaintBoundary(
                                key: _capture,
                                child: SizedBox.square(
                                  dimension: side,
                                  child: ClipRect(
                                      child: OverflowBox(
                                    maxWidth: double.infinity,
                                    maxHeight: double.infinity,
                                    child: Transform.translate(
                                        offset: offset,
                                        child: RotatedBox(
                                          quarterTurns: turns,
                                          child: RawImage(
                                              image: _image,
                                              width: frame.width,
                                              height: frame.height,
                                              fit: BoxFit.fill),
                                        )),
                                  )),
                                )),
                              Positioned.fill(child: IgnorePointer(
                                child: Stack(children: [
                                  for (final fraction in [1 / 3, 2 / 3]) ...[
                                    Positioned(left: side * fraction, top: 0, bottom: 0,
                                      child: const ColoredBox(color: Color(0x66FFFFFF), child: SizedBox(width: 1))),
                                    Positioned(top: side * fraction, left: 0, right: 0,
                                      child: const ColoredBox(color: Color(0x66FFFFFF), child: SizedBox(height: 1))),
                                  ],
                                ]),
                              )),
                            ]),
                          ),
                        ),
                      )),
                    ),
                    const SizedBox(height: 8),
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('بزرگ‌نمایی'),
                          Text('${toPersianDigits((zoom * 100).round())}٪'),
                        ]),
                    Slider(
                        value: zoom,
                        min: 1,
                        max: 4,
                        onChanged: busy
                            ? null
                            : (value) => _change(() => zoom = value, side)),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      IconButton(
                          tooltip: 'چرخش ۹۰ درجه به راست',
                          onPressed: busy
                              ? null
                              : () => _change(() {
                                    turns = (turns + 1) % 4;
                                    offset = Offset.zero;
                                  }, side),
                          icon: const Icon(Icons.rotate_right)),
                      IconButton(
                          tooltip: 'چرخش ۹۰ درجه به چپ',
                          onPressed: busy
                              ? null
                              : () => _change(() {
                                    turns = (turns + 3) % 4;
                                    offset = Offset.zero;
                                  }, side),
                          icon: const Icon(Icons.rotate_left)),
                      IconButton(
                          tooltip: 'بازنشانی برش',
                          onPressed: busy
                              ? null
                              : () => _change(() {
                                    turns = 0;
                                    zoom = 1;
                                    offset = Offset.zero;
                                  }, side),
                          icon: const Icon(Icons.restart_alt)),
                    ]),
                    if (error != null)
                      Text(error!,
                          style: const TextStyle(color: AsoudColors.danger)),
                    FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF111111)),
                      onPressed: busy ? null : _save,
                      child: Text(busy ? 'در حال ذخیره…' : 'تأیید و ذخیره عکس'),
                    ),
                  ]);
            }),
          ),
        )),
      );
}
