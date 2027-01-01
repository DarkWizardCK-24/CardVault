import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';

/// Draws the subtle surface pattern of a card design.
class TexturePainter extends CustomPainter {
  final CardTexture tex;
  final bool dark;
  TexturePainter(this.tex, this.dark);
  @override
  void paint(Canvas c, Size s) {
    final line = Paint()..color = (dark ? Colors.white : Colors.black).withValues(alpha: .05)..strokeWidth = 1..style = PaintingStyle.stroke;
    switch (tex) {
      case CardTexture.none:
        break;
      case CardTexture.brushed:
        final r = Random(7);
        for (var i = 0; i < 90; i++) {
          final y = r.nextDouble() * s.height;
          line.color = (r.nextBool() ? Colors.white : Colors.black).withValues(alpha: .035 + r.nextDouble() * .03);
          c.drawLine(Offset(0, y), Offset(s.width, y + r.nextDouble() * 3), line);
        }
      case CardTexture.diagonal:
        for (double x = -s.height; x < s.width; x += 14) {
          c.drawLine(Offset(x, s.height), Offset(x + s.height, 0), line);
        }
        final glow = Paint()..shader = RadialGradient(colors: [Colors.white.withValues(alpha: .16), Colors.transparent]).createShader(Rect.fromCircle(center: Offset(s.width * .95, s.height * .1), radius: s.width * .6));
        c.drawRect(Offset.zero & s, glow);
      case CardTexture.guilloche:
        final p = Paint()..color = (dark ? Colors.white : Colors.black).withValues(alpha: .045)..style = PaintingStyle.stroke..strokeWidth = .8;
        for (var k = 0; k < 26; k++) {
          final path = Path();
          for (double x = 0; x <= s.width; x += 6) {
            final y = s.height * .62 + sin(x / s.width * pi * 3 + k * .38) * (s.height * .12 + k * 1.6) + (k - 13) * 4;
            x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
          }
          c.drawPath(path, p);
        }
      case CardTexture.dots:
        final p = Paint()..color = Colors.white.withValues(alpha: .07);
        for (double x = 8; x < s.width; x += 14) {
          for (double y = 8; y < s.height; y += 14) {
            c.drawCircle(Offset(x, y), 1.3, p);
          }
        }
      case CardTexture.carbon:
        final p = Paint()..color = Colors.white.withValues(alpha: .04);
        for (double x = 0; x < s.width; x += 8) {
          for (double y = 0; y < s.height; y += 8) {
            if (((x + y) ~/ 8) % 2 == 0) c.drawRect(Rect.fromLTWH(x, y, 4, 4), p);
          }
        }
    }
  }

  @override
  bool shouldRepaint(TexturePainter o) => o.tex != tex;
}
