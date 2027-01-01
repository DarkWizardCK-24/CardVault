import 'package:cardvault/core/core.dart';

/// Local activity log entry.
class Activity implements Entity {
  @override
  final String id;
  String text, icon;
  DateTime at;
  Activity({String? id, this.text = '', this.icon = 'dot', DateTime? at}) : id = id ?? newId(), at = at ?? DateTime.now();
  @override
  Map<String, dynamic> toMap() => {'id': id, 'text': text, 'icon': icon, 'at': at.toIso8601String()};
  factory Activity.fromMap(Map<String, dynamic> m) =>
      Activity(id: m['id'], text: m['text'] ?? '', icon: m['icon'] ?? 'dot', at: parseDate(m['at']));
}
