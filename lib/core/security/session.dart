import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/data/repo.dart';
import 'package:cardvault/core/data/store.dart';
import 'package:cardvault/core/services/auto_backup.dart';
import 'package:cardvault/core/services/backup_service.dart';
import 'package:cardvault/core/services/documents.dart';
import 'package:cardvault/core/services/home_widget_sync.dart';
import 'package:cardvault/core/services/notifications.dart';
import 'package:cardvault/core/security/crypto.dart';
import 'package:cardvault/core/security/vault_service.dart';

enum AuthStatus { booting, needsSetup, locked, unlocked }

class AuthState {
  final AuthStatus status;
  final bool bioReady;
  const AuthState(this.status, {this.bioReady = false});
}

final kvProvider = Provider<SecureKv>((ref) => KeychainKv());
final vaultServiceProvider = Provider<VaultService>((ref) => VaultService(ref.read(kvProvider)));

/// Root key lives only in memory while unlocked and is dropped on lock.
class AuthController extends Notifier<AuthState> {
  Uint8List? _root;
  Uint8List? get rootKey => _root;

  /// True while the decoy vault is open. Never shown in the UI — screens only use it to keep
  /// key-changing actions (password, recovery code, biometrics, erase) inside the decoy vault.
  bool _decoy = false;
  bool get isDecoy => _decoy;

  VaultService get _svc => ref.read(vaultServiceProvider);

  @override
  AuthState build() => const AuthState(AuthStatus.booting);

  Future<void> boot() async {
    final setUp = await _svc.isSetUp();
    if (!setUp) {
      state = const AuthState(AuthStatus.needsSetup);
      return;
    }
    final bio = await _svc.hasBiometricKey() && await _svc.biometricsAvailable();
    state = AuthState(AuthStatus.locked, bioReady: bio);
  }

  Future<void> _open(Uint8List root, {bool decoy = false}) async {
    _root = root;
    _decoy = decoy;
    await ref.read(storeProvider).open(Crypt.hex(root), name: decoy ? kDecoyVault : kMainVault);
    await ref.read(dataProvider.notifier).load();
    state = AuthState(AuthStatus.unlocked, bioReady: state.bioReady);
    final d = ref.read(dataProvider);
    // ignore: unawaited_futures
    NotificationService.instance.sync(d);
    // ignore: unawaited_futures
    HomeWidgetSync.push(d);
    // ignore: unawaited_futures
    runAutoBackupIfDue();
  }

  /// Creates the vault. Returns the one-time recovery code.
  Future<String> setup(String password, {bool biometrics = false}) async {
    final r = await _svc.setup(password);
    var bio = false;
    if (biometrics && await _svc.biometricsAvailable()) bio = await _svc.enableBiometrics(r.root);
    state = AuthState(AuthStatus.locked, bioReady: bio);
    pendingRoot = r.root;
    return r.recovery;
  }

  Uint8List? pendingRoot;

  /// Called after the user confirms they saved the recovery code.
  Future<void> finishSetup({BackupPayload? restore}) async {
    final r = pendingRoot!;
    pendingRoot = null;
    await _open(r);
    final d = ref.read(dataProvider.notifier);
    if (restore != null) {
      // Device change: bring everything (and encrypted documents) back under the NEW vault key.
      await d.importAll(restore.data);
      final docs = DocumentService(r);
      for (final e in restore.docs.entries) {
        await docs.save(e.key, e.value);
      }
      final st = ref.read(dataProvider).settings..biometrics = state.bioReady;
      await d.saveSettings(st);
      await d.log('Restored from backup', 'backup');
    } else {
      await d.saveSettings(Settings(biometrics: state.bioReady));
    }
    // ignore: unawaited_futures
    NotificationService.instance.sync(ref.read(dataProvider));
  }

  /// Unlocks with the master password — or the decoy password, which opens the decoy vault.
  Future<void> unlockWithPassword(String pw) async {
    final r = await _svc.unlock(pw);
    await _open(r.root, decoy: r.decoy);
  }

  Future<bool> unlockWithBiometrics() async {
    final k = await _svc.unlockWithBiometrics();
    if (k == null) return false;
    await _open(k);
    return true;
  }

