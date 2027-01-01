import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// One gentle nudge at a time: a stale/missing backup first (device-change insurance),
/// otherwise a low security-health score.
class BackupReminderBanner extends ConsumerWidget {
  final VaultData data;
  const BackupReminderBanner(this.data, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (data.cards.isEmpty) return const SizedBox.shrink();
    final last = data.settings.lastBackupAt;
    final stale = last == null || DateTime.now().difference(last).inDays > 30;
    final health = assessSecurity(data, biometricsAvailable: ref.watch(biometricsAvailableProvider).value ?? false);
    if (!stale && (health.score >= 75 || health.issues.isEmpty)) return const SizedBox.shrink();
    final (IconData icon, Color col, String title, String body, Widget dest) = stale
        ? (
            Icons.cloud_upload_rounded,
            C.rose,
            last == null ? 'Back up your vault' : 'Backup is ${DateTime.now().difference(last).inDays} days old',
            data.settings.autoBackup ? 'Automatic backup runs the next time one is due.' : 'Export an encrypted file, or turn on automatic backups.',
            const BackupScreen(),
          )
        : (
            Icons.health_and_safety_rounded,
            C.warn,
            'Security health ${health.score}/100',
            '${health.issues.first.title} and ${health.issues.length - 1 == 0 ? 'nothing else' : '${health.issues.length - 1} more'} to fix.',
            const SecurityHealthScreen(),
          );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Glass(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => dest)),
        tint: [col.withValues(alpha: .16), C.violet.withValues(alpha: .06)],
        child: Row(children: [
          IconBadge(icon, color: col),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: T.h3),
              Text(body, style: T.muted),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: col),
        ]),
      ),
    ).rise();
  }
}
