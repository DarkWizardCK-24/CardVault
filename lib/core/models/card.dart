import 'package:cardvault/core/core.dart';

enum CardKind { debit, credit }

enum CardStatus { active, blocked, expired, replaced, archived }

/// A user-defined extra detail on a card, e.g. CRN, customer ID, UPI ID.
class CardExtra {
  String label, value;
  bool secret;
  CardExtra({this.label = '', this.value = '', this.secret = false});
  Map<String, dynamic> toMap() => {'label': label, 'value': value, 'secret': secret};
  factory CardExtra.fromMap(Map<String, dynamic> m) =>
      CardExtra(label: m['label'] ?? '', value: m['value'] ?? '', secret: m['secret'] ?? false);
}

/// Suggested labels for extra card details.
const kExtraLabels = ['CRN', 'Customer ID', 'Account number', 'IFSC', 'UPI ID', 'Net-banking user ID', 'Relationship manager', 'Card reference'];

class CardItem implements Entity {
  @override
  final String id;
  String bank, holder, nickname, network, product, themeId;
  CardKind kind;
  String number; // full PAN – encrypted at rest, masked in UI
  String last4;
  String cvv, pin; // encrypted at rest, revealed only after re-authentication
  List<CardExtra> extras;
  int expMonth, expYear;
  DateTime? issueDate;
  double creditLimit, outstanding, annualFee, joiningFee, rewardPoints, forexMarkup;
  int billingDay, dueDay; // day of month, 0 = unset
  DateTime? annualFeeDate;
  String support, notes;
  CardStatus status;
  bool favourite, travel, daily, showExpiry;
  int order;
  int? customColorA, customColorB; // custom theme
  List<String> collectionIds;

  CardItem({
    String? id,
    this.bank = '',
    this.holder = '',
    this.nickname = '',
    this.network = 'Visa',
    this.product = '',
    this.themeId = 'custom',
    this.kind = CardKind.credit,
    this.number = '',
    this.last4 = '',
    this.cvv = '',
    this.pin = '',
    List<CardExtra>? extras,
    this.expMonth = 1,
    this.expYear = 2030,
    this.issueDate,
    this.creditLimit = 0,
    this.outstanding = 0,
    this.annualFee = 0,
    this.joiningFee = 0,
    this.rewardPoints = 0,
    this.forexMarkup = 0,
    this.billingDay = 0,
    this.dueDay = 0,
    this.annualFeeDate,
    this.support = '',
    this.notes = '',
    this.status = CardStatus.active,
    this.favourite = false,
    this.travel = false,
    this.daily = false,
    this.showExpiry = true,
    this.order = 0,
    this.customColorA,
    this.customColorB,
    List<String>? collectionIds,
  })  : id = id ?? newId(),
        extras = extras ?? [],
        collectionIds = collectionIds ?? [];

  int get daysToExpiry {
    final n = DateTime.now();
    return expiryDate.difference(DateTime(n.year, n.month, n.day)).inDays;
  }

  bool get expiringSoon => !isExpired && daysToExpiry <= 90;

  double get available => (creditLimit - outstanding).clamp(0, double.infinity);
  double get utilization => creditLimit <= 0 ? 0 : (outstanding / creditLimit * 100);
  String get title => nickname.isNotEmpty ? nickname : '$bank $product'.trim();
  DateTime get expiryDate => DateTime(expYear, expMonth + 1, 0);
  bool get isExpired => expiryDate.isBefore(DateTime.now());
  bool get isLive => status == CardStatus.active && !isExpired;

  @override
  Map<String, dynamic> toMap() => {
        'id': id, 'bank': bank, 'holder': holder, 'nickname': nickname, 'network': network,
        'product': product, 'themeId': themeId, 'kind': kind.name, 'number': number,
        'last4': last4, 'cvv': cvv, 'pin': pin, 'extras': [for (final e in extras) e.toMap()],
        'expMonth': expMonth, 'expYear': expYear,
        'issueDate': issueDate?.toIso8601String(), 'creditLimit': creditLimit,
        'outstanding': outstanding, 'annualFee': annualFee, 'joiningFee': joiningFee,
        'rewardPoints': rewardPoints, 'forexMarkup': forexMarkup, 'billingDay': billingDay,
        'dueDay': dueDay, 'annualFeeDate': annualFeeDate?.toIso8601String(), 'support': support,
        'notes': notes, 'status': status.name, 'favourite': favourite, 'travel': travel,
        'daily': daily, 'showExpiry': showExpiry, 'order': order,
        'customColorA': customColorA, 'customColorB': customColorB,
        'collectionIds': collectionIds,
      };

  factory CardItem.fromMap(Map<String, dynamic> m) => CardItem(
        id: m['id'], bank: m['bank'] ?? '', holder: m['holder'] ?? '', nickname: m['nickname'] ?? '',
        network: m['network'] ?? 'Visa', product: m['product'] ?? '', themeId: m['themeId'] ?? 'custom',
        kind: CardKind.values.byName(m['kind'] ?? 'credit'), number: m['number'] ?? '',
        last4: m['last4'] ?? '', cvv: m['cvv'] ?? '', pin: m['pin'] ?? '',
        extras: [for (final e in (m['extras'] ?? const [])) CardExtra.fromMap(Map<String, dynamic>.from(e))],
        expMonth: m['expMonth'] ?? 1, expYear: m['expYear'] ?? 2030,
        issueDate: parseDate(m['issueDate']), creditLimit: parseNumber(m['creditLimit']), outstanding: parseNumber(m['outstanding']),
        annualFee: parseNumber(m['annualFee']), joiningFee: parseNumber(m['joiningFee']), rewardPoints: parseNumber(m['rewardPoints']),
        forexMarkup: parseNumber(m['forexMarkup']), billingDay: m['billingDay'] ?? 0, dueDay: m['dueDay'] ?? 0,
        annualFeeDate: parseDate(m['annualFeeDate']), support: m['support'] ?? '', notes: m['notes'] ?? '',
        status: CardStatus.values.byName(m['status'] ?? 'active'), favourite: m['favourite'] ?? false,
        travel: m['travel'] ?? false, daily: m['daily'] ?? false, showExpiry: m['showExpiry'] ?? true,
        order: m['order'] ?? 0, customColorA: m['customColorA'], customColorB: m['customColorB'],
        collectionIds: List<String>.from(m['collectionIds'] ?? const []),
      );
}
