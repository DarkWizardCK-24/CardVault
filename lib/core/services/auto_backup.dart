import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:cardvault/core/data/repo.dart';

/// Writes rotating encrypted `.cvbackup` files on a schedule.
///
/// Vault data is only readable while unlocked, so a due backup runs the next time the vault is
/// opened (and when the app returns to the foreground while unlocked) — never in the background
/// with the key in memory. Destinations:
///  * default — the app's own `Backups` folder (iOS: visible in Files › On My iPhone › CardVault;
///    Android: Android/data/…/files/Backups; desktop: Documents/CardVault Backups);
///  * Android — any folder picked through the system picker (a `content://` tree, written via SAF);
///  * desktop — any folder path.
class AutoBackupService {
  static const prefix = 'cardvault-auto-';
  static const _saf = MethodChannel('cardvault/saf');

  static bool get supported => !kIsWeb;
  static bool get canPickFolder => !kIsWeb && !Platform.isIOS;

  static Future<String> defaultDir() async {
    if (Platform.isAndroid) {
      final ext = await getExternalStorageDirectory();
      return p.join((ext ?? await getApplicationDocumentsDirectory()).path, 'Backups');
    }
    final docs = await getApplicationDocumentsDirectory();
    return p.join(docs.path, Platform.isIOS ? 'Backups' : 'CardVault Backups');
  }

  static Future<String> resolveDir(Settings s) async => s.backupDir ?? await defaultDir();

  /// Human-readable destination.
  static Future<String> describe(Settings s) async {
    final d = s.backupDir;
    if (d == null) {
      if (kIsWeb) return 'Not available on web';
      return Platform.isIOS ? 'Files › On My iPhone › CardVault › Backups' : (Platform.isAndroid ? 'App storage › Backups' : await defaultDir());
    }
    if (d.startsWith('content://')) return Uri.decodeComponent(d.split('/tree/').last).replaceFirst('primary:', 'Internal storage › ').replaceAll('/', ' › ');
    return d;
  }

  static bool isDue(Settings s, [DateTime? now]) {
    if (!s.autoBackup || (s.backupPassword ?? '').isEmpty) return false;
    final last = s.lastAutoBackup == null ? null : DateTime.tryParse(s.lastAutoBackup!);
    if (last == null) return true;
    // one hour of slack so "every 7 days" does not slip a day because of the time of unlock
    return (now ?? DateTime.now()).difference(last) >= Duration(days: s.backupEveryDays) - const Duration(hours: 1);
  }

  static String fileName(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '$prefix${t.year}-${two(t.month)}-${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}.cvbackup';
  }

  /// Android: lets the user pick a folder through the Storage Access Framework. Returns a tree URI.
  static Future<String?> pickAndroidFolder() => _saf.invokeMethod<String>('pickFolder');

  /// Writes [bytes] into [dir] and deletes older automatic backups beyond [keep]. Returns the file name.
  static Future<String> write(Uint8List bytes, String dir, {int keep = 5, DateTime? now}) async {
    final name = fileName(now ?? DateTime.now());
    if (dir.startsWith('content://')) {
      await _saf.invokeMethod('write', {'tree': dir, 'name': name, 'bytes': bytes});
    } else {
      final d = Directory(dir);
      if (!await d.exists()) await d.create(recursive: true);
      await File(p.join(dir, name)).writeAsBytes(bytes, flush: true);
    }
    await rotate(dir, keep);
    return name;
  }

  static Future<List<String>> list(String dir) async {
    List<String> names;
    if (dir.startsWith('content://')) {
      names = List<String>.from(await _saf.invokeMethod<List<dynamic>>('list', {'tree': dir, 'prefix': prefix}) ?? const []);
    } else {
      final d = Directory(dir);
      if (!await d.exists()) return [];
      names = [for (final e in d.listSync()) if (e is File) p.basename(e.path)];
    }
    return [for (final n in names) if (n.startsWith(prefix) && n.endsWith('.cvbackup')) n]..sort((a, b) => b.compareTo(a));
  }

  /// Keeps the newest [keep] automatic backups. Manual exports are never touched.
  static Future<void> rotate(String dir, int keep) async {
    final all = await list(dir);
    for (final n in all.skip(keep < 1 ? 1 : keep)) {
      if (dir.startsWith('content://')) {
        await _saf.invokeMethod('delete', {'tree': dir, 'name': n});
      } else {
        await File(p.join(dir, n)).delete();
      }
    }
  }

  /// Checks a destination by writing and removing a probe file.
  static Future<bool> canWrite(String dir) async {
    try {
      if (dir.startsWith('content://')) return await _saf.invokeMethod<bool>('probe', {'tree': dir}) ?? false;
      final d = Directory(dir);
      if (!await d.exists()) await d.create(recursive: true);
      final f = File(p.join(dir, '.cardvault-probe'));
      await f.writeAsString('ok', flush: true);
      await f.delete();
      return true;
    } catch (_) {
      return false;
    }
  }
}
