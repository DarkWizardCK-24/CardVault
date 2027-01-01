import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// 3-D flip between front and back.
class FlipCard extends StatefulWidget {
  final CardItem card;
  final bool selected;
  const FlipCard({super.key, required this.card, this.selected = false});
  @override
  State<FlipCard> createState() => FlipCardState();
}

class FlipCardState extends State<FlipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeInOutCubicEmphasized);
  void flip() => _c.status == AnimationStatus.completed || _c.value > .5 ? _c.reverse() : _c.forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: flip,
        child: AnimatedBuilder(
          animation: _a,
          builder: (context, _) {
            final angle = _a.value * pi;
            final back = angle > pi / 2;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()..setEntry(3, 2, .0012)..rotateY(angle),
              child: back
                  ? Transform(alignment: Alignment.center, transform: Matrix4.rotationY(pi), child: CardBack(card: widget.card))
                  : CardFront(card: widget.card, selected: widget.selected),
            );
          },
        ),
      );
}
