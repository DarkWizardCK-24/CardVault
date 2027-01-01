import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Back of the card: magnetic stripe, signature panel with a masked CVV box and support info.
/// The CVV is never drawn in clear text on the card art; it is revealed on the details screen.
class CardBack extends StatelessWidget {
  final CardItem card;
  const CardBack({super.key, required this.card});
  @override
  Widget build(BuildContext context) {
    final t = resolveTheme(card);
    return LayoutBuilder(builder: (context, box) {
      final u = box.maxWidth / 340;
      return AspectRatio(
        aspectRatio: kCardAspect,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22 * u),
            gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [t.colors[2], t.colors[0]]),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .5), blurRadius: 22 * u, offset: Offset(0, 10 * u))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22 * u),
            child: Stack(fit: StackFit.expand, children: [
              CustomPaint(painter: TexturePainter(t.texture, t.dark)),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(height: 24 * u),
                Container(height: 42 * u, color: Colors.black.withValues(alpha: .85)),
                Padding(
                  padding: EdgeInsets.fromLTRB(22 * u, 16 * u, 22 * u, 0),
                  child: Row(children: [
                    Expanded(
                      child: Container(
                        height: 30 * u, alignment: Alignment.centerLeft, padding: EdgeInsets.symmetric(horizontal: 10 * u),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: const LinearGradient(colors: [Color(0xFFF4F1E8), Color(0xFFE2DDCF)]),
                        ),
                        child: Text('Authorised signature', style: TextStyle(color: Colors.black54, fontSize: 10 * u, fontStyle: FontStyle.italic)),
                      ),
                    ),
                    SizedBox(width: 8 * u),
                    Container(
                      height: 30 * u, width: 58 * u, alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                      child: Text(card.cvv.isEmpty ? 'CVV' : '•' * card.cvv.length,
                          style: TextStyle(color: Colors.black87, fontSize: 12 * u, fontWeight: FontWeight.w800, letterSpacing: 2 * u, fontStyle: FontStyle.italic)),
                    ),
                  ]),
                ),
                const Spacer(),
                Padding(
                  padding: EdgeInsets.fromLTRB(22 * u, 0, 22 * u, 18 * u),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(card.support.isEmpty ? card.bank : 'Customer care: ${card.support}',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: t.text.withValues(alpha: .85), fontSize: 10.5 * u, fontWeight: FontWeight.w500)),
                    SizedBox(height: 4 * u),
                    Text('Your own record · not official bank artwork',
                        style: TextStyle(color: t.text.withValues(alpha: .55), fontSize: 8.5 * u, letterSpacing: .3)),
                  ]),
                ),
              ]),
            ]),
          ),
        ),
      );
    });
  }
}
