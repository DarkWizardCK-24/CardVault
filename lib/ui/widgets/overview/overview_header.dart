import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/routes/app_routes.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Logo, greeting and the search / lock controls.
class OverviewHeader extends ConsumerWidget {
  const OverviewHeader({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(children: [
        const CvLogo(size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(greeting(), style: T.muted),
            ShaderMask(
              shaderCallback: (r) => const LinearGradient(colors: [C.text, Color(0xFFEBD3A0)]).createShader(r),
              child: Text('Your vault', style: T.h1.copyWith(color: Colors.white)),
            ),
          ]),
        ),
        IconPill(Icons.search_rounded, () => openSearch(context), tooltip: 'Search'),
        const SizedBox(width: 8),
        IconPill(Icons.lock_outline_rounded, () {
          HapticFeedback.mediumImpact();
          ref.read(authProvider.notifier).lock();
        }, tooltip: 'Lock vault'),
      ]);
}
