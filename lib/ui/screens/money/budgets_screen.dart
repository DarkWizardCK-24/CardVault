import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

Color budgetColor(double ratio) => ratio >= 1 ? C.bad : (ratio >= .8 ? C.warn : C.good);
IconData budgetIcon(String cat) => cat == kAllSpending ? Icons.donut_large_rounded : catIcon(cat);

Future<void> budgetForm(BuildContext context, WidgetRef ref, {Budget? edit, String? category}) async {
  final used = {for (final b in ref.read(dataProvider).budgets) if (b.id != edit?.id) b.category};
  final options = [for (final c in [kAllSpending, ...kTxnCats]) if (!used.contains(c)) c];
  if (options.isEmpty) {
    toast(context, 'Every category already has a budget');
    return;
  }
  final r = await formSheet(context, edit == null ? 'New budget' : 'Edit budget', [
    DropF('category', 'Category', options),
    const TextF('limit', 'Monthly limit (₹)', number: true, required: true),
  ], initial: {'category': edit?.category ?? category ?? options.first, if (edit != null) 'limit': edit.limit},
      onDelete: edit == null ? null : () async {
        if (await confirm(context, 'Delete budget?', 'Remove the ${edit.category} budget?', action: 'Delete', danger: true)) {
          ref.read(dataProvider.notifier).deleteBudget(edit.id);
        }
      });
  if (r == null) return;
  final b = edit ?? Budget();
  final cat = (r['category'] as String?) ?? b.category;
  if (cat != b.category) {
    b.alertLevel = 0;
    b.alertMonth = '';
  }
  b.category = cat;
  b.limit = (r['limit'] as num).toDouble();
  await ref.read(dataProvider.notifier).saveBudget(b);
}

class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});
  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsState();
}

class _BudgetsState extends ConsumerState<BudgetsScreen> {
  int month = 0; // 0 this month, 1 last month

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dataProvider);
    final now = DateTime.now();
    final m = DateTime(now.year, now.month - month, 1);
    final list = budgetStatuses(d.budgets, d.txns, m);
    final overall = list.where((s) => s.budget.category == kAllSpending).firstOrNull;
    final cats = list.where((s) => s.budget.category != kAllSpending).toList();
    final daysIn = DateTime(m.year, m.month + 1, 0).day;
    final dayNow = month == 0 ? now.day : daysIn;
    final budgeted = d.budgets.map((b) => b.category).toSet();
    final unbudgeted = <String, double>{};
    for (final c in kTxnCats) {
      if (budgeted.contains(c)) continue;
      final s = spentIn(d.txns, c, m);
      if (s > 0) unbudgeted[c] = s;
    }

    return Screen(
      title: 'Budgets',
      subtitle: 'Monthly limits by category',
      actions: [IconPill(Icons.add_rounded, () => budgetForm(context, ref), tooltip: 'New budget')],
      children: [
        ChipBar(items: [dMonth(DateTime(now.year, now.month)), dMonth(DateTime(now.year, now.month - 1))], index: month, onChanged: (i) => setState(() => month = i)),
        const SizedBox(height: 14),
        if (d.budgets.isEmpty)
          EmptyState(
            icon: Icons.donut_large_rounded,
            title: 'No budgets yet',
            message: 'Set a monthly limit for all spending or a single category. CardVault warns you at 80 % and 100 %.',
            action: 'Create a budget',
            onAction: () => budgetForm(context, ref),
          )
        else ...[
          if (overall != null) _OverallCard(overall, dayNow: dayNow, daysIn: daysIn, onTap: () => budgetForm(context, ref, edit: overall.budget)).rise(),
          if (overall == null)
            Glass(
              onTap: () => budgetForm(context, ref, category: kAllSpending),
              child: Row(children: [
                const IconBadge(Icons.add_chart_rounded),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Add an overall budget', style: T.h3),
                  Text('One limit across every category.', style: T.muted),
                ])),
                const Icon(Icons.chevron_right_rounded, color: C.muted),
              ]),
            ).rise(),
          if (cats.isNotEmpty) ...[
            const SectionHeader('Categories'),
            for (final (i, s) in cats.indexed)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: _BudgetRow(s, onTap: () => budgetForm(context, ref, edit: s.budget))).rise(i.clamp(0, 6) + 1),
          ],
        ],
        if (unbudgeted.isNotEmpty) ...[
          const SectionHeader('Spending without a budget'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in (unbudgeted.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
              ActionChip(
                avatar: Icon(catIcon(e.key), size: 16, color: C.gold),
                label: Text('${e.key} · ${compactMoney(e.value)}'),
                onPressed: () => budgetForm(context, ref, category: e.key),
              ),
          ]),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Icon(d.settings.budgetAlerts ? Icons.notifications_active_outlined : Icons.notifications_off_outlined, size: 16, color: C.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(d.settings.budgetAlerts ? 'Alerts at 80 % and 100 % of each budget, once per month.' : 'Budget alerts are off.', style: T.caption)),
          Switch(value: d.settings.budgetAlerts, onChanged: (v) => ref.read(dataProvider.notifier).saveSettings(d.settings..budgetAlerts = v)),
        ]),
      ],
    );
  }
}

