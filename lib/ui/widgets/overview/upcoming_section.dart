import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/routes/app_routes.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Next few dated events (billing, dues, expiries, renewals).
class UpcomingSection extends ConsumerWidget {
  final VaultData data;
  const UpcomingSection(this.data, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = buildEvents(data, monthsAhead: 3).where((e) => !e.date.isBefore(DateTime.now().subtract(const Duration(days: 1)))).take(4).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader('Upcoming', trailing: TextButton(onPressed: () => ref.read(tabProvider.notifier).set(2), child: const Text('Calendar'))),
      if (events.isEmpty)
        const SoftEmpty(Icons.event_note_rounded, 'No upcoming dates', 'Statement days, due dates, expiries and renewals will show up here.')
      else
        Glass(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            for (final (i, e) in events.indexed) ...[
              if (i > 0) const Divider(height: 1),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: e.cardId.isNotEmpty && data.card(e.cardId) != null ? () => openCard(context, e.cardId) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    _DateBadge(e.date, eventColor(e.type)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.title, style: T.h3.copyWith(fontSize: 14.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(e.subtitle, style: T.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    Text(relDays(e.date), style: T.caption.copyWith(color: eventColor(e.type))),
                  ]),
                ),
              ),
            ],
          ]),
        ).rise(),
    ]);
  }
}

class _DateBadge extends StatelessWidget {
  final DateTime d;
  final Color color;
  const _DateBadge(this.d, this.color);
  @override
  Widget build(BuildContext context) => Container(
        width: 46,
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: .30), color.withValues(alpha: .10)]),
          border: Border.all(color: color.withValues(alpha: .4)),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('${d.day}', style: T.num(16)),
          Text(kMonthNames[d.month - 1].substring(0, 3).toUpperCase(), style: T.caption.copyWith(fontSize: 9.5, color: color)),
        ]),
      );
}
