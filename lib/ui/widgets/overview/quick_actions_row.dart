import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/routes/app_routes.dart';
import 'package:cardvault/ui/screens/screens.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Four create-something shortcuts. Navigation lives in the tab bar, so nothing here repeats it.
class QuickActionsRow extends ConsumerWidget {
  const QuickActionsRow({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = [
      (Icons.add_card_rounded, 'Add card', C.goldGradient, () => openCardForm(context)),
      (Icons.receipt_long_rounded, 'Spend', C.oceanGradient, () => txnForm(context, ref)),
      (Icons.payments_rounded, 'Payment', C.emberGradient, () => addPayment(context, ref)),
      (Icons.card_giftcard_rounded, 'Benefit', C.sunsetGradient, () => addBenefit(context, ref)),
    ];
    return Row(children: [
      for (var i = 0; i < items.length; i++)
        Expanded(
          child: Pressable(
            onTap: () {
              HapticFeedback.selectionClick();
              items[i].$4();
            },
            child: Column(children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  gradient: items[i].$3,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: items[i].$3.colors.first.withValues(alpha: .32), blurRadius: 16, offset: const Offset(0, 6))],
                ),
                child: Icon(items[i].$1, color: Colors.white, size: 25),
              ),
              const SizedBox(height: 8),
              Text(items[i].$2, style: T.caption.copyWith(color: C.text), maxLines: 1),
            ]),
          ).rise(i),
        ),
    ]);
  }
}
