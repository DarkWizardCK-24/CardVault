import 'package:uuid/uuid.dart';

// Data models. Everything here lives inside the encrypted vault (SQLCipher on
// mobile, AES-GCM blob elsewhere). Sensitive card secrets (number, CVV, PIN and
// secret extra fields) are masked in the UI and only revealed after re-authentication.

// Everything in this folder lives inside the encrypted vault (SQLCipher on
// mobile, AES-GCM blob elsewhere). Sensitive card secrets (number, CVV, PIN and
// secret extra fields) are masked in the UI and only revealed after re-authentication.

const _uuid = Uuid();

String newId() => _uuid.v4();

DateTime? parseDate(dynamic v) => v == null ? null : DateTime.tryParse(v as String);

double parseNumber(dynamic v) => (v as num?)?.toDouble() ?? 0;

/// Anything stored as its own record in the vault.
abstract class Entity {
  String get id;
  Map<String, dynamic> toMap();
}
