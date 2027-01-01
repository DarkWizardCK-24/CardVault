import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Opt-in settings for the home-screen "Upcoming" widget, with a live preview of what it shows.
class HomeWidgetScreen extends ConsumerWidget {
  const HomeWidgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dataProvider);
    final st = d.settings;
    final items = HomeWidgetSync.entries(d);

    Future<void> save(void Function(Settings) f) async {
      f(st);
      await ref.read(dataProvider.notifier).saveSettings(st);
      await HomeWidgetSync.push(ref.read(dataProvider));
    }

    return Screen(title: 'Home widget', subtitle: 'Upcoming dates on your home screen', children: [
      Center(child: _WidgetPreview(items: st.widgetOn ? items : const [], enabled: st.widgetOn)).rise(),
      const SizedBox(height: 18),
      Glass(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(children: [
          SwitchListTile(
            secondary: const Icon(Icons.widgets_outlined, color: C.gold),
            title: Text('Show upcoming dates', style: T.body),
            subtitle: Text('Due dates, EMIs, renewals and statement days', style: T.muted),
            value: st.widgetOn,
            onChanged: (v) => save((s) => s.widgetOn = v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.currency_rupee_rounded, color: C.gold),
            title: Text('Include amounts', style: T.body),
            subtitle: Text('Visible to anyone who sees your home screen', style: T.muted),
            value: st.widgetAmounts,
            onChanged: st.widgetOn ? (v) => save((s) => s.widgetAmounts = v) : null,
          ),
        ]),
      ).rise(1),
      const SizedBox(height: 14),
      if (isAndroid && st.widgetOn)
        GoldButton('Add to home screen', icon: Icons.add_to_home_screen_rounded, onTap: () async {
          final ok = await HomeWidgetSync.requestPin();
          if (!ok && context.mounted) toast(context, 'Long-press your home screen › Widgets › CardVault');
        }).rise(2),
      const SectionHeader('What it never shows'),
      Glass(
        tint: [C.teal.withValues(alpha: .12), C.teal.withValues(alpha: .02)],
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final s in const ['Card numbers, CVV or PIN', 'Credit limits, balances or utilisation', 'Documents, notes or anything you have not turned on above'])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                const Icon(Icons.block_rounded, size: 16, color: C.teal),
                const SizedBox(width: 10),
                Expanded(child: Text(s, style: T.body)),
              ]),
            ),
        ]),
      ).rise(3),
      const SizedBox(height: 12),
      Text(
        'The widget is drawn while CardVault is locked, so the entries above are kept outside the encrypted vault and refreshed each time you unlock. Turning it off erases them.'
        '${isIOS ? ' On iPhone the widget needs a one-time Xcode setup — see ios/CardVaultWidget/README.md in the project.' : ''}',
        style: T.caption,
      ),
    ]);
  }
}

class _WidgetPreview extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final bool enabled;
  const _WidgetPreview({required this.items, required this.enabled});

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    String when(Map<String, dynamic> e) {
      final dt = DateTime.parse(e['date'] as String);
      final days = DateTime(dt.year, dt.month, dt.day).difference(DateTime(today.year, today.month, today.day)).inDays;
      final w = days == 0 ? 'Today' : (days == 1 ? 'Tomorrow' : 'In $days days');
      return e['amount'] == null ? w : '$w · ${money(e['amount'] as num)}';
    }

    return Container(
      width: 300,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1C1A24), Color(0xFF0E1016)]),
        border: Border.all(color: C.gold.withValues(alpha: .2)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .4), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const CvLogo(size: 20),
          const SizedBox(width: 8),
          Text('Upcoming', style: T.h3.copyWith(color: const Color(0xFFE9CF95), fontSize: 13.5)),
          const Spacer(),
          Text('CardVault', style: T.caption.copyWith(fontSize: 10)),
        ]),
        const SizedBox(height: 6),
        if (!enabled)
          Padding(padding: const EdgeInsets.symmetric(vertical: 22), child: Center(child: Text('Turned off', style: T.muted)))
        else if (items.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 22), child: Center(child: Text('Nothing due in the next few weeks', style: T.muted)))
        else
          for (final e in items.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e['title'] as String, style: T.body.copyWith(fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(when(e), style: T.caption.copyWith(fontSize: 11.5)),
              ]),
            ),
      ]),
    );
  }
}
