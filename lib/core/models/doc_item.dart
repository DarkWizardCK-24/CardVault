import 'package:cardvault/core/core.dart';

class DocItem implements Entity {
  @override
  final String id;
  String name, type, cardId, fileName, mime, text; // text = optional extracted text
  int size;
  DateTime added;
  DocItem({String? id, this.name = '', this.type = 'Other', this.cardId = '', this.fileName = '', this.mime = '',
      this.text = '', this.size = 0, DateTime? added})
      : id = id ?? newId(),
        added = added ?? DateTime.now();
  @override
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'type': type, 'cardId': cardId, 'fileName': fileName,
        'mime': mime, 'text': text, 'size': size, 'added': added.toIso8601String()};
  factory DocItem.fromMap(Map<String, dynamic> m) => DocItem(id: m['id'], name: m['name'] ?? '', type: m['type'] ?? 'Other',
      cardId: m['cardId'] ?? '', fileName: m['fileName'] ?? '', mime: m['mime'] ?? '', text: m['text'] ?? '',
      size: m['size'] ?? 0, added: parseDate(m['added']));
}
