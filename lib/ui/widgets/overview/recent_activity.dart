import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

(IconData, Color) activityStyle(String icon) => switch (icon) {
      'card' => (Icons.credit_card_rounded, C.gold),
      'trash' => (Icons.delete_outline_rounded, C.bad),
      'folder' => (Icons.collections_bookmark_rounded, C.violet),
      'receipt' => (Icons.receipt_long_rounded, C.sky),
      'pay' => (Icons.check_circle_rounded, C.good),
      'backup' => (Icons.cloud_done_rounded, C.teal),
      'import' => (Icons.upload_file_rounded, C.sky),
      'budget' => (Icons.donut_large_rounded, C.violet),
      _ => (Icons.bolt_rounded, C.amber),
    };

String _bucket(DateTime d) {
  final r = relDays(d);
  if (r == 'Today' || r == 'Yesterday') return r;
  final days = DateTime.now().difference(d).inDays;
  return days < 7 ? 'This week' : 'Earlier';
}

String _time(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Timeline of recent changes, grouped by day. Shows the latest few with a link to the full log.
class RecentActivity extends StatelessWidget {
  final VaultData data;
  const RecentActivity(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final items = data.activity.take(5).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader('Recent activity',
          trailing: data.activity.length > items.length
              ? TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ActivityScreen())), child: const Text('View all'))
              : null),
      if (items.isEmpty)
        const SoftEmpty(Icons.history_rounded, 'Nothing yet', 'Cards, payments and transactions you record will appear here.')
      else
        Glass(padding: const EdgeInsets.fromLTRB(14, 8, 14, 8), child: ActivityTimeline(items)).rise(),
    ]);
  }
}

class ActivityTimeline extends StatelessWidget {
  final List<Activity> items;
  const ActivityTimeline(this.items, {super.key});
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    String? last;
    for (var i = 0; i < items.length; i++) {
      final a = items[i];
      final b = _bucket(a.at);
      if (b != last) {
        rows.add(Padding(padding: EdgeInsets.only(top: last == null ? 6 : 14, bottom: 6), child: Text(b.toUpperCase(), style: T.caption.copyWith(color: C.gold))));
        last = b;
      }
      final (icon, color) = activityStyle(a.icon);
      final isLastInGroup = i == items.length - 1 || _bucket(items[i + 1].at) != b;
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 34,
            child: Column(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: .16), border: Border.all(color: color.withValues(alpha: .45))),
                child: Icon(icon, size: 16, color: color),
              ),
              if (!isLastInGroup) Expanded(child: Container(width: 1.5, margin: const EdgeInsets.symmetric(vertical: 3), color: C.border)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 7, bottom: isLastInGroup ? 4 : 14),
              child: Text(a.text, style: T.body, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
          Padding(padding: const EdgeInsets.only(top: 9, left: 8), child: Text(_time(a.at), style: T.caption)),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}
