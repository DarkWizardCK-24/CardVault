import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:cardvault/core/data/repo.dart';

/// Feeds the home-screen "Upcoming" widget.
///
/// The widget is drawn by the OS while the vault is locked, so what it shows has to live
/// outside the encrypted vault. It is therefore opt-in and minimal: the next few payment-type
/// dates (card / loan / subscription name and the date), optionally the amount — never card
/// numbers, CVV, PIN, limits or balances. Turning it off erases the stored entries.
class HomeWidgetSync {
  static const iOSAppGroup = 'group.com.cardvaultt.app';
  static const androidProvider = 'com.cardvaultt.app.UpcomingWidgetProvider';
  static const iOSKind = 'CardVaultUpcoming';
  static const _types = {'due', 'emi', 'sub', 'fee', 'billing'};

  static bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Entries the widget would show (also used for the in-app preview and tests).
  static List<Map<String, dynamic>> entries(VaultData d, {DateTime? now, int max = 4}) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final horizon = today.add(const Duration(days: 45));
    final out = <Map<String, dynamic>>[];
    for (final e in buildEvents(d, monthsAhead: 2)) {
      if (!_types.contains(e.type) || e.date.isBefore(today) || e.date.isAfter(horizon)) continue;
      final amount = switch (e.type) {
        'due' => d.card(e.cardId)?.outstanding ?? 0,
        'fee' => d.card(e.cardId)?.annualFee ?? 0,
        _ => _amountFrom(e.subtitle),
      };
      out.add({
        'title': e.title,
        'type': e.type,
        'date': '${e.date.year}-${e.date.month.toString().padLeft(2, '0')}-${e.date.day.toString().padLeft(2, '0')}',
        if (d.settings.widgetAmounts && amount > 0) 'amount': amount.round(),
      });
      if (out.length >= max) break;
    }
    return out;
  }

  static double _amountFrom(String s) {
    final m = RegExp(r'₹([\d,]+)').firstMatch(s);
    return m == null ? 0 : double.tryParse(m[1]!.replaceAll(',', '')) ?? 0;
  }

  static Future<void> push(VaultData d) async {
    if (!supported) return;
    if (!d.settings.widgetOn) return clear();
    try {
      if (Platform.isIOS) await HomeWidget.setAppGroupId(iOSAppGroup);
      await HomeWidget.saveWidgetData<String>('cv_items', jsonEncode(entries(d)));
      await HomeWidget.saveWidgetData<String>('cv_updated', DateTime.now().toIso8601String());
      await HomeWidget.saveWidgetData<bool>('cv_enabled', true);
      await _refresh();
    } catch (_) {
      // iOS without the App Group / widget extension configured, or no widget placed yet.
    }
  }

  static Future<void> clear() async {
    if (!supported) return;
    try {
      if (Platform.isIOS) await HomeWidget.setAppGroupId(iOSAppGroup);
      await HomeWidget.saveWidgetData<String>('cv_items', null);
      await HomeWidget.saveWidgetData<bool>('cv_enabled', false);
      await _refresh();
    } catch (_) {}
  }

  static Future<void> _refresh() => HomeWidget.updateWidget(qualifiedAndroidName: androidProvider, iOSName: iOSKind);

  /// Android 8+: asks the launcher to place the widget. False when unsupported.
  static Future<bool> requestPin() async {
    if (!supported || !Platform.isAndroid) return false;
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(qualifiedAndroidName: androidProvider);
      return true;
    } catch (_) {
      return false;
    }
  }
}
