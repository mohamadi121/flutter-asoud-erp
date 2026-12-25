import 'package:flutter/material.dart';

/// Visual layout control; the caller owns the field model and its persistence.
class FieldSpanControl extends StatelessWidget {
  const FieldSpanControl(
      {required this.span, required this.onChanged, super.key});

  final int span;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final control = SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                  value: 1,
                  label: Text('نیم‌عرض', style: TextStyle(fontSize: 12))),
              ButtonSegment(
                  value: 2,
                  label: Text('تمام‌عرض', style: TextStyle(fontSize: 12))),
            ],
            selected: {span == 1 ? 1 : 2},
            onSelectionChanged: (selection) => onChanged(selection.first),
            style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          );
          return Row(
            children: [
              const Expanded(
                child: Text('چیدمان فیلد',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1E293B),
                    )),
              ),
              if (constraints.maxWidth >= 280)
                control
              else
                Flexible(
                    child: FittedBox(fit: BoxFit.scaleDown, child: control)),
            ],
          );
        },
      );
}
