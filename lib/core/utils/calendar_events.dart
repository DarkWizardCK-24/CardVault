import 'package:cardvault/core/core.dart';

/// One dated item for the calendar, dashboard and notifications.
class CalEvent {
  final DateTime date;
  final String title, subtitle, type; // type: expiry|billing|due|fee|benefit|sub|emi|renewal
  final String cardId;
  const CalEvent(this.date, this.title, this.subtitle, this.type, [this.cardId = '']);
}

/// Builds every dated event for calendar, dashboard and notifications.
List<CalEvent> buildEvents(VaultData d, {int monthsAhead = 14}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final end = DateTime(now.year, now.month + monthsAhead, now.day);
  final out = <CalEvent>[];
  DateTime? monthly(int day, int offset) {
    if (day <= 0) return null;
    final base = DateTime(today.year, today.month + offset, 1);
    final last = DateTime(base.year, base.month + 1, 0).day;
    return DateTime(base.year, base.month, day.clamp(1, last));
  }

  for (final c in d.liveCards) {
    if (c.status == CardStatus.replaced) continue;
    out.add(CalEvent(c.expiryDate, '${c.title} expires', 'Card expiry · •••• ${c.last4}', 'expiry', c.id));
    if (c.annualFeeDate != null) {
      var f = c.annualFeeDate!;
      while (f.isBefore(today)) {
        f = DateTime(f.year + 1, f.month, f.day);
      }
      out.add(CalEvent(f, '${c.title} annual fee', 'Fee ₹${c.annualFee.toStringAsFixed(0)}', 'fee', c.id));
    }
    for (var o = 0; o < monthsAhead; o++) {
      final b = monthly(c.billingDay, o);
      if (b != null && !b.isBefore(today)) out.add(CalEvent(b, '${c.title} statement', 'Billing date', 'billing', c.id));
      final du = monthly(c.dueDay, o);
      if (du != null && !du.isBefore(today)) {
        out.add(CalEvent(du, '${c.title} payment due', c.outstanding > 0 ? 'Outstanding ₹${c.outstanding.toStringAsFixed(0)}' : 'Payment due date', 'due', c.id));
      }
    }
  }
  for (final b in d.benefits) {
    if (b.validUntil != null) out.add(CalEvent(b.validUntil!, '${b.title} ends', 'Benefit expiry', 'benefit', b.cardId));
    if (b.reminder != null) out.add(CalEvent(b.reminder!, b.title, 'Benefit reminder', 'renewal', b.cardId));
  }
  for (final s in d.subs.where((s) => s.active)) {
    var r = s.renewal;
    var guard = 0;
    while (r.isBefore(today) && guard++ < 600) {
      r = s.yearly ? DateTime(r.year + 1, r.month, r.day) : DateTime(r.year, r.month + 1, r.day);
    }
    while (!r.isAfter(end) && guard++ < 1200) {
      out.add(CalEvent(r, '${s.name} renews', '₹${s.amount.toStringAsFixed(0)} · ${s.yearly ? 'yearly' : 'monthly'}', 'sub', s.cardId));
      r = s.yearly ? DateTime(r.year + 1, r.month, r.day) : DateTime(r.year, r.month + 1, r.day);
    }
  }
  for (final l in d.loans.where((l) => l.outstanding > 0)) {
    for (var o = 0; o < monthsAhead; o++) {
      final m = monthly(l.start.day, o);
      if (m != null && !m.isBefore(today) && !m.isAfter(l.end)) {
        out.add(CalEvent(m, '${l.name} EMI', '₹${l.emi.toStringAsFixed(0)} · ${l.lender}', 'emi'));
      }
    }
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}
