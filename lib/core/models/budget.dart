import 'package:cardvault/core/core.dart';

/// Monthly spending limit for one category, or for all spending ([kAllSpending]).
class Budget implements Entity {
  @override
  final String id;
  String category;
  double limit;

  /// Highest alert already sent (0 none, 80, 100) and the month ('yyyy-MM') it was sent for,
  /// so each threshold notifies at most once per month.
  int alertLevel;
  String alertMonth;
  Budget({String? id, this.category = kAllSpending, this.limit = 0, this.alertLevel = 0, this.alertMonth = ''})
      : id = id ?? newId();
  @override
  Map<String, dynamic> toMap() =>
      {'id': id, 'category': category, 'limit': limit, 'alertLevel': alertLevel, 'alertMonth': alertMonth};
  factory Budget.fromMap(Map<String, dynamic> m) => Budget(
      id: m['id'], category: m['category'] ?? kAllSpending, limit: parseNumber(m['limit']),
      alertLevel: m['alertLevel'] ?? 0, alertMonth: m['alertMonth'] ?? '');
}

const kAllSpending = 'All spending';
