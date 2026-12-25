import 'package:flutter/material.dart';

import 'editor_bottom_bar.dart';
import 'designer_header.dart';

/// Mobile designer frame. The caller retains its draft, validation and API.
class DesignerShell extends StatelessWidget {
  const DesignerShell({
    required this.title,
    required this.subtitle,
    required this.previewMode,
    required this.busy,
    required this.onBack,
    required this.onTogglePreview,
    required this.onSave,
    required this.body,
    this.showActions = true,
    super.key,
  });

  final String title, subtitle;
  final bool previewMode, busy;
  final bool showActions;
  final VoidCallback onBack, onTogglePreview, onSave;
  final Widget body;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          appBar: DesignerHeader(title: title, subtitle: subtitle,
            previewMode: previewMode, onTogglePreview: showActions ? onTogglePreview : null, onBack: onBack),
          body: AbsorbPointer(absorbing: busy, child: body),
          bottomNavigationBar: showActions ? EditorBottomBar(busy: busy, previewMode: previewMode,
            onTogglePreview: onTogglePreview, onSave: onSave) : null,
        ),
      );
}
