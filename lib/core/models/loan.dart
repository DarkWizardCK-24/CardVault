import 'package:cardvault/core/core.dart';

class Loan implements Entity {
  @override
  final String id;
  String name, lender, notes;
  double principal, rate, outstanding, emi;
  DateTime start, end;
  List<Map<String, dynamic>> payments; // {date, amount}
  Loan({String? id, this.name = '', this.lender = '', this.notes = '', this.principal = 0, this.rate = 0,
      this.outstanding = 0, this.emi = 0, DateTime? start, DateTime? end, List<Map<String, dynamic>>? payments})
      : id = id ?? newId(),
        start = start ?? DateTime.now(),
        end = end ?? DateTime.now().add(const Duration(days: 365)),
        payments = payments ?? [];
  double get progress => principal <= 0 ? 0 : ((principal - outstanding) / principal).clamp(0, 1);
  @override
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'lender': lender, 'notes': notes, 'principal': principal,
        'rate': rate, 'outstanding': outstanding, 'emi': emi, 'start': start.toIso8601String(),
        'end': end.toIso8601String(), 'payments': payments};
  factory Loan.fromMap(Map<String, dynamic> m) => Loan(id: m['id'], name: m['name'] ?? '', lender: m['lender'] ?? '',
      notes: m['notes'] ?? '', principal: parseNumber(m['principal']), rate: parseNumber(m['rate']), outstanding: parseNumber(m['outstanding']),
      emi: parseNumber(m['emi']), start: parseDate(m['start']), end: parseDate(m['end']),
      payments: List<Map<String, dynamic>>.from((m['payments'] ?? const []).map((e) => Map<String, dynamic>.from(e))));
}
