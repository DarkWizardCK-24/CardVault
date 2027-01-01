import 'package:cardvault/core/core.dart';

/// Everything in the unlocked vault, with totals worked out from it.
class VaultData {
  final bool loaded;
  final List<CardItem> cards;
  final List<Collection> collections;
  final List<Benefit> benefits;
  final List<Txn> txns;
  final List<Payment> payments;
  final List<Subscription> subs;
  final List<Loan> loans;
  final List<Goal> goals;
  final List<DocItem> docs;
  final List<Contact> contacts;
  final List<Activity> activity;
  final List<Budget> budgets;
  final Settings settings;
  const VaultData({this.loaded = false, this.cards = const [], this.collections = const [], this.benefits = const [],
      this.txns = const [], this.payments = const [], this.subs = const [], this.loans = const [],
      this.goals = const [], this.docs = const [], this.contacts = const [], this.activity = const [],
      this.budgets = const [], required this.settings});

  CardItem? card(String id) {
    for (final c in cards) {
      if (c.id == id) return c;
    }
    return null;
  }

  Iterable<CardItem> get liveCards => cards.where((c) => c.status != CardStatus.archived);
  Iterable<CardItem> get creditCards => liveCards.where((c) => c.kind == CardKind.credit);

  // ---- Aggregates (all computed locally from user-entered figures) ----
  double get totalLimit => creditCards.where((c) => c.isLive).fold(0.0, (a, c) => a + c.creditLimit);
  double get totalOutstanding => creditCards.fold(0.0, (a, c) => a + c.outstanding);
  double get totalAvailable => creditCards.where((c) => c.isLive).fold(0.0, (a, c) => a + c.available);
  double get utilization => totalLimit <= 0 ? 0 : totalOutstanding / totalLimit * 100;
  double get annualFees => liveCards.fold(0.0, (a, c) => a + c.annualFee);
  double get rewardPoints => liveCards.fold(0.0, (a, c) => a + c.rewardPoints);
  int get activeDebit => liveCards.where((c) => c.kind == CardKind.debit && c.isLive).length;
  int get activeCredit => liveCards.where((c) => c.kind == CardKind.credit && c.isLive).length;
  double get monthlyLoanEmi => loans.where((l) => l.outstanding > 0).fold(0.0, (a, l) => a + l.emi);
  double get monthlySubs => subs.where((s) => s.active).fold(0.0, (a, s) => a + s.monthly);
  List<BudgetStatus> get budgetStatus => budgetStatuses(budgets, txns);
}
