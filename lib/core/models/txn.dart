import 'package:cardvault/core/core.dart';

class Txn implements Entity {
  @override
  final String id;
  String merchant, category, cardId, notes;
  double amount;
  DateTime date;
  bool paid;
  bool isRefund;
  bool imported; // came from a CSV / PDF statement import
  Txn({String? id, this.merchant = '', this.category = 'Shopping', this.cardId = '', this.notes = '',
      this.amount = 0, DateTime? date, this.paid = false, this.isRefund = false, this.imported = false})
      : id = id ?? newId(),
        date = date ?? DateTime.now();

  /// Signed value for totals: refunds / credits count negative.
  double get net => isRefund ? -amount : amount;

  @override
  Map<String, dynamic> toMap() => {'id': id, 'merchant': merchant, 'category': category, 'cardId': cardId,
        'notes': notes, 'amount': amount, 'date': date.toIso8601String(), 'paid': paid, 'isRefund': isRefund,
        'imported': imported};
  factory Txn.fromMap(Map<String, dynamic> m) => Txn(id: m['id'], merchant: m['merchant'] ?? '',
      category: m['category'] ?? 'Other', cardId: m['cardId'] ?? '', notes: m['notes'] ?? '',
      amount: parseNumber(m['amount']), date: parseDate(m['date']), paid: m['paid'] ?? false, isRefund: m['isRefund'] ?? false,
      imported: m['imported'] ?? false);
}
