import 'package:flutter/services.dart';
import 'package:cardvault/core/utils/finance.dart';
import 'package:cardvault/core/utils/platform.dart';

/// What was read from a card photo.
class CardScanResult {
  final String number;
  final int? expMonth, expYear;
  final String holder;
  const CardScanResult({this.number = '', this.expMonth, this.expYear, this.holder = ''});
  bool get hasNumber => number.isNotEmpty;
  String get last4 => number.length >= 4 ? number.substring(number.length - 4) : '';
}

/// On-device text recognition: Google ML Kit (bundled model) on Android, Apple Vision on iOS.
/// Images are read from a temporary file, recognised locally and deleted — nothing leaves the device.
class CardOcr {
  static const _ch = MethodChannel('cardvault/ocr');
  static bool get supported => isPhoneOS;

  static Future<String> recognize(String imagePath) async => await _ch.invokeMethod<String>('recognize', {'path': imagePath}) ?? '';
}

/// Pulls a card number, expiry and name out of OCR text.
class CardTextParser {
  static final _digitRun = RegExp(r'(?:\d[ \-]?){12,19}');
  static final _expiry = RegExp(r'(?<!\d)(0[1-9]|1[0-2])\s?[\/\-]\s?(\d{4}|\d{2})(?!\d)');
  static const _notNames = ['VALID', 'THRU', 'FROM', 'MONTH', 'YEAR', 'DEBIT', 'CREDIT', 'CARD', 'BANK', 'VISA', 'MASTERCARD',
      'RUPAY', 'PLATINUM', 'SIGNATURE', 'GOLD', 'CLASSIC', 'TITANIUM', 'WORLD', 'INFINITE', 'ELECTRON', 'MEMBER', 'SINCE',
      'AMERICAN', 'EXPRESS', 'INTERNATIONAL', 'CONTACTLESS', 'AUTHORISED', 'AUTHORIZED', 'SIGNATURE', 'GOOD', 'EXPIRES',
      'HDFC', 'ICICI', 'AXIS', 'KOTAK', 'SBI', 'STATE', 'INDIA', 'YES', 'IDFC', 'FIRST', 'RBL', 'INDUSIND', 'CITI', 'HSBC',
      'STANDARD', 'CHARTERED', 'BOB', 'BARODA', 'PNB', 'CANARA', 'UNION', 'FEDERAL', 'AU', 'SMALL', 'FINANCE', 'BUSINESS',
      'CORPORATE', 'REWARDS', 'MILLENNIA', 'REGALIA', 'MAGNUS', 'CORAL', 'RUBYX', 'SAPPHIRO', 'ELITE', 'PRIME', 'SELECT'];

  static CardScanResult parse(String text) {
    // OCR often reads 0 as O next to digits; repeat so runs like "51OO" are fixed too.
    var upper = text.toUpperCase();
    for (var prev = ''; prev != upper;) {
      prev = upper;
      upper = upper.replaceAll(RegExp(r'O(?=\d)|(?<=\d)O'), '0');
    }

    // Card number: the longest Luhn-valid digit run (16 preferred), also across line breaks.
    var number = '';
    final candidates = <String>[
      for (final m in _digitRun.allMatches(upper)) m[0]!.replaceAll(RegExp(r'\D'), ''),
      // groups split over lines: "4111 1111" / "1111 1111"
      for (final m in _digitRun.allMatches(upper.replaceAll('\n', ' '))) m[0]!.replaceAll(RegExp(r'\D'), ''),
    ];
    // Whole runs only (no sliding windows, which could make a misread pass the checksum by chance).
    // A run that swallowed following digits (e.g. the expiry on the same line) is tried by prefix.
    void consider(String s) {
      if (s.length < 13 || s.length > 19 || !Validate.luhn(s)) return;
      if (number.isEmpty || (s.length == 16 && number.length != 16)) number = s;
    }

    for (final c in candidates) {
      consider(c);
      if (c.length > 16 && !Validate.luhn(c)) {
        consider(c.substring(0, 16));
        consider(c.substring(0, 15));
      }
      if (number.length == 16) break;
    }

    // Expiry: the latest MM/YY that is not in the past by more than a year (cards also show "valid from").
    int? em, ey;
    final now = DateTime.now();
    for (final m in _expiry.allMatches(upper)) {
      final mo = int.parse(m[1]!);
      var y = int.parse(m[2]!);
      if (y < 100) y += 2000;
      if (y < now.year - 1 || y > now.year + 25) continue;
      if (ey == null || y > ey || (y == ey && mo > em!)) {
        em = mo;
        ey = y;
      }
    }

    // Holder: an all-letters line of 2–4 words that is not a bank / network / label word.
    var holder = '';
    for (final raw in upper.split('\n')) {
      final line = raw.trim();
      if (!RegExp(r"^[A-Z][A-Z .'\-]{3,30}$").hasMatch(line)) continue;
      final words = line.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (words.length < 2 || words.length > 4) continue;
      if (words.any((w) => _notNames.contains(w.replaceAll('.', '')))) continue;
      holder = line;
      break;
    }
    return CardScanResult(number: number, expMonth: em, expYear: ey, holder: holder);
  }
}
