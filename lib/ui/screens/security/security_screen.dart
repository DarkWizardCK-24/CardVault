import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

const kAutoLockOptions = {'Immediately': 1, '30 seconds': 30, '1 minute': 60, '5 minutes': 300, '15 minutes': 900, 'Never': 0};

/// Picks the auto-lock delay. Shared with the security health screen.
Future<void> pickAutoLock(BuildContext context, WidgetRef ref) async {
  final st = ref.read(dataProvider).settings;
  final v = await sheet<int>(context, SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
    for (final e in kAutoLockOptions.entries)
      ListTile(title: Text(e.key), trailing: st.autoLockSeconds == e.value ? const Icon(Icons.check_rounded, color: C.gold) : null, onTap: () => Navigator.pop(context, e.value)),
  ])));
  if (v != null) {
    st.autoLockSeconds = v;
    await ref.read(dataProvider.notifier).saveSettings(st);
  }
}

/// Turns biometric unlock on/off. Inside the decoy vault only the setting changes — the
/// Keychain/Keystore key always belongs to the real vault.
Future<void> setBiometrics(BuildContext context, WidgetRef ref, bool v) async {
  final st = ref.read(dataProvider).settings;
  final svc = ref.read(vaultServiceProvider);
  final auth = ref.read(authProvider.notifier);
  if (v) {
    if (!await svc.biometricsAvailable()) {
      if (context.mounted) toast(context, 'No biometrics enrolled on this device');
      return;
    }
    if (!auth.isDecoy && !await svc.enableBiometrics(auth.rootKey!)) return;
  } else if (!auth.isDecoy) {
    await svc.disableBiometrics();
  }
  st.biometrics = v;
  await ref.read(dataProvider.notifier).saveSettings(st);
}

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});
  @override
  ConsumerState<SecurityScreen> createState() => _SecurityState();
}

