import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Small helper used in lists.
class MiniCard extends StatelessWidget {
  final CardItem card;
  final double width;
  const MiniCard(this.card, {super.key, this.width = 64});
  @override
  Widget build(BuildContext context) {
    final t = resolveTheme(card);
    return Container(
      width: width, height: width / kCardAspect,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(width * .09),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: t.colors)),
      alignment: Alignment.bottomLeft, padding: EdgeInsets.all(width * .08),
      child: Text(card.last4, style: TextStyle(color: t.text.withValues(alpha: .85), fontSize: width * .15, fontWeight: FontWeight.w700)),
    );
  }
}
