import 'package:cardvault/core/core.dart';

/// Bank contact / emergency entry. Always user-entered, never "verified".
class Contact implements Entity {
  @override
  final String id;
  String bank, phone, lostCardPhone, website, instructions;
  bool personalNote;
  Contact({String? id, this.bank = '', this.phone = '', this.lostCardPhone = '', this.website = '',
      this.instructions = '', this.personalNote = false})
      : id = id ?? newId();
  @override
  Map<String, dynamic> toMap() => {'id': id, 'bank': bank, 'phone': phone, 'lostCardPhone': lostCardPhone,
        'website': website, 'instructions': instructions, 'personalNote': personalNote};
  factory Contact.fromMap(Map<String, dynamic> m) => Contact(id: m['id'], bank: m['bank'] ?? '', phone: m['phone'] ?? '',
      lostCardPhone: m['lostCardPhone'] ?? '', website: m['website'] ?? '', instructions: m['instructions'] ?? '',
      personalNote: m['personalNote'] ?? false);
}