class _OverallCard extends StatelessWidget {
  final BudgetStatus s;
  final int dayNow, daysIn;
  final VoidCallback onTap;
  const _OverallCard(this.s, {required this.dayNow, required this.daysIn, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final col = budgetColor(s.ratio);
    final pace = s.budget.limit * dayNow / daysIn; // where spending "should" be today
    final ahead = s.spent > pace;
    final perDay = s.left > 0 && daysIn - dayNow > 0 ? s.left / (daysIn - dayNow + 1) : 0.0;
    return Glass(
      onTap: onTap,
      tint: [col.withValues(alpha: .16), C.violet.withValues(alpha: .05)],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Ring(s.ratio.clamp(0, 1).toDouble(), label: '${(s.ratio * 100).round()}%', caption: 'used', size: 92, color: col),
          const SizedBox(width: 18),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ALL SPENDING', style: T.caption.copyWith(color: C.gold)),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(money(s.spent), style: T.num(26))),
            Text('of ${money(s.budget.limit)}', style: T.muted),
          ])),
        ]),
        const SizedBox(height: 14),
        _PaceBar(ratio: s.ratio, pace: dayNow / daysIn, color: col),
        const SizedBox(height: 10),
        Text(
          s.left < 0
              ? 'Over by ${money(-s.left)}.'
              : '${money(s.left)} left${perDay > 0 ? ' · about ${money(perDay)} a day' : ''}${ahead ? ' · spending faster than the month' : ''}',
          style: T.caption.copyWith(color: s.left < 0 ? C.bad : (ahead ? C.warn : C.text.withValues(alpha: .8))),
        ),
      ]),
    );
  }
}

/// Progress bar with a tick showing how far through the month we are.
class _PaceBar extends StatelessWidget {
  final double ratio, pace;
  final Color color;
  const _PaceBar({required this.ratio, required this.pace, required this.color});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return SizedBox(
          height: 14,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(top: 3, bottom: 3, child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: Colors.white.withValues(alpha: .10)))),
            Positioned(
              left: 0, top: 3, bottom: 3,
              child: Container(
                width: w * ratio.clamp(0, 1),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: LinearGradient(colors: [C.teal, color])),
              ).animate().scaleX(begin: 0, end: 1, alignment: Alignment.centerLeft, duration: 800.ms, curve: Curves.easeOutCubic),
            ),
            Positioned(left: (w * pace.clamp(0, 1)) - 1, top: 0, bottom: 0, child: Container(width: 2, color: C.text.withValues(alpha: .7))),
          ]),
        );
      });
}

class _BudgetRow extends StatelessWidget {
  final BudgetStatus s;
  final VoidCallback onTap;
  const _BudgetRow(this.s, {required this.onTap});
  @override
  Widget build(BuildContext context) {
    final col = budgetColor(s.ratio);
    return Glass(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconBadge(budgetIcon(s.budget.category), color: col),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.budget.category, style: T.h3),
            Text('${money(s.spent)} of ${money(s.budget.limit)}', style: T.caption),
          ])),
          Text(s.left < 0 ? '−${compactMoney(-s.left)}' : '${compactMoney(s.left)} left', style: T.h3.copyWith(color: s.left < 0 ? C.bad : C.text, fontSize: 13.5)),
        ]),
        const SizedBox(height: 10),
        Progress(s.ratio.clamp(0, 1).toDouble(), color: col),
      ]),
    );
  }
}
