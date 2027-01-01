import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Offers to fill the form with the camera.
class ScanBanner extends StatelessWidget {
  final VoidCallback onTap;
  const ScanBanner({super.key, required this.onTap});
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(colors: [C.gold.withValues(alpha: .16), C.violet.withValues(alpha: .08)]),
            border: Border.all(color: C.gold.withValues(alpha: .35)),
          ),
          child: Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(gradient: C.goldGradient, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.document_scanner_rounded, color: C.obsidian, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Scan with camera', style: T.h3),
              Text('Fills number, expiry and name · read on-device', style: T.caption),
            ])),
            const Icon(Icons.chevron_right_rounded, color: C.gold),
          ]),
        ),
      );
}
