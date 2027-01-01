import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cardvault/core/core.dart';

/// Gradient summary of everything the user entered: balance, available credit and utilisation.
class HeroSummary extends StatelessWidget {
  final VaultData data;
  const HeroSummary(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final d = data;
    final u = d.utilization.clamp(0, 100) / 100;
    final uColor = u > .7 ? C.bad : (u > .4 ? C.warn : C.teal);
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: C.auroraGradient,
        border: Border.all(color: Colors.white.withValues(alpha: .12)),
        boxShadow: [BoxShadow(color: C.violet.withValues(alpha: .14), blurRadius: 28, spreadRadius: -6, offset: const Offset(0, 10))],
      ),
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          right: -40,
          top: -60,
          child: IgnorePointer(
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [C.gold.withValues(alpha: .28), Colors.transparent])),
            ),
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('TOTAL OUTSTANDING', style: T.caption.copyWith(color: C.text.withValues(alpha: .7))),
            const Spacer(),
            _Pill('${d.activeCredit} credit · ${d.activeDebit} debit'),
          ]),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(money(d.totalOutstanding), style: T.num(34)),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(children: [
              Container(height: 8, color: Colors.white.withValues(alpha: .12)),
              FractionallySizedBox(
                widthFactor: u.toDouble(),
                child: Container(height: 8, decoration: BoxDecoration(gradient: LinearGradient(colors: [C.teal, uColor]))),
              ).animate().scaleX(begin: 0, end: 1, alignment: Alignment.centerLeft, duration: 900.ms, curve: Curves.easeOutCubic),
            ]),
          ),
          const SizedBox(height: 8),
          Text('${d.utilization.toStringAsFixed(0)}% of your credit limit used', style: T.caption.copyWith(color: C.text.withValues(alpha: .7))),
          const SizedBox(height: 16),
          Row(children: [
            _Figure('Available', compactMoney(d.totalAvailable), C.teal),
            _Figure('Total limit', compactMoney(d.totalLimit), C.sky),
            _Figure('Rewards', compactNum(d.rewardPoints), C.gold),
          ]),
        ]),
      ]),
    );
  }
}

String compactNum(double v) => v >= 100000 ? '${(v / 100000).toStringAsFixed(1)}L' : (v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}K' : v.toStringAsFixed(0));

class _Pill extends StatelessWidget {
  final String text;
  const _Pill(this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: Colors.white.withValues(alpha: .10)),
        child: Text(text, style: T.caption.copyWith(color: C.text, letterSpacing: .2)),
      );
}

class _Figure extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Figure(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Flexible(child: Text(label, style: T.caption.copyWith(color: C.text.withValues(alpha: .7)), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 3),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: T.num(17))),
        ]),
      );
}
