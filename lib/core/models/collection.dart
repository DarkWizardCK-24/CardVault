import 'package:cardvault/core/core.dart';

class Collection implements Entity {
  @override
  final String id;
  String name, description, notes, icon;
  int colorA, colorB;
  bool favourite;
  List<String> cardIds; // ordered
  Collection({String? id, this.name = '', this.description = '', this.notes = '', this.icon = 'star',
      this.colorA = 0xFFD6B779, this.colorB = 0xFF3A2F1A, this.favourite = false, List<String>? cardIds})
      : id = id ?? newId(),
        cardIds = cardIds ?? [];
  @override
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'description': description, 'notes': notes,
        'icon': icon, 'colorA': colorA, 'colorB': colorB, 'favourite': favourite, 'cardIds': cardIds};
  factory Collection.fromMap(Map<String, dynamic> m) => Collection(
      id: m['id'], name: m['name'] ?? '', description: m['description'] ?? '', notes: m['notes'] ?? '',
      icon: m['icon'] ?? 'star', colorA: m['colorA'] ?? 0xFFD6B779, colorB: m['colorB'] ?? 0xFF3A2F1A,
      favourite: m['favourite'] ?? false, cardIds: List<String>.from(m['cardIds'] ?? const []));
}
