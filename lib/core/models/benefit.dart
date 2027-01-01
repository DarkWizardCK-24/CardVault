import 'package:cardvault/core/core.dart';

class Benefit implements Entity {
  @override
  final String id;
  String title, category, description, cardId, terms, notes;
  DateTime? validUntil, reminder;
  int usageLimit, remaining;
  Benefit({String? id, this.title = '', this.category = 'Other', this.description = '', this.cardId = '',
      this.terms = '', this.notes = '', this.validUntil, this.reminder, this.usageLimit = 0, this.remaining = 0})
      : id = id ?? newId();
  bool get expired => validUntil != null && validUntil!.isBefore(DateTime.now());
  @override
  Map<String, dynamic> toMap() => {'id': id, 'title': title, 'category': category, 'description': description,
        'cardId': cardId, 'terms': terms, 'notes': notes, 'validUntil': validUntil?.toIso8601String(),
        'reminder': reminder?.toIso8601String(), 'usageLimit': usageLimit, 'remaining': remaining};
  factory Benefit.fromMap(Map<String, dynamic> m) => Benefit(
      id: m['id'], title: m['title'] ?? '', category: m['category'] ?? 'Other', description: m['description'] ?? '',
      cardId: m['cardId'] ?? '', terms: m['terms'] ?? '', notes: m['notes'] ?? '', validUntil: parseDate(m['validUntil']),
      reminder: parseDate(m['reminder']), usageLimit: m['usageLimit'] ?? 0, remaining: m['remaining'] ?? 0);
}
