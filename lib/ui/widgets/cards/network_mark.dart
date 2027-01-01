import 'package:flutter/material.dart';

/// Network marks drawn as vector shapes (no bundled trademarked bitmaps).
class NetworkMark extends StatelessWidget {
  final String network;
  final double u;
  final Color color;
  const NetworkMark(this.network, {super.key, required this.u, required this.color});
  @override
  Widget build(BuildContext context) {
    switch (network) {
      case 'Mastercard':
        return SizedBox(
          width: 46 * u, height: 28 * u,
          child: Stack(children: [
            Positioned(left: 0, child: _Dot(const Color(0xFFEB001B), 28 * u)),
            Positioned(right: 0, child: _Dot(const Color(0xFFF79E1B).withValues(alpha: .92), 28 * u)),
          ]),
        );
      case 'Visa':
        return Text('VISA', style: TextStyle(fontFamily: 'Inter', fontStyle: FontStyle.italic, color: color, fontSize: 24 * u, fontWeight: FontWeight.w900, letterSpacing: -.5));
      case 'RuPay':
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Ru', style: TextStyle(fontFamily: 'Inter', fontStyle: FontStyle.italic, color: color, fontSize: 19 * u, fontWeight: FontWeight.w800)),
          Text('Pay', style: TextStyle(fontFamily: 'Inter', fontStyle: FontStyle.italic, color: const Color(0xFFFF9933), fontSize: 19 * u, fontWeight: FontWeight.w800)),
          Icon(Icons.arrow_right_alt_rounded, color: const Color(0xFF138808), size: 18 * u),
        ]);
      case 'American Express':
        return Container(
          padding: EdgeInsets.symmetric(horizontal: 6 * u, vertical: 3 * u),
          decoration: BoxDecoration(color: const Color(0xFF006FCF), borderRadius: BorderRadius.circular(3)),
          child: Text('AMEX', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12 * u, letterSpacing: 1)),
        );
      default:
        return Text(network.toUpperCase(), style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12 * u, letterSpacing: 1));
    }
  }
}

class _Dot extends StatelessWidget {
  final Color c;
  final double s;
  const _Dot(this.c, this.s);
  @override
  Widget build(BuildContext context) => Container(width: s, height: s, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
}
