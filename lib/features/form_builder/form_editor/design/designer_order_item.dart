import 'package:flutter/material.dart';

/// Shared ordering control. The caller owns whether and how to move an item.
class DesignerOrderItem extends PopupMenuItem<String> {
  const DesignerOrderItem.up({super.key})
      : super(value: 'up', child: const Row(children: [
          Icon(Icons.arrow_upward, size: 18), SizedBox(width: 8), Text('انتقال به بالا'),
        ]));

  const DesignerOrderItem.down({super.key})
      : super(value: 'down', child: const Row(children: [
          Icon(Icons.arrow_downward, size: 18), SizedBox(width: 8), Text('انتقال به پایین'),
        ]));
}
