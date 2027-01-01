import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// This month's budgets at a glance (overall first). Hidden until a budget exists.
class BudgetGlance extends StatelessWidget {
  final VaultData data;
  const BudgetGlance(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final list = data.budgetStatus;
    if (list.isEmpty) return const SizedBox.shrink();
    void open() => Navigator.push(context, MaterialPageRoute(builder: (_) => const BudgetsScreen()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader('Budgets · ${kMonthNames[DateTime.now().month - 1]}', trailing: TextButton(onPressed: open, child: const Text('All budgets'))),
      Glass(
        onTap: open,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(children: [
          for (final (i, s) in list.take(3).indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            Row(children: [
              Icon(budgetIcon(s.budget.category), size: 18, color: budgetColor(s.ratio)),
              const SizedBox(width: 10),
              Expanded(child: Text(s.budget.category, style: T.h3.copyWith(fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text('${compactMoney(s.spent)} / ${compactMoney(s.budget.limit)}', style: T.caption.copyWith(color: s.ratio >= 1 ? C.bad : C.text)),
            ]),
            const SizedBox(height: 6),
            Progress(s.ratio.clamp(0, 1).toDouble(), color: budgetColor(s.ratio), height: 6),
          ],
        ]),
      ).rise(),
    ]);
  }
}
