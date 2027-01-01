import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/routes/app_routes.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Cards that expire within 90 days (or already have), so renewals are never missed.
class ExpiringCards extends StatelessWidget {
  final VaultData data;
  const ExpiringCards(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final list = data.liveCards.where((c) => c.expiringSoon || (c.isExpired && c.status == CardStatus.active)).toList()
      ..sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Expiring soon'),
      SizedBox(
        height: 92,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final c = list[i];
            final col = c.isExpired ? C.bad : C.warn;
            return Glass(
              onTap: () => openCard(context, c.id),
              padding: const EdgeInsets.all(12),
              radius: 20,
              tint: [col.withValues(alpha: .14), col.withValues(alpha: .03)],
              child: Row(children: [
                MiniCard(c, width: 70),
                const SizedBox(width: 12),
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.title, style: T.h3, maxLines: 1),
                  const SizedBox(height: 2),
                  Text(c.isExpired ? 'Expired ${dMonth(c.expiryDate)}' : 'In ${c.daysToExpiry} days · ${c.expMonth.toString().padLeft(2, '0')}/${c.expYear % 100}',
                      style: T.caption.copyWith(color: col)),
                ]),
              ]),
            ).rise(i);
          },
        ),
      ),
    ]);
  }
}
