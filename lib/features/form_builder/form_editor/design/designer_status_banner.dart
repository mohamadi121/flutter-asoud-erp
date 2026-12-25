import 'package:flutter/material.dart';

/// Presentation only: callers own validation, network state and persistence.
class DesignerStatusBanner extends StatelessWidget {
  const DesignerStatusBanner(this.text, {required this.isError, super.key});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: isError ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isError ? const Color(0xFFFECACA) : const Color(0xFFBBF7D0),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isError ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
            fontSize: 12,
          ),
        ),
      );
}