class _SecurityState extends ConsumerState<SecurityScreen> {
  bool? _hasDecoy;
  bool _bioAvail = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final svc = ref.read(vaultServiceProvider);
    final has = await svc.hasDecoy();
    final bio = await svc.biometricsAvailable();
    if (mounted) {
      setState(() {
        _hasDecoy = has;
        _bioAvail = bio;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dataProvider);
    final st = d.settings;
    final n = ref.read(dataProvider.notifier);
    final decoyMode = ref.read(authProvider.notifier).isDecoy;
    final tLabel = kAutoLockOptions.entries.firstWhere((e) => e.value == st.autoLockSeconds, orElse: () => const MapEntry('1 minute', 60)).key;
    final report = assessSecurity(d, biometricsAvailable: _bioAvail);
    final scoreColor = healthColor(report.score);

    return Screen(title: 'Security', subtitle: 'Your vault, your keys', children: [
      Glass(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SecurityHealthScreen())),
        tint: [scoreColor.withValues(alpha: .16), scoreColor.withValues(alpha: .03)],
        child: Row(children: [
          Ring(report.score / 100, label: '${report.score}', caption: 'score', size: 74, color: scoreColor),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Security health · ${report.grade}', style: T.h3),
            const SizedBox(height: 2),
            Text(report.issues.isEmpty ? 'Everything checks out.' : '${report.issues.length} thing${report.issues.length == 1 ? '' : 's'} to improve — tap to review.', style: T.muted),
          ])),
          const Icon(Icons.chevron_right_rounded, color: C.muted),
        ]),
      ).rise(),
      const SectionHeader('Unlock'),
      Glass(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: Column(children: [
        SwitchListTile(
          secondary: const Icon(Icons.fingerprint_rounded, color: C.gold),
          title: Text('Biometric unlock', style: T.body), subtitle: Text('Face ID / fingerprint', style: T.muted), value: st.biometrics,
          onChanged: (v) => setBiometrics(context, ref, v),
        ),
        ListTile(
          leading: const Icon(Icons.timer_outlined, color: C.gold),
          title: Text('Auto-lock', style: T.body), subtitle: Text('After $tLabel of inactivity', style: T.muted), trailing: const Icon(Icons.chevron_right_rounded, color: C.muted),
          onTap: () => pickAutoLock(context, ref),
        ),
        ListTile(leading: const Icon(Icons.password_rounded, color: C.gold), title: Text('Change master password', style: T.body), trailing: const Icon(Icons.chevron_right_rounded, color: C.muted), onTap: () => _changePassword(context)),
        ListTile(leading: const Icon(Icons.key_rounded, color: C.gold), title: Text('New recovery code', style: T.body), subtitle: Text('Invalidates the old one', style: T.muted), trailing: const Icon(Icons.chevron_right_rounded, color: C.muted), onTap: () => _newRecovery(context)),
      ])).rise(1),
      if (!decoyMode && _hasDecoy != null) ...[
        const SectionHeader('Decoy vault'),
        Glass(
          tint: [C.violet.withValues(alpha: .14), C.violet.withValues(alpha: .03)],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const IconBadge(Icons.theater_comedy_outlined, color: C.violet),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_hasDecoy! ? 'Decoy password is set' : 'Panic mode', style: T.h3),
                Text(
                  _hasDecoy!
                      ? 'Unlocking with the decoy password opens a separate, harmless vault. It looks and works like the real one.'
                      : 'Set a second password that opens a separate, harmless vault — for when someone forces you to unlock.',
                  style: T.muted,
                ),
              ])),
            ]),
            const SizedBox(height: 14),
            if (_hasDecoy!)
              Row(children: [
                Expanded(child: GoldButton('Change', icon: Icons.edit_outlined, outline: true, onTap: () => _setupDecoy(context, replace: true))),
                const SizedBox(width: 10),
                Expanded(child: GoldButton('Remove', icon: Icons.delete_outline_rounded, outline: true, onTap: () => _removeDecoy(context))),
              ])
            else
              GoldButton('Set up decoy vault', icon: Icons.add_moderator_outlined, onTap: () => _setupDecoy(context)),
          ]),
        ).rise(2),
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 4, right: 4),
          child: Text('Fill the decoy with a card or two by unlocking with the decoy password. Biometric unlock always opens the real vault.', style: T.caption),
        ),
      ],
      const SectionHeader('Privacy'),
      Glass(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: Column(children: [
        SwitchListTile(title: Text('Hide expiry on card faces', style: T.body), value: st.hideExpiryOnDeck, onChanged: (v) async {
          st.hideExpiryOnDeck = v;
          for (final c in d.cards) {
            c.showExpiry = !v;
            await n.saveCard(c);
          }
          await n.saveSettings(st);
        }),
        const ListTile(leading: Icon(Icons.visibility_off_outlined, color: C.silver), title: Text('App-switcher preview hidden'), subtitle: Text('Content is covered when the app is backgrounded')),
        const ListTile(leading: Icon(Icons.content_paste_off_outlined, color: C.silver), title: Text('Clipboard clears after 30s'), subtitle: Text('Applies to every copied detail')),
        const ListTile(leading: Icon(Icons.fingerprint_rounded, color: C.silver), title: Text('Secrets need re-authentication'), subtitle: Text('Card number, CVV, PIN and secret notes are revealed only after Face ID / fingerprint or your master password')),
      ])).rise(3),
      const SizedBox(height: 14),
      Text('Encryption protects data at rest. It cannot protect a device that is already compromised (malware, jailbreak/root) — keep your OS updated and your device locked.', style: T.caption),
    ]);
  }

  Future<void> _changePassword(BuildContext context) async {
    final cur = TextEditingController(), nw = TextEditingController();
    final decoy = ref.read(authProvider.notifier).isDecoy;
    String? err;
    await sheet(context, StatefulBuilder(builder: (ctx, set) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Change master password', style: T.h1), const SizedBox(height: 14),
        TextField(controller: cur, obscureText: true, decoration: const InputDecoration(labelText: 'Current password')), const SizedBox(height: 12),
        TextField(controller: nw, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: T.muted.copyWith(color: C.bad))),
        const SizedBox(height: 16),
        GoldButton('Update password', onTap: () async {
          final svc = ref.read(vaultServiceProvider);
          try {
            if (!await svc.verify(cur.text, decoy: decoy)) throw AuthFailure('Incorrect current password');
            await svc.changePassword(ref.read(authProvider.notifier).rootKey!, nw.text, decoy: decoy);
            if (ctx.mounted) Navigator.pop(ctx);
            if (context.mounted) toast(context, 'Master password updated');
          } on AuthFailure catch (e) {
            set(() => err = e.message);
          }
        }),
      ]),
    )));
  }

  Future<void> _newRecovery(BuildContext context) async {
    if (!await confirm(context, 'Generate new recovery code?', 'Your previous recovery code will stop working.', action: 'Generate')) return;
    final auth = ref.read(authProvider.notifier);
    final code = await ref.read(vaultServiceProvider).regenerateRecovery(auth.rootKey!, decoy: auth.isDecoy);
    if (!context.mounted) return;
    await showDialog(context: context, barrierDismissible: false, builder: (c) => AlertDialog(
      title: const Text('New recovery code'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Write it down now. It will not be shown again.', style: T.muted), const SizedBox(height: 14),
        SelectableText(code, textAlign: TextAlign.center, style: T.num(20, c: C.gold).copyWith(letterSpacing: 1.2, height: 1.6)),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('I saved it', style: TextStyle(color: C.gold)))],
    ));
  }

  Future<void> _setupDecoy(BuildContext context, {bool replace = false}) async {
    if (replace && !await confirm(context, 'Replace the decoy vault?', 'The current decoy vault and everything in it will be erased.', action: 'Replace', danger: true)) return;
    if (!context.mounted || !await stepUpAuth(context, ref)) return;
    if (!context.mounted) return;
    final a = TextEditingController(), b = TextEditingController();
    String? err;
    var busy = false;
    final ok = await sheet<bool>(context, StatefulBuilder(builder: (ctx, set) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Decoy password', style: T.h1), const SizedBox(height: 6),
        Text('Use something you could plausibly give up. It must be different from your master password.', style: T.muted),
        const SizedBox(height: 14),
        TextField(controller: a, obscureText: true, autocorrect: false, decoration: const InputDecoration(labelText: 'Decoy password')), const SizedBox(height: 12),
        TextField(controller: b, obscureText: true, autocorrect: false, decoration: const InputDecoration(labelText: 'Repeat decoy password')),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: T.muted.copyWith(color: C.bad))),
        const SizedBox(height: 16),
        GoldButton('Create decoy vault', busy: busy, onTap: () async {
          if (a.text != b.text) return set(() => err = 'Passwords do not match');
          set(() => (busy, err) = (true, null));
          try {
            await ref.read(authProvider.notifier).setupDecoy(a.text);
            if (ctx.mounted) Navigator.pop(ctx, true);
          } on AuthFailure catch (e) {
            set(() => (busy, err) = (false, e.message));
          }
        }),
      ]),
    )));
    a.dispose();
    b.dispose();
    if (ok == true) {
      await _refresh();
      if (context.mounted) toast(context, 'Decoy vault ready');
    }
  }

  Future<void> _removeDecoy(BuildContext context) async {
    if (!await confirm(context, 'Remove decoy vault?', 'The decoy password stops working and the decoy vault is erased.', action: 'Remove', danger: true)) return;
    await ref.read(authProvider.notifier).removeDecoy();
    await _refresh();
    if (context.mounted) toast(context, 'Decoy vault removed');
  }
}

Color healthColor(int score) => score >= 90 ? C.good : (score >= 75 ? C.teal : (score >= 50 ? C.warn : C.bad));
