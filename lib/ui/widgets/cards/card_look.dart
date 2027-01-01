import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';

// ISO/IEC 7810 ID-1

CardStyle resolveTheme(CardItem c) {
  if (c.themeId == 'custom' && c.customColorA != null) {
    return CardStyle('custom', 'Custom', 'Custom design',
        [Color(c.customColorA!), Color(c.customColorB ?? c.customColorA!), Color(c.customColorB ?? c.customColorA!).withValues(alpha: 1)],
        texture: CardTexture.guilloche);
  }
  return themeById(c.themeId);
}

String cardSubtitle(CardItem c) => '${c.kind == CardKind.credit ? 'Credit' : 'Debit'} · ${c.network}${c.creditLimit > 0 ? ' · ${compactMoney(c.creditLimit)}' : ''}';
