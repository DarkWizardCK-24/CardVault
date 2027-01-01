import 'package:cardvault/core/models/models.dart';

/// 'yyyy-MM' key for a calendar month.
String monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// Net spend (refunds subtract) in [category] during [month]. [kAllSpending] counts every category.
double spentIn(Iterable<Txn> txns, String category, DateTime month) {
  var s = 0.0;
  for (final t in txns) {
    if (t.date.year != month.year || t.date.month != month.month) continue;
    if (category != kAllSpending && t.category != category) continue;
    s += t.net;
  }
  return s < 0 ? 0 : s;
}

class BudgetStatus {
  final Budget budget;
  final double spent;
  const BudgetStatus(this.budget, this.spent);
  double get ratio => budget.limit <= 0 ? 0 : spent / budget.limit;
  double get left => budget.limit - spent;

  /// 0 = fine, 80 = nearing the limit, 100 = limit reached or exceeded.
  int get level => ratio >= 1 ? 100 : (ratio >= .8 ? 80 : 0);
}

List<BudgetStatus> budgetStatuses(Iterable<Budget> budgets, Iterable<Txn> txns, [DateTime? month]) {
  final m = month ?? DateTime.now();
  final out = [for (final b in budgets) BudgetStatus(b, spentIn(txns, b.category, m))];
  // Overall budget first, then the most used.
  out.sort((a, b) {
    if (a.budget.category == kAllSpending) return -1;
    if (b.budget.category == kAllSpending) return 1;
    return b.ratio.compareTo(a.ratio);
  });
  return out;
}

/// Budgets whose alert marker changed this month. `notify` is true when a new threshold
/// (80 % or 100 %) was crossed; false when spending dropped back below a threshold (a refund
/// or a deleted entry), which re-arms the alert. Mutates the budgets so callers can persist them.
List<({BudgetStatus status, bool notify})> pendingBudgetAlerts(Iterable<Budget> budgets, Iterable<Txn> txns, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final key = monthKey(n);
  final out = <({BudgetStatus status, bool notify})>[];
  for (final s in budgetStatuses(budgets, txns, n)) {
    final b = s.budget;
    final sent = b.alertMonth == key ? b.alertLevel : 0;
    if (s.level > sent) {
      b.alertLevel = s.level;
      b.alertMonth = key;
      out.add((status: s, notify: true));
    } else if (b.alertMonth == key && s.level < b.alertLevel) {
      b.alertLevel = s.level;
      out.add((status: s, notify: false));
    }
  }
  return out;
}
