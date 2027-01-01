import 'dart:typed_data';
import 'dart:convert';
import 'package:csv/csv.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:cardvault/core/models/models.dart';

/// What a CSV column holds.
enum ColRole { ignore, date, description, amount, debit, credit, type }

extension ColRoleLabel on ColRole {
  String get label => switch (this) {
        ColRole.ignore => 'Ignore',
        ColRole.date => 'Date',
        ColRole.description => 'Description',
        ColRole.amount => 'Amount',
        ColRole.debit => 'Debit',
        ColRole.credit => 'Credit',
        ColRole.type => 'Dr / Cr',
      };
}

/// One parsed statement line, editable in the review step before it becomes a [Txn].
class ImportRow {
  DateTime date;
  String merchant, category;
  double amount;
  bool isCredit, selected, duplicate;
  final String raw;
  ImportRow({required this.date, required this.merchant, required this.amount, this.isCredit = false,
      String? category, this.raw = ''})
      : category = category ?? StatementImporter.guessCategory(merchant),
        selected = !isCredit,
        duplicate = false;

  Txn toTxn(String cardId) => Txn(
      merchant: merchant, category: category, amount: amount, date: date, cardId: cardId,
      isRefund: isCredit, imported: true, notes: raw.length > 160 ? raw.substring(0, 160) : raw);
}

/// Raised for a password-protected PDF opened without (or with a wrong) password.
class StatementPasswordRequired implements Exception {
  final bool wrong;
  const StatementPasswordRequired({this.wrong = false});
}

/// Bank statement import. 100 % on-device: nothing is uploaded and no bank login is involved.
///
/// * CSV / Excel-exported CSV from any bank — columns are auto-mapped from header keywords
///   (HDFC, ICICI, SBI, Axis, Kotak, Bank of India layouts recognised) and can be re-mapped.
/// * PDF e-statements (including password-protected ones) — text is extracted and lines that
///   start with a date and carry an amount are turned into rows.
class StatementImporter {
  // ------------------------------------------------------------------ CSV
  static List<List<String>> parseCsv(String text) {
    var t = text;
    if (t.startsWith('﻿')) t = t.substring(1);
    final rows = Csv(skipEmptyLines: true).decode(t);
    return [
      for (final r in rows)
        if (r.any((c) => '$c'.trim().isNotEmpty)) [for (final c in r) '$c'.trim()]
    ];
  }

