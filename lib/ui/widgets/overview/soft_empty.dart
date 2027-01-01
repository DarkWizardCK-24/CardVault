import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

class SoftEmpty extends StatelessWidget {
  final IconData icon;
  final String title, message;
  const SoftEmpty(this.icon, this.title, this.message, {super.key});
  @override
  Widget build(BuildContext context) => Glass(
        child: Row(children: [
          IconBadge(icon, color: C.violet),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: T.h3), Text(message, style: T.muted)])),
        ]),
      );
}
