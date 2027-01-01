import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';

/// Small shield line that says how something is protected.
class SecureNote extends StatelessWidget {
  final String text;
  const SecureNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.shield_outlined, size: 14, color: C.teal),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: T.caption.copyWith(color: C.teal.withValues(alpha: .9), letterSpacing: .1))),
      ]);
}
