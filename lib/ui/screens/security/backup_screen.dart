import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Encrypted export / import and automatic backups — the way to move to a new device or keep a safe copy.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});
  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool busy = false, autoBusy = false;
  String? _where;
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    _loadAuto();
  }

  Future<void> _loadAuto() async {
    if (!AutoBackupService.supported) return;
    final st = ref.read(dataProvider).settings;
    String where;
    try {
      where = await AutoBackupService.describe(st);
    } catch (_) {
      where = 'App storage › Backups';
    }
    var recent = const <String>[];
    try {
      recent = await AutoBackupService.list(await AutoBackupService.resolveDir(st));
    } catch (_) {}
    if (mounted) {
      setState(() {
        _where = where;
        _recent = recent;
      });
    }
  }

  Future<void> export() async {
    final pw = await askBackupPassword(context, 'Encrypt backup',
        confirmIt: true, message: 'Choose a password for this backup file. You will need it to restore — it cannot be recovered.');
    if (pw == null || !mounted) return;
    setState(() => busy = true);
    try {
      final svc = docService(ref);
      final d = ref.read(dataProvider);
      final docs = <String, Uint8List>{};
      for (final doc in d.docs) {
        try {
          docs[doc.id] = await svc.read(doc.id);
        } catch (_) {}
      }
      final bytes = await BackupService.build(data: ref.read(dataProvider.notifier).exportAll(), docs: docs, password: pw);
      final path = await FilePicker.saveFile(dialogTitle: 'Save encrypted backup', fileName: BackupService.fileName(), bytes: bytes);
      if (path != null) {
        final st = ref.read(dataProvider).settings..lastBackup = DateTime.now().toIso8601String();
        await ref.read(dataProvider.notifier).saveSettings(st);
        if (mounted) toast(context, 'Encrypted backup saved');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> import() async {
    final picked = await FilePicker.pickFile();
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    final pw = await askBackupPassword(context, 'Backup password');
    if (pw == null || !mounted) return;
    setState(() => busy = true);
    try {
      final payload = await BackupService.open(bytes, pw);
      if (!mounted) return;
      final ok = await confirm(context, 'Replace current data?', 'This backup holds ${payload.summary}.\n\nRestoring overwrites everything currently in this vault.', action: 'Restore', danger: true);
      if (!ok) return;
      final svc = docService(ref);
      await ref.read(dataProvider.notifier).importAll(payload.data);
      for (final e in payload.docs.entries) {
        await svc.save(e.key, e.value);
      }
      NotificationService.instance.sync(ref.read(dataProvider));
      HomeWidgetSync.push(ref.read(dataProvider));
      if (mounted) toast(context, 'Backup restored');
    } on AuthFailure catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ---------------------------------------------------------------- automatic
  Future<void> _save(void Function(Settings s) f) async {
    final st = ref.read(dataProvider).settings;
    f(st);
    await ref.read(dataProvider.notifier).saveSettings(st);
    await _loadAuto();
  }

  Future<void> _toggleAuto(bool on) async {
    if (!on) return _save((s) => s.autoBackup = false);
    final st = ref.read(dataProvider).settings;
    var pw = st.backupPassword;
    if ((pw ?? '').isEmpty) {
      pw = await askBackupPassword(context, 'Password for automatic backups', confirmIt: true,
          message: 'Every automatic backup is encrypted with this password. You will need it to restore — it cannot be recovered.');
      if (pw == null) return;
    }
    final dir = await AutoBackupService.resolveDir(st);
    if (!await AutoBackupService.canWrite(dir)) {
      if (mounted) toast(context, 'That folder is not writable — choose another one');
      return;
    }
    await _save((s) => s
      ..autoBackup = true
      ..backupPassword = pw);
    await _runNow(quiet: true);
  }

  Future<void> _changePassword() async {
    final pw = await askBackupPassword(context, 'New automatic-backup password', confirmIt: true,
        message: 'Applies to future automatic backups. Older files keep the password they were made with.');
    if (pw == null) return;
    await _save((s) => s.backupPassword = pw);
    if (mounted) toast(context, 'Password updated for future backups');
  }

  Future<void> _pickFolder() async {
    String? dir;
    try {
      dir = isAndroid ? await AutoBackupService.pickAndroidFolder() : (await FilePicker.pickDirectory(dialogTitle: 'Folder for automatic backups'))?.toFilePath();
    } on PlatformException catch (e) {
      if (mounted) toast(context, e.message ?? 'Could not open the folder picker');
      return;
    }
    if (dir == null) return;
    if (!await AutoBackupService.canWrite(dir)) {
      if (mounted) toast(context, 'CardVault cannot write to that folder');
      return;
    }
    await _save((s) => s.backupDir = dir);
    if (mounted) toast(context, 'Backups will be saved there');
  }

  Future<void> _runNow({bool quiet = false}) async {
    setState(() => autoBusy = true);
    try {
      final name = await ref.read(authProvider.notifier).runAutoBackupIfDue(force: true);
      await _loadAuto();
      if (mounted && name != null && !quiet) toast(context, 'Saved $name');
      if (mounted && name != null && quiet) toast(context, 'Automatic backups on — first copy saved');
    } catch (e) {
      if (mounted) toast(context, 'Backup failed: ${e is PlatformException ? e.message : e}');
    } finally {
      if (mounted) setState(() => autoBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dataProvider);
    final st = d.settings;
    final last = st.lastBackupAt;
    final stale = last == null || DateTime.now().difference(last).inDays > 30;
    final col = stale ? C.rose : C.good;
    return Screen(title: 'Backup & restore', subtitle: 'Encrypted files only', children: [
      Glass(
        tint: [col.withValues(alpha: .14), col.withValues(alpha: .03)],
        child: Row(children: [
          IconBadge(stale ? Icons.cloud_off_rounded : Icons.cloud_done_rounded, color: col),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(last == null ? 'No backup yet' : 'Last backup ${relDays(last).toLowerCase()}', style: T.h3),
              Text('AES-256 encrypted with a password you choose. CardVault never uploads anything — you decide where the file goes.', style: T.muted),
            ]),
          ),
        ]),
      ).rise(),
      const SectionHeader('In your backup'),
      StatGrid(minTile: 130, tileHeight: 124, children: [
        StatTile('Cards', '${d.cards.length}', Icons.credit_card_rounded),
        StatTile('Documents', '${d.docs.length}', Icons.folder_rounded),
        StatTile('Transactions', '${d.txns.length}', Icons.receipt_long_outlined),
        StatTile('Budgets', '${d.budgets.length}', Icons.donut_large_rounded),
      ]).rise(1),
      const SizedBox(height: 18),
      GoldButton('Export encrypted backup', icon: Icons.upload_rounded, busy: busy, onTap: export).rise(2),
      const SizedBox(height: 12),
      GoldButton('Restore from backup', icon: Icons.download_rounded, outline: true, onTap: busy ? null : import).rise(3),
      if (AutoBackupService.supported) ...[
        const SectionHeader('Automatic backups'),
        Glass(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SwitchListTile(
              secondary: const Icon(Icons.autorenew_rounded, color: C.gold),
              title: Text('Back up automatically', style: T.body),
              subtitle: Text(st.autoBackup
                  ? (st.lastAutoBackup == null ? 'Waiting for the first run' : 'Last run ${relDays(DateTime.parse(st.lastAutoBackup!)).toLowerCase()}')
                  : 'Encrypted copies on a schedule', style: T.muted),
              value: st.autoBackup,
              onChanged: (v) => _toggleAuto(v),
            ),
            if (st.autoBackup) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('HOW OFTEN', style: T.caption.copyWith(color: C.gold)),
                  const SizedBox(height: 8),
                  SegmentedPick(const ['Daily', 'Weekly', 'Monthly'], switch (st.backupEveryDays) { 1 => 0, 30 => 2, _ => 1 },
                      (i) => _save((s) => s.backupEveryDays = const [1, 7, 30][i])),
                  const SizedBox(height: 14),
                  Text('KEEP', style: T.caption.copyWith(color: C.gold)),
                  const SizedBox(height: 8),
                  SegmentedPick(const ['Last 3', 'Last 5', 'Last 10'], switch (st.backupKeep) { 3 => 0, 10 => 2, _ => 1 },
                      (i) => _save((s) => s.backupKeep = const [3, 5, 10][i])),
                ]),
              ),
              const SizedBox(height: 6),
              ListTile(
                leading: const Icon(Icons.folder_open_rounded, color: C.gold),
                title: Text('Save to', style: T.body),
                subtitle: Text(_where ?? '…', style: T.muted, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: AutoBackupService.canPickFolder ? TextButton(onPressed: _pickFolder, child: const Text('Change')) : null,
              ),
              if (st.backupDir != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: () => _save((s) => s.backupDir = null), child: const Text('Use the app’s own folder')),
                ),
              ListTile(
                leading: const Icon(Icons.password_rounded, color: C.gold),
                title: Text('Backup password', style: T.body),
                subtitle: Text('Stored only inside this encrypted vault', style: T.muted),
                trailing: TextButton(onPressed: _changePassword, child: const Text('Change')),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: GoldButton('Back up now', icon: Icons.backup_rounded, outline: true, busy: autoBusy, onTap: _runNow),
              ),
              if (_recent.isNotEmpty) ...[
                Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 6), child: Text('RECENT AUTOMATIC BACKUPS', style: T.caption.copyWith(color: C.gold))),
                for (final f in _recent.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                    child: Row(children: [
                      const Icon(Icons.lock_outline_rounded, size: 14, color: C.muted),
                      const SizedBox(width: 8),
                      Expanded(child: Text(f, style: T.caption.copyWith(color: C.text), overflow: TextOverflow.ellipsis)),
                    ]),
                  ),
              ],
            ],
          ]),
        ).rise(4),
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 4, right: 4),
          child: Text(
            '${isAndroid ? 'Pick a folder such as Documents so copies survive reinstalling the app. ' : ''}${isIOS ? 'Copies appear in the Files app under On My iPhone › CardVault — include them in your iCloud or computer backup. ' : ''}'
            'Backups run while the vault is unlocked, the next time one is due — your data is never read in the background.',
            style: T.caption,
          ),
        ),
      ],
      const SectionHeader('Moving to a new device?'),
      for (final (i, s) in [
        'Export an encrypted backup here and copy the file to the new device (cloud drive, USB, AirDrop — it is useless without the password).',
        'Install CardVault on the new device. On the first screen choose “Restore from a backup”.',
        'Enter the backup password, then set a new master password for the new device. Cards, documents and settings come back exactly as they were.',
      ].indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 26, height: 26, alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.gold.withValues(alpha: .6))),
              child: Text('${i + 1}', style: T.caption.copyWith(color: C.gold)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(s, style: T.body)),
          ]),
        ),
      const SizedBox(height: 8),
      Text('Includes cards, benefits, transactions, budgets, payments, subscriptions, loans, goals, contacts and documents. Your master password, recovery code and automatic-backup password are never part of a backup.', style: T.caption),
    ]);
  }
}
