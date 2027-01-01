import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/routes/app_routes.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Whether this device can do biometric unlock (used to decide if the check applies).
final biometricsAvailableProvider = FutureProvider<bool>((ref) => ref.read(vaultServiceProvider).biometricsAvailable());

/// Weighted score of the vault's security posture, with a fix for each issue.
class SecurityHealthScreen extends ConsumerWidget {
  const SecurityHealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dataProvider);
    final bio = ref.watch(biometricsAvailableProvider).value ?? false;
    final r = assessSecurity(d, biometricsAvailable: bio);
    final col = healthColor(r.score);
    final passed = r.checks.where((c) => c.ok).toList();

    return Screen(title: 'Security health', subtitle: 'Checked on this device', children: [
      Glass(
        tint: [col.withValues(alpha: .18), col.withValues(alpha: .03)],
        child: Row(children: [
          Ring(r.score / 100, label: '${r.score}', caption: 'of 100', size: 112, color: col),
          const SizedBox(width: 18),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.grade, style: T.h1.copyWith(color: col)),
            const SizedBox(height: 4),
            Text(r.issues.isEmpty ? 'All ${r.checks.length} checks passed.' : '${passed.length} of ${r.checks.length} checks passed.', style: T.muted),
            const SizedBox(height: 10),
            Progress(r.score / 100, color: col),
          ])),
        ]),
      ).rise(),
      if (r.issues.isNotEmpty) ...[
        const SectionHeader('To improve'),
        for (final (i, c) in r.issues.indexed)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: _CheckTile(c, onFix: () => _fix(context, ref, c))).rise(i.clamp(0, 6)),
      ],
      if (passed.isNotEmpty) ...[
        const SectionHeader('Passing'),
        Glass(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            for (final (i, c) in passed.indexed) ...[
              if (i > 0) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.check_circle_rounded, color: C.good, size: 20),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.title, style: T.h3.copyWith(fontSize: 14.5)),
                    Text(c.detail, style: T.caption),
                  ])),
                ]),
              ),
            ],
          ]),
        ).rise(2),
      ],
      const SizedBox(height: 14),
      Text('The score only looks at settings and data inside this vault. It is a checklist, not a guarantee.', style: T.caption),
    ]);
  }

  Future<void> _fix(BuildContext context, WidgetRef ref, HealthCheck c) async {
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    switch (c.fix) {
      case HealthFix.backup:
      case HealthFix.autoBackup:
        go(const BackupScreen());
      case HealthFix.biometrics:
        await setBiometrics(context, ref, true);
      case HealthFix.autoLock:
        await pickAutoLock(context, ref);
      case HealthFix.reminders:
        go(const RemindersScreen());
      case HealthFix.cards:
        if (c.cardIds.isNotEmpty) openCard(context, c.cardIds.first);
      case HealthFix.none:
        break;
    }
  }
}

class _CheckTile extends StatelessWidget {
  final HealthCheck c;
  final VoidCallback onFix;
  const _CheckTile(this.c, {required this.onFix});

  String get _action => switch (c.fix) {
        HealthFix.backup => 'Back up now',
        HealthFix.autoBackup => 'Set up',
        HealthFix.biometrics => 'Turn on',
        HealthFix.autoLock => 'Change',
        HealthFix.reminders => 'Open reminders',
        HealthFix.cards => c.cardIds.length > 1 ? 'Open first card' : 'Open card',
        HealthFix.none => '',
      };

  @override
  Widget build(BuildContext context) {
    final col = c.weight >= 14 ? C.bad : C.warn;
    return Glass(
      tint: [col.withValues(alpha: .12), col.withValues(alpha: .02)],
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(c.weight >= 14 ? Icons.error_outline_rounded : Icons.info_outline_rounded, color: col, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(c.title, style: T.h3)),
              Text('+${c.weight}', style: T.caption.copyWith(color: col)),
            ]),
            const SizedBox(height: 2),
            Text(c.detail, style: T.muted),
            if (c.fix != HealthFix.none) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onFix,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16, color: C.gold),
                  label: Text(_action, style: T.h3.copyWith(color: C.gold, fontSize: 13.5)),
                ),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}