  static String decodeBytes(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes); // older bank exports are Windows-1252 / Latin-1
    }
  }

  static const _kw = {
    ColRole.date: ['transaction date', 'txn date', 'tran date', 'trans date', 'posting date', 'date'],
    ColRole.description: ['narration', 'description', 'transaction details', 'details', 'particulars', 'remarks', 'merchant', 'payee'],
    ColRole.debit: ['withdrawal', 'debit amount', 'debit', 'dr amount', 'dr.', 'dr', 'paid out', 'spent'],
    ColRole.credit: ['deposit', 'credit amount', 'credit', 'cr amount', 'cr.', 'cr', 'paid in', 'received'],
    ColRole.type: ['dr/cr', 'cr/dr', 'debit/credit', 'credit/debit', 'txn type', 'transaction type', 'billingamountsign', 'type'],
    ColRole.amount: ['amount (inr)', 'amount(in rs)', 'amount in rs', 'transaction amount', 'billing amount', 'amount', 'amt', 'inr'],
  };
  static const _never = ['balance', 'value dt', 'value date', 'ref', 'chq', 'cheque', 'sr', 's.no', 'serial', 'reward', 'intl'];

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Index of the header row: the first row (within the first 30) naming a date and an amount-like column.
  static int findHeader(List<List<String>> rows) {
    for (var i = 0; i < rows.length && i < 30; i++) {
      final roles = guessColumns(rows[i]);
      if (roles.contains(ColRole.date) &&
          (roles.contains(ColRole.amount) || roles.contains(ColRole.debit) || roles.contains(ColRole.credit))) {
        return i;
      }
    }
    return -1;
  }

  /// Best-guess role per column from header text.
  static List<ColRole> guessColumns(List<String> header) {
    final out = List.filled(header.length, ColRole.ignore);
    final taken = <ColRole>{};
    // Roles in priority order so 'debit/credit' becomes a type marker before 'debit' matches.
    const order = [ColRole.type, ColRole.date, ColRole.description, ColRole.debit, ColRole.credit, ColRole.amount];
    for (final role in order) {
      for (var i = 0; i < header.length; i++) {
        if (out[i] != ColRole.ignore || taken.contains(role)) continue;
        final h = _norm(header[i]);
        if (h.isEmpty) continue;
        if (_never.any((n) => h.startsWith(n) || h == n) && role != ColRole.type) continue;
        if (_kw[role]!.any((k) => h == k || h.startsWith(k) || (k.length > 4 && h.contains(k)))) {
          out[i] = role;
          taken.add(role);
        }
      }
    }
    return out;
  }

  /// Turns data rows into [ImportRow]s using [roles]. Rows without a parsable date and amount are skipped.
  static List<ImportRow> mapRows(List<List<String>> rows, List<ColRole> roles, {int headerIndex = 0}) {
    int? col(ColRole r) {
      final i = roles.indexOf(r);
      return i < 0 ? null : i;
    }

    final dI = col(ColRole.date), nI = col(ColRole.description), aI = col(ColRole.amount);
    final drI = col(ColRole.debit), crI = col(ColRole.credit), tI = col(ColRole.type);
    if (dI == null) return [];
    final out = <ImportRow>[];
    for (var r = headerIndex + 1; r < rows.length; r++) {
      final row = rows[r];
      String at(int? i) => i == null || i >= row.length ? '' : row[i];
      final date = parseDate(at(dI));
      if (date == null) continue;
      double? amount;
      var credit = false;
      final dr = parseAmount(at(drI)), cr = parseAmount(at(crI));
      if ((dr ?? 0) != 0) {
        amount = dr!.abs();
      } else if ((cr ?? 0) != 0) {
        amount = cr!.abs();
        credit = true;
      } else if (aI != null) {
        final raw = at(aI);
        final a = parseAmount(raw);
        if (a != null && a != 0) {
          amount = a.abs();
          credit = a < 0 || _creditMark(raw);
        }
      }
      if (amount == null || amount == 0) continue;
      if (tI != null) {
        final t = _norm(at(tI));
        if (t.isNotEmpty) credit = t.startsWith('c') || t == '+';
      }
      final desc = nI == null ? '' : at(nI);
      out.add(ImportRow(date: date, merchant: cleanMerchant(desc), amount: amount, isCredit: credit, raw: desc));
    }
    return out;
  }

  static bool _creditMark(String s) => RegExp(r'\b(cr|credit)\b\.?\s*$', caseSensitive: false).hasMatch(s.trim());

  // ------------------------------------------------------------------ PDF
  /// Extracts all text from a PDF. Throws [StatementPasswordRequired] when it is encrypted.
  static String pdfText(Uint8List bytes, {String? password}) {
    PdfDocument doc;
    try {
      doc = PdfDocument(inputBytes: bytes, password: password);
    } catch (e) {
      final m = '$e'.toLowerCase();
      if (m.contains('password') || m.contains('encrypt')) throw StatementPasswordRequired(wrong: password != null);
      rethrow;
    }
    try {
      return PdfTextExtractor(doc).extractText(layoutText: true);
    } finally {
      doc.dispose();
    }
  }

  static final _dateLead = RegExp(
      r'^\s*(\d{1,2}[\/\-. ](?:\d{1,2}|[A-Za-z]{3,9})[\/\-. ,]{1,2}\d{2,4}|\d{4}-\d{2}-\d{2}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4})');
  static final _money = RegExp(r'(?<![\d.,])(\(?-?(?:₹|rs\.?|inr)?\s?(?:\d{1,3}(?:,\d{2,3})+|\d+)\.\d{1,2}\)?)(?![\d.])\s*(cr|dr)?\b',
      caseSensitive: false);
  static const _skipLine = ['opening balance', 'closing balance', 'total', 'statement period', 'minimum amount due',
      'payment due date', 'credit limit', 'available limit', 'brought forward', 'carried forward', 'b/f', 'c/f'];

  /// Parses statement text line by line. Lines that begin with a date and carry an amount
  /// become rows. With two or more amounts (amount + running balance, as in bank account
  /// statements) the balance movement decides debit vs credit.
  static List<ImportRow> parseStatementText(String text) {
    final out = <ImportRow>[];
    double? prevBalance;
    for (final rawLine in const LineSplitter().convert(text)) {
      final line = rawLine.replaceAll('\t', '  ').trim();
      if (line.length < 8) continue;
      final dm = _dateLead.firstMatch(line);
      if (dm == null) continue;
      final lower = line.toLowerCase();
      if (_skipLine.any(lower.contains)) {
        // still track an opening balance so the first movement can be signed
        final ms = _money.allMatches(line.substring(dm.end)).toList();
        if (ms.isNotEmpty) prevBalance = parseAmount(ms.last.group(1)!);
        continue;
      }
      final date = parseDate(dm.group(1)!);
      if (date == null) continue;
      var rest = line.substring(dm.end);
      // a second leading date is the value date — drop it
      final vd = _dateLead.firstMatch(rest);
      if (vd != null) rest = rest.substring(vd.end);
      final ms = _money.allMatches(rest).toList();
      if (ms.isEmpty) continue;
      double? amount;
      bool credit;
      final first = ms.first;
      final firstMark = first.group(2)?.toLowerCase();
      if (ms.length >= 2) {
        final amt = parseAmount(ms[ms.length - 2].group(1)!);
        final bal = parseAmount(ms.last.group(1)!);
        amount = amt?.abs();
        final mark = ms[ms.length - 2].group(2)?.toLowerCase();
        if (mark != null) {
          credit = mark == 'cr';
        } else if (prevBalance != null && bal != null) {
          credit = bal > prevBalance;
        } else {
          credit = false;
        }
        prevBalance = bal;
      } else {
        final a = parseAmount(first.group(1)!);
        amount = a?.abs();
        credit = firstMark == 'cr' || (a ?? 0) < 0;
      }
      if (amount == null || amount == 0) continue;
      var desc = rest.substring(0, ms.length >= 2 ? ms[ms.length - 2].start : first.start).trim();
      desc = desc.replaceAll(RegExp(r'\s{2,}'), ' ');
      out.add(ImportRow(date: date, merchant: cleanMerchant(desc), amount: amount, isCredit: credit, raw: desc));
    }
    return out;
  }

  // ------------------------------------------------------------------ helpers
  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, 'jul': 7, 'aug': 8, 'sep': 9, 'sept': 9,
    'oct': 10, 'nov': 11, 'dec': 12,
  };

  /// Day-first dates as used by Indian banks: 05/11/2026, 05-11-26, 05.11.2026, 05 Nov 2026,
  /// 05-Nov-26, 5 November 2026, Nov 05, 2026 and ISO 2026-11-05 (time suffixes ignored).
  static DateTime? parseDate(String input) {
    final s = input.trim().split(RegExp(r'\s+\d{1,2}:\d{2}')).first.trim();
    if (s.isEmpty) return null;
    DateTime? build(int y, int m, int d) {
      if (y < 100) y += 2000;
      if (m < 1 || m > 12 || d < 1 || d > 31 || y < 1990 || y > 2100) return null;
      final dt = DateTime(y, m, d);
      return dt.month == m ? dt : null;
    }

    var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
    if (m != null) return build(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    m = RegExp(r'^(\d{1,2})[\/\-. ](\d{1,2})[\/\-. ](\d{2,4})$').firstMatch(s);
    if (m != null) return build(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
    m = RegExp(r'^(\d{1,2})[\/\-. ]([A-Za-z]{3,9})[\/\-. ,]{1,2}(\d{2,4})$').firstMatch(s);
    if (m != null) {
      final mo = _months[m[2]!.toLowerCase().substring(0, 3)];
      if (mo != null) return build(int.parse(m[3]!), mo, int.parse(m[1]!));
    }
    m = RegExp(r'^([A-Za-z]{3,9})\s+(\d{1,2}),?\s+(\d{4})$').firstMatch(s);
    if (m != null) {
      final mo = _months[m[1]!.toLowerCase().substring(0, 3)];
      if (mo != null) return build(int.parse(m[3]!), mo, int.parse(m[2]!));
    }
    return null;
  }

  /// '₹1,23,456.78', 'Rs. 500', '(250.00)', '-99', '1,200.00 Cr' -> signed number ('Cr' and brackets are negative).
  static double? parseAmount(String input) {
    var s = input.trim();
    if (s.isEmpty || s == '-') return null;
    final lower = s.toLowerCase();
    var neg = s.startsWith('-') || (s.startsWith('(') && s.endsWith(')'));
    if (RegExp(r'\bcr\.?$').hasMatch(lower)) neg = true;
    s = s.replaceAll(RegExp(r'(₹|rs\.?|inr|cr\.?|dr\.?|[(),\s+-])', caseSensitive: false), '');
    final v = double.tryParse(s);
    if (v == null) return null;
    return neg ? -v : v;
  }

  static const _noise = ['upi', 'pos', 'ecom', 'imps', 'neft', 'rtgs', 'nach', 'ach', 'mmt', 'vps', 'ips', 'atw', 'nwd',
      'txn', 'purchase', 'debit card', 'card', 'ref', 'pvt', 'ltd', 'limited', 'india', 'payment', 'paytm', 'razorpay'];

  /// 'UPI/412345678901/SWIGGY BANGALORE/swiggy@icici' -> 'Swiggy Bangalore'.
  static final _railPrefix = RegExp(r'^(upi|pos|imps|neft|rtgs|nach|ach|ecom|atw|nwd|mmt|vps|ips|bil|inb)[-/ ]', caseSensitive: false);

  static String cleanMerchant(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return 'Imported transaction';
    // Payment-rail narrations ("UPI-SWIGGY-swiggy@icici-4123…") are hyphen-separated too.
    final parts = s.split(_railPrefix.hasMatch(s) ? RegExp(r'[\/|*\-]') : RegExp(r'[\/|*]|\s-\s'));
    if (parts.length > 1) {
      // keep the meaningful segments (letters, not ids, handles or rail names), in order
      final keep = [for (final p in parts) if (_wordiness(p) > 0) p.trim()];
      s = keep.isEmpty ? parts.reduce((a, b) => _wordiness(a) >= _wordiness(b) ? a : b) : keep.take(2).join(' ');
    }
    s = s
        .replaceAll(RegExp(r'\S+@\S+'), ' ')
        .replaceAll(RegExp(r'\b\w*\d{4,}\w*\b'), ' ') // reference numbers
        .replaceAll(RegExp(r'\b\w*[xX*]{4,}\w*\b'), ' '); // masked card numbers
    final words = [
      for (final w in s.split(RegExp(r"[^A-Za-z0-9&.']+")))
        if (w.isNotEmpty && !_noise.contains(w.toLowerCase()) && RegExp(r'[A-Za-z]').hasMatch(w)) w
    ];
    if (words.isEmpty) return raw.length > 40 ? raw.substring(0, 40) : raw;
    final name = words.take(4).map((w) => w.length <= 4 && w.toUpperCase() == w && !RegExp('[AEIOU]').hasMatch(w) ? w : w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
    return name.length > 40 ? name.substring(0, 40) : name;
  }

  static int _wordiness(String s) {
    final letters = RegExp(r'[A-Za-z]').allMatches(s).length;
    final digits = RegExp(r'\d').allMatches(s).length;
    final noise = _noise.contains(s.trim().toLowerCase()) ? 50 : 0;
    final handle = s.contains('@') ? 20 : 0;
    return letters - digits * 2 - noise - handle;
  }

  static const _cats = {
    'Food & dining': ['swiggy', 'zomato', 'restaurant', 'cafe', 'coffee', 'starbucks', 'domino', 'pizza', 'mcdonald', 'kfc', 'burger', 'eatsure', 'barbeque', 'haldiram', 'chaayos'],
    'Groceries': ['bigbasket', 'blinkit', 'zepto', 'dmart', 'grofers', 'instamart', 'jiomart', 'grocery', 'supermarket', 'reliance fresh', 'more retail', 'spencer', 'nature basket'],
    'Fuel': ['fuel', 'petrol', 'indian oil', 'iocl', 'hpcl', 'bpcl', 'bharat petroleum', 'hindustan petroleum', 'shell', 'nayara', 'filling station'],
    'Travel': ['uber', 'ola', 'rapido', 'irctc', 'makemytrip', 'goibibo', 'cleartrip', 'yatra', 'indigo', 'air india', 'vistara', 'akasa', 'spicejet', 'redbus', 'airbnb', 'oyo', 'hotel', 'metro', 'fastag', 'airport'],
    'Bills & utilities': ['electricity', 'bescom', 'tata power', 'adani', 'msedcl', 'airtel', 'jio', 'vodafone', ' vi ', 'bsnl', 'broadband', 'act fibernet', 'gas', 'water', 'bill', 'recharge', 'dth', 'tata play', 'insurance', 'lic'],
    'Entertainment': ['netflix', 'prime video', 'hotstar', 'spotify', 'bookmyshow', 'pvr', 'inox', 'sonyliv', 'zee5', 'youtube', 'apple.com', 'steam', 'playstation', 'gaana', 'jiocinema'],
    'Health': ['pharmacy', 'apollo', 'medplus', '1mg', 'netmeds', 'pharmeasy', 'hospital', 'clinic', 'diagnostic', 'lab', 'practo', 'cult.fit', 'cultfit', 'gym'],
    'EMI': ['emi', 'loan', 'bajaj finance', 'home credit'],
    'Shopping': ['amazon', 'flipkart', 'myntra', 'ajio', 'nykaa', 'meesho', 'croma', 'reliance digital', 'vijay sales', 'tata cliq', 'decathlon', 'ikea', 'lifestyle', 'westside', 'zara', 'h&m', 'uniqlo', 'apple store', 'mall'],
  };

  static String guessCategory(String merchant) {
    final m = ' ${merchant.toLowerCase()} ';
    for (final e in _cats.entries) {
      if (e.value.any(m.contains)) return e.key;
    }
    return 'Other';
  }

  /// Marks rows already present in [existing] (same day, same amount, similar merchant). Identical
  /// rows inside one file are kept — two equal coffees on one day are real. Duplicates are deselected so they are skipped unless the user opts in.
  static int markDuplicates(List<ImportRow> rows, Iterable<Txn> existing, {String? cardId}) {
    String key(DateTime d, double a) => '${d.year}-${d.month}-${d.day}|${a.toStringAsFixed(2)}';
    final known = <String, List<String>>{};
    for (final t in existing) {
      if (cardId != null && cardId.isNotEmpty && t.cardId.isNotEmpty && t.cardId != cardId) continue;
      (known[key(t.date, t.amount)] ??= []).add(_sig(t.merchant));
    }
    var n = 0;
    for (final r in rows) {
      final k = key(r.date, r.amount);
      final sig = _sig(r.merchant);
      final hits = known[k];
      final dup = hits != null && hits.any((h) => h.isEmpty || sig.isEmpty || h.startsWith(sig) || sig.startsWith(h) || h == sig);
      r.duplicate = dup;
      if (dup) {
        r.selected = false;
        n++;
      }
    }
    return n;
  }

  static String _sig(String merchant) {
    final s = merchant.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    return s.length > 6 ? s.substring(0, 6) : s;
  }
}
