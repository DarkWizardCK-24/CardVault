import 'package:cardvault/core/core.dart';

class Goal implements Entity {
  @override
  final String id;
  String name, notes;
  double target, current;
  DateTime? targetDate;
  Goal({String? id, this.name = '', this.notes = '', this.target = 0, this.current = 0, this.targetDate}) : id = id ?? newId();
  double get progress => target <= 0 ? 0 : (current / target).clamp(0, 1);
  @override
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'notes': notes, 'target': target, 'current': current,
        'targetDate': targetDate?.toIso8601String()};
  factory Goal.fromMap(Map<String, dynamic> m) => Goal(id: m['id'], name: m['name'] ?? '', notes: m['notes'] ?? '',
      target: parseNumber(m['target']), current: parseNumber(m['current']), targetDate: parseDate(m['targetDate']));
}
