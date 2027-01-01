import 'package:cardvault/core/core.dart';

class Subscription implements Entity {
  @override
  final String id;
  String name, cardId, category, notes;
  double amount;
  bool yearly, active;
  DateTime renewal;
  Subscription({String? id, this.name = '', this.cardId = '', this.category = 'Entertainment', this.notes = '',
      this.amount = 0, this.yearly = false, this.active = true, DateTime? renewal})
      : id = id ?? newId(),
        renewal = renewal ?? DateTime.now().add(const Duration(days: 30));
  double get monthly => yearly ? amount / 12 : amount;
  double get annual => yearly ? amount : amount * 12;
  @override
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'cardId': cardId, 'category': category,
        'notes': notes, 'amount': amount, 'yearly': yearly, 'active': active, 'renewal': renewal.toIso8601String()};
  factory Subscription.fromMap(Map<String, dynamic> m) => Subscription(id: m['id'], name: m['name'] ?? '',
      cardId: m['cardId'] ?? '', category: m['category'] ?? 'Other', notes: m['notes'] ?? '',
      amount: parseNumber(m['amount']), yearly: m['yearly'] ?? false, active: m['active'] ?? true, renewal: parseDate(m['renewal']));
}
