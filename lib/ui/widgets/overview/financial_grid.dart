import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Small stat row under the hero (only the figures the hero does not show).
class FinancialGrid extends StatelessWidget {
  final VaultData data;
  const FinancialGrid(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final d = data;
    final due = d.creditCards.where((c) => c.dueDay > 0).fold(0.0, (a, c) => a + c.outstanding);
    final expiring = d.liveCards.where((c) => c.expiringSoon).length;
    final tiles = <Widget>[
      StatTile('Payments due', compactMoney(due), Icons.event_available_rounded, color: C.amber),
      StatTile('Annual fees', compactMoney(d.annualFees), Icons.receipt_long_rounded, color: C.rose),
      StatTile('Monthly subscriptions', compactMoney(d.monthlySubs), Icons.autorenew_rounded, color: C.violet),
      StatTile('Expiring in 90 days', '$expiring', Icons.hourglass_bottom_rounded, color: expiring > 0 ? C.warn : C.teal),
    ];
    return StatGrid(minTile: 150, tileHeight: 118, children: [for (final (i, t) in tiles.indexed) t.rise(i)]);
  }
}
