import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

const kCardAspect = 1.586;

/// Realistic front of a card. Pure widget – everything scales from the width.
class CardFront extends StatelessWidget {
  final CardItem card;
  final bool selected;
  final bool compact; // when partially covered: only draw the top band details
  const CardFront({super.key, required this.card, this.selected = false, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final t = resolveTheme(card);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final u = w / 340; // design unit
      final fg = t.text;
      final sub = fg.withValues(alpha: .72);
      return AspectRatio(
        aspectRatio: kCardAspect,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22 * u),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: t.colors),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: .55), blurRadius: 24 * u, offset: Offset(0, 10 * u)),
              if (selected) BoxShadow(color: C.gold.withValues(alpha: .35), blurRadius: 22 * u, spreadRadius: 1),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22 * u),
            child: Stack(fit: StackFit.expand, children: [
              // soft colour blooms for depth
              Positioned(right: -w * .25, top: -w * .3, child: _Bloom(t.colors[1].withValues(alpha: .55), w * .8)),
              Positioned(left: -w * .3, bottom: -w * .35, child: _Bloom(t.colors.last.withValues(alpha: .6), w * .75)),
              CustomPaint(painter: TexturePainter(t.texture, t.dark)),
              // metallic sheen
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, stops: const [0, .38, .5, .62, 1], colors: [
                    Colors.white.withValues(alpha: .22), Colors.white.withValues(alpha: .02), Colors.white.withValues(alpha: .09),
                    Colors.white.withValues(alpha: 0), Colors.black.withValues(alpha: .25)]),
                ),
              ),
              // fine light rim
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22 * u),
                  border: Border.all(color: Colors.white.withValues(alpha: t.dark ? .16 : .35), width: 1),
                ),
              ),
              // selected: refined metallic border
              if (selected)
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22 * u),
                    border: Border.all(color: const Color(0xFFEBD3A0).withValues(alpha: .9), width: 1.6),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(22 * u, 18 * u, 22 * u, 18 * u),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(card.bank.isEmpty ? 'BANK' : card.bank.toUpperCase(),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'Inter', color: fg, fontSize: 13 * u, fontWeight: FontWeight.w800, letterSpacing: 1.4 * u)),
                        SizedBox(height: 2 * u),
                        Text(card.product.isEmpty ? (card.kind == CardKind.credit ? 'Credit Card' : 'Debit Card') : card.product,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', color: sub, fontSize: 11 * u, fontWeight: FontWeight.w500)),
                      ]),
                    ),
                    if (card.status != CardStatus.active) _StatusPill(card.status, u),
                    SizedBox(width: 6 * u),
                    _KindPill(card.kind == CardKind.credit ? 'CREDIT' : 'DEBIT', fg, u),
                  ]),
                  SizedBox(height: 14 * u),
                  Row(children: [
                    _Chip(u: u, light: !t.dark),
                    SizedBox(width: 12 * u),
                    Icon(Icons.contactless_outlined, color: fg.withValues(alpha: .85), size: 24 * u),
                  ]),
                  const Spacer(),
                  Text('•••• •••• •••• ${card.last4.isEmpty ? '0000' : card.last4}',
                      style: TextStyle(fontFamily: 'Inter', color: fg, fontSize: 19 * u, fontWeight: FontWeight.w600, letterSpacing: 2.2 * u,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          shadows: [Shadow(color: Colors.black.withValues(alpha: .35), blurRadius: 3, offset: const Offset(0, 1))])),
                  SizedBox(height: 10 * u),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(card.holder.isEmpty ? 'CARDHOLDER' : card.holder.toUpperCase(),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'Inter', color: fg, fontSize: 11.5 * u, fontWeight: FontWeight.w600, letterSpacing: 1 * u)),
                        if (card.showExpiry)
                          Text('VALID THRU  ${card.expMonth.toString().padLeft(2, '0')}/${(card.expYear % 100).toString().padLeft(2, '0')}',
                              style: TextStyle(
                                  fontFamily: 'Inter',
                                  color: card.isExpired ? const Color(0xFFFF8A8A) : (card.expiringSoon ? const Color(0xFFFFD27A) : sub),
                                  fontSize: 9.5 * u,
                                  fontWeight: card.expiringSoon || card.isExpired ? FontWeight.w800 : FontWeight.w500,
                                  letterSpacing: .8 * u)),
                      ]),
                    ),
                    NetworkMark(card.network, u: u, color: fg),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

class _Bloom extends StatelessWidget {
  final Color c;
  final double s;
  const _Bloom(this.c, this.s);
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)]))),
      );
}

class _KindPill extends StatelessWidget {
  final String text;
  final Color fg;
  final double u;
  const _KindPill(this.text, this.fg, this.u);
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 7 * u, vertical: 3 * u),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: fg.withValues(alpha: .45), width: .8), color: fg.withValues(alpha: .08)),
        child: Text(text, style: TextStyle(fontFamily: 'Inter', color: fg.withValues(alpha: .9), fontSize: 8 * u, fontWeight: FontWeight.w800, letterSpacing: 1.1 * u)),
      );
}

class _StatusPill extends StatelessWidget {
  final CardStatus s;
  final double u;
  const _StatusPill(this.s, this.u);
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8 * u, vertical: 3 * u),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: .45), borderRadius: BorderRadius.circular(20)),
        child: Text(s.name.toUpperCase(), style: TextStyle(color: Colors.white, fontSize: 8.5 * u, fontWeight: FontWeight.w800, letterSpacing: .8)),
      );
}

class _Chip extends StatelessWidget {
  final double u;
  final bool light;
  const _Chip({required this.u, required this.light});
  @override
  Widget build(BuildContext context) => Container(
        width: 40 * u, height: 30 * u,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6 * u),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF2DB9E), Color(0xFFC9A24F), Color(0xFFE8CD85)]),
          border: Border.all(color: const Color(0xFF8A6D2B).withValues(alpha: .6), width: .6),
        ),
        child: CustomPaint(painter: _ChipLines()),
      );
}

class _ChipLines extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = const Color(0xFF8A6D2B).withValues(alpha: .55)..strokeWidth = .8..style = PaintingStyle.stroke;
    c.drawLine(Offset(0, s.height / 2), Offset(s.width, s.height / 2), p);
    c.drawLine(Offset(s.width / 3, 0), Offset(s.width / 3, s.height), p);
    c.drawLine(Offset(s.width * 2 / 3, 0), Offset(s.width * 2 / 3, s.height), p);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .3, s.height * .25, s.width * .4, s.height * .5), const Radius.circular(3)), p);
  }

  @override
  bool shouldRepaint(_) => false;
}
