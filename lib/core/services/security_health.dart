import 'package:cardvault/core/data/repo.dart';
import 'package:cardvault/core/models/models.dart';

/// Where a health check sends the user to fix it.
enum HealthFix { backup, autoBackup, biometrics, autoLock, cards, reminders, none }

class HealthCheck {
  final String title, detail;
  final bool ok;
  final int weight; // contribution to the score
  final HealthFix fix;
  final List<String> cardIds; // cards involved, if any
  const HealthCheck(this.title, this.detail, {required this.ok, required this.weight, this.fix = HealthFix.none, this.cardIds = const []});
}

class HealthReport {
  final List<HealthCheck> checks;
  const HealthReport(this.checks);

  /// 0–100, weighted share of passed checks.
  int get score {
    final total = checks.fold(0, (a, c) => a + c.weight);
    if (total == 0) return 100;
    return (checks.where((c) => c.ok).fold(0, (a, c) => a + c.weight) * 100 / total).round();
  }

  List<HealthCheck> get issues => [...checks.where((c) => !c.ok)]..sort((a, b) => b.weight.compareTo(a.weight));
  String get grade => score >= 90 ? 'Excellent' : score >= 75 ? 'Good' : score >= 50 ? 'Needs attention' : 'At risk';
}

const _commonPins = {
  '0000', '1111', '2222', '3333', '4444', '5555', '6666', '7777', '8888', '9999', '1234', '4321', '1212', '1122',
  '1313', '2580', '0852', '1004', '2000', '2001', '1010', '6969', '4545', '7878', '1357', '2468', '0123', '9876',
  '000000', '111111', '123456', '654321', '121212', '112233', '123123', '666666', '696969', '147258', '159753',
};

/// True for PINs that are easy to guess: common lists, one repeated digit, straight runs
/// (1234 / 9876), a birth-year-like 19xx/20xx, a repeated pair, or the card's own last four.
bool isWeakPin(String pin, {String last4 = ''}) {
  final p = pin.trim();
  if (p.isEmpty) return false;
  if (_commonPins.contains(p)) return true;
  if (RegExp(r'^(\d)\1+$').hasMatch(p)) return true;
  var up = true, down = true;
  for (var i = 1; i < p.length; i++) {
    final d = p.codeUnitAt(i) - p.codeUnitAt(i - 1);
    if (d != 1) up = false;
    if (d != -1) down = false;
  }
  if (up || down) return true;
  if (p.length == 4) {
    final y = int.parse(p);
    if (y >= 1940 && y <= DateTime.now().year) return true;
    if (p.substring(0, 2) == p.substring(2)) return true; // 2525
  }
  if (p.length == 6 && p.substring(0, 2) == p.substring(2, 4) && p.substring(2, 4) == p.substring(4)) return true;
  if (last4.length == 4 && p.length == 4 && p == last4) return true;
  return false;
}

/// Scores the vault's security posture from local data only.
HealthReport assessSecurity(VaultData d, {required bool biometricsAvailable, DateTime? now}) {
  final n = now ?? DateTime.now();
  final s = d.settings;
  final checks = <HealthCheck>[];
  final last = s.lastBackupAt;
  final hasData = d.cards.isNotEmpty;

  checks.add(HealthCheck(
    'Encrypted backup exists',
    last == null ? 'No backup yet. If this device is lost, your vault is gone with it.' : 'Last backup on ${_d(last)}.',
    ok: last != null || !hasData, weight: 20, fix: HealthFix.backup,
  ));
  if (last != null) {
    final age = n.difference(last).inDays;
    checks.add(HealthCheck(
      'Backup is recent',
      age <= 30 ? 'Your latest backup is $age day${age == 1 ? '' : 's'} old.' : 'Your latest backup is $age days old — older than 30 days.',
      ok: age <= 30, weight: 12, fix: HealthFix.backup,
    ));
  }
  checks.add(HealthCheck(
    'Automatic backups',
    s.autoBackup ? 'On — every ${s.backupEveryDays} days, keeping the last ${s.backupKeep}.' : 'Off. Turn on to keep a fresh encrypted copy without thinking about it.',
    ok: s.autoBackup, weight: 8, fix: HealthFix.autoBackup,
  ));
  if (biometricsAvailable) {
    checks.add(HealthCheck(
      'Biometric unlock',
      s.biometrics ? 'On. Face ID / fingerprint is faster and keeps your master password off-screen.' : 'Off. Biometrics reduce how often your master password is typed in public.',
      ok: s.biometrics, weight: 8, fix: HealthFix.biometrics,
    ));
  }
  final lockOk = s.autoLockSeconds > 0 && s.autoLockSeconds <= 300;
  checks.add(HealthCheck(
    'Auto-lock',
    s.autoLockSeconds == 0 ? 'Never locks on its own.' : (lockOk ? 'Locks after ${_lock(s.autoLockSeconds)} of inactivity.' : 'Locks only after ${_lock(s.autoLockSeconds)}.'),
    ok: lockOk, weight: 14, fix: HealthFix.autoLock,
  ));

  final weak = [for (final c in d.liveCards) if (isWeakPin(c.pin, last4: c.last4)) c];
  checks.add(HealthCheck(
    'No easy-to-guess card PINs',
    weak.isEmpty ? 'None of your saved PINs are common patterns.' : '${weak.length} card${weak.length == 1 ? ' has' : 's have'} a PIN like 1234, a repeated digit or a year: ${weak.map((c) => c.title).join(', ')}. Change it with your bank.',
    ok: weak.isEmpty, weight: 16, fix: HealthFix.cards, cardIds: [for (final c in weak) c.id],
  ));

  final expired = [for (final c in d.cards) if (c.status == CardStatus.active && c.isExpired) c];
  checks.add(HealthCheck(
    'No expired cards marked active',
    expired.isEmpty ? 'Every active card is within its validity.' : '${expired.map((c) => c.title).join(', ')} ${expired.length == 1 ? 'has' : 'have'} expired. Update the expiry or archive ${expired.length == 1 ? 'it' : 'them'}.',
    ok: expired.isEmpty, weight: 10, fix: HealthFix.cards, cardIds: [for (final c in expired) c.id],
  ));

  final seen = <String, CardItem>{};
  final dups = <CardItem>[];
  for (final c in d.cards) {
    if (c.number.length < 12) continue;
    if (seen.containsKey(c.number)) {
      dups.add(c);
    } else {
      seen[c.number] = c;
    }
  }
  checks.add(HealthCheck(
    'No duplicate card numbers',
    dups.isEmpty ? 'Each card number is saved once.' : '${dups.length} card${dups.length == 1 ? '' : 's'} share a number with another entry.',
    ok: dups.isEmpty, weight: 4, fix: HealthFix.cards, cardIds: [for (final c in dups) c.id],
  ));

  checks.add(HealthCheck(
    'Reminders on',
    s.notificationsOn ? 'Due dates, expiries and renewals will be announced in time.' : 'Off — due dates could slip by.',
    ok: s.notificationsOn, weight: 8, fix: HealthFix.reminders,
  ));
  return HealthReport(checks);
}

String _d(DateTime d) => '${d.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.year}';
String _lock(int s) => s < 60 ? '$s seconds' : '${s ~/ 60} minute${s ~/ 60 == 1 ? '' : 's'}';
