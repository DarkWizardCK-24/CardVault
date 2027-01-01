import 'package:cardvault/core/core.dart';

class Payment implements Entity {
  @override
  final String id;
  String cardId, note;
  double amount, minDue, totalDue;
  DateTime date;
  Payment({String? id, this.cardId = '', this.note = '', this.amount = 0, this.minDue = 0, this.totalDue = 0, DateTime? date})
      : id = id ?? newId(),
        date = date ?? DateTime.now();
  @override
  Map<String, dynamic> toMap() => {'id': id, 'cardId': cardId, 'note': note, 'amount': amount,
        'minDue': minDue, 'totalDue': totalDue, 'date': date.toIso8601String()};
  factory Payment.fromMap(Map<String, dynamic> m) => Payment(id: m['id'], cardId: m['cardId'] ?? '',
      note: m['note'] ?? '', amount: parseNumber(m['amount']), minDue: parseNumber(m['minDue']), totalDue: parseNumber(m['totalDue']), date: parseDate(m['date']));
}