  Future<void> recover(String code, String newPw) async => _open(await _svc.recover(code, newPw));

  Future<void> lock() async {
    if (state.status != AuthStatus.unlocked) return;
    _root = null;
    _decoy = false;
    await ref.read(storeProvider).close();
    ref.read(dataProvider.notifier).clear();
    final bio = await _svc.hasBiometricKey() && await _svc.biometricsAvailable();
    state = AuthState(AuthStatus.locked, bioReady: bio);
  }

  // ---- Decoy vault management (only reachable from the real vault) ----

  /// Creates the decoy vault with its own key and an empty encrypted dataset.
  Future<void> setupDecoy(String password) async {
    final store = ref.read(storeProvider);
    final root = await _svc.setupDecoy(password);
    // Initialise the decoy dataset in a throwaway store instance so the open vault is untouched.
    final side = createStoreLike(store);
    await side.drop(kDecoyVault);
    await side.open(Crypt.hex(root), name: kDecoyVault);
    await side.put('settings', 'main', Settings().toMap());
    await side.close();
  }

  Future<void> removeDecoy() async {
    await _svc.removeDecoy();
    await createStoreLike(ref.read(storeProvider)).drop(kDecoyVault);
  }

  /// Destroys the vault completely (keys + data). Inside the decoy vault only the decoy's own
  /// data is cleared and the app locks, so the real vault is never at risk.
  Future<void> destroy() async {
    if (_decoy) {
      await ref.read(dataProvider.notifier).wipeAll();
      await ref.read(dataProvider.notifier).saveSettings(Settings());
      await lock();
      return;
    }
    await ref.read(dataProvider.notifier).wipeAll();
    await ref.read(storeProvider).close();
    await ref.read(storeProvider).drop(kDecoyVault);
    await _svc.wipeKeys();
    await NotificationService.instance.cancelAll();
    await HomeWidgetSync.clear();
    _root = null;
    _decoy = false;
    state = const AuthState(AuthStatus.needsSetup);
  }

  // ---- Automatic backups ----
  bool _backingUp = false;

  /// Writes an automatic encrypted backup when one is due (or now when [force]).
  /// Returns the file name written, or null when nothing was due.
  Future<String?> runAutoBackupIfDue({bool force = false}) async {
    final root = _root;
    if (root == null || _backingUp || !AutoBackupService.supported) return null;
    final st = ref.read(dataProvider).settings;
    if (!force && !AutoBackupService.isDue(st)) return null;
    if ((st.backupPassword ?? '').isEmpty) return null;
    _backingUp = true;
    try {
      final docs = <String, Uint8List>{};
      final svc = DocumentService(root);
      for (final doc in ref.read(dataProvider).docs) {
        try {
          docs[doc.id] = await svc.read(doc.id);
        } catch (_) {}
      }
      final n = ref.read(dataProvider.notifier);
      final bytes = await BackupService.build(data: n.exportAll(), docs: docs, password: st.backupPassword!);
      final dir = await AutoBackupService.resolveDir(st);
      final name = await AutoBackupService.write(bytes, dir, keep: st.backupKeep);
      if (_root == null) return name; // locked meanwhile — state already cleared
      final now = DateTime.now().toIso8601String();
      await n.saveSettings(ref.read(dataProvider).settings
        ..lastAutoBackup = now
        ..lastBackup = now);
      await n.log('Automatic backup saved', 'backup');
      return name;
    } catch (e) {
      if (!force) {
        await NotificationService.instance.showNow('Automatic backup failed', 'Open CardVault › Backup to check the backup folder.');
      }
      if (force) rethrow;
      return null;
    } finally {
      _backingUp = false;
    }
  }
}

/// A second store of the same kind as [s] (same backend), used to prepare another dataset.
RecordStore createStoreLike(RecordStore s) => switch (s) {
      EncryptedBlobStore b => EncryptedBlobStore(b.backend),
      SqlCipherStore() => SqlCipherStore(),
      MemoryStore m => MemoryStore.sharing(m), // tests
      _ => createStore(),
    };

final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);
