import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:cardvault/core/data/blob_backend.dart';
import 'package:cardvault/core/security/crypto.dart';

/// Name of the primary vault dataset. A decoy vault uses [kDecoyVault].
const kMainVault = 'main';
const kDecoyVault = 'decoy';

/// Storage abstraction behind the repository.
///  * Android / iOS  -> [SqlCipherStore] (AES-256 encrypted SQLite).
///  * Windows / web  -> [EncryptedBlobStore] (AES-256-GCM sealed file / browser blob).
///  * Tests          -> [MemoryStore].
///
/// Each store can hold several independent datasets ([open] `name`), each encrypted under
/// its own key — used to keep the decoy vault physically separate from the real one.
abstract class RecordStore {
  Future<void> open(String hexKey, {String name = kMainVault});
  Future<Map<String, List<Map<String, dynamic>>>> loadAll();
  Future<void> put(String kind, String id, Map<String, dynamic> data);
  Future<void> remove(String kind, String id);
  Future<void> wipe();
  Future<void> close();

  /// Permanently deletes the dataset [name] (must not be the open one).
  Future<void> drop(String name);
}

/// Encrypted SQLite (SQLCipher). One generic table keeps every module's CRUD
/// transactional and migration-friendly (JSON payload per row).
class SqlCipherStore implements RecordStore {
  Database? _db;
  static String _file(String name) => name == kMainVault ? 'cardvault.db' : 'cardvault_$name.db';

  /// iOS keeps the database in Application Support: the Documents folder is shown in the Files
  /// app (that is where automatic backups go), and the database must not sit next to them.
  static Future<String> _dir() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return getDatabasesPath();
    final d = Directory(p.join((await getApplicationSupportDirectory()).path, 'db'));
    if (!await d.exists()) await d.create(recursive: true);
    return d.path;
  }

  static Future<String> _path(String name) async {
    final path = p.join(await _dir(), _file(name));
    if (defaultTargetPlatform == TargetPlatform.iOS && !await File(path).exists()) {
      // one-time move from the old location (Documents) used by earlier builds
      final old = File(p.join(await getDatabasesPath(), _file(name)));
      if (await old.exists()) await old.rename(path);
    }
    return path;
  }

  @override
  Future<void> open(String hexKey, {String name = kMainVault}) async {
    await close();
    _db = await openDatabase(
      await _path(name),
      password: hexKey,
      version: 1,
      onCreate: (db, v) async {
        await db.execute('CREATE TABLE records(kind TEXT NOT NULL, id TEXT NOT NULL, data TEXT NOT NULL, PRIMARY KEY(kind,id))');
        await db.execute('CREATE INDEX idx_kind ON records(kind)');
      },
    );
    // Overwrite freed pages so deleted records do not linger inside the file.
    await _db!.rawQuery('PRAGMA secure_delete = ON');
  }

  @override
  Future<Map<String, List<Map<String, dynamic>>>> loadAll() async {
    final rows = await _db!.query('records');
    final out = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      (out[r['kind'] as String] ??= []).add(jsonDecode(r['data'] as String) as Map<String, dynamic>);
    }
    return out;
  }

  @override
  Future<void> put(String kind, String id, Map<String, dynamic> data) =>
      _db!.insert('records', {'kind': kind, 'id': id, 'data': jsonEncode(data)}, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> remove(String kind, String id) => _db!.delete('records', where: 'kind=? AND id=?', whereArgs: [kind, id]);

  @override
  Future<void> wipe() async {
    await _db?.delete('records');
    await _db?.execute('VACUUM');
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  @override
  Future<void> drop(String name) async => deleteDatabase(await _path(name));
}

/// In-memory store used by unit and widget tests.
class MemoryStore implements RecordStore {
  final Map<String, Map<String, Map<String, Map<String, dynamic>>>> _sets;
  MemoryStore() : _sets = {};

  /// A second handle on the same datasets (used to prepare another vault while one is open).
  MemoryStore.sharing(MemoryStore other) : _sets = other._sets;
  String _name = kMainVault;

  /// Records of the currently open dataset.
  Map<String, Map<String, Map<String, dynamic>>> get data => _sets.putIfAbsent(_name, () => {});

  @override
  Future<void> open(String hexKey, {String name = kMainVault}) async => _name = name;
  @override
  Future<Map<String, List<Map<String, dynamic>>>> loadAll() async =>
      data.map((k, v) => MapEntry(k, v.values.map((e) => Map<String, dynamic>.from(jsonDecode(jsonEncode(e)))).toList()));
  @override
  Future<void> put(String kind, String id, Map<String, dynamic> d) async =>
      (data[kind] ??= {})[id] = Map<String, dynamic>.from(jsonDecode(jsonEncode(d)));
  @override
  Future<void> remove(String kind, String id) async => data[kind]?.remove(id);
  @override
  Future<void> wipe() async => data.clear();
  @override
  Future<void> close() async {}
  @override
  Future<void> drop(String name) async => _sets.remove(name);
}

/// Persistent store for platforms where SQLCipher is unavailable. The whole record set is kept
/// in memory while unlocked and written back as ONE AES-256-GCM sealed blob under a sub-key of
/// the vault key — nothing readable ever touches disk / localStorage.
class EncryptedBlobStore extends MemoryStore {
  final BlobBackend backend;
  Uint8List? _key;
  EncryptedBlobStore(this.backend);

  static String _file(String name) => name == kMainVault ? 'records.enc' : 'records_$name.enc';

  @override
  Future<void> open(String hexKey, {String name = kMainVault}) async {
    _sets.clear();
    _name = name;
    _key = await Crypt.subKey(Crypt.unhex(hexKey), 'records');
    final blob = await backend.read(_file(name));
    if (blob != null) {
      final plain = await Crypt.open(_key!, blob);
      final m = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      for (final k in m.keys) {
        data[k] = {for (final r in (m[k] as List)) (r as Map<String, dynamic>)['id'] as String: Map<String, dynamic>.from(r)};
      }
    }
  }

  Future<void> _flush() async {
    if (_key == null) return;
    final out = {for (final e in data.entries) e.key: e.value.values.toList()};
    await backend.write(_file(_name), await Crypt.seal(_key!, utf8.encode(jsonEncode(out))));
  }

  @override
  Future<void> put(String kind, String id, Map<String, dynamic> d) async {
    await super.put(kind, id, d);
    await _flush();
  }

  @override
  Future<void> remove(String kind, String id) async {
    await super.remove(kind, id);
    await _flush();
  }

  @override
  Future<void> wipe() async {
    await super.wipe();
    await backend.delete(_file(_name));
  }

  @override
  Future<void> close() async {
    _sets.clear();
    _key = null;
  }

  @override
  Future<void> drop(String name) => backend.delete(_file(name));
}

bool get isMobile => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

RecordStore createStore() => isMobile ? SqlCipherStore() : EncryptedBlobStore(createBlobBackend());
