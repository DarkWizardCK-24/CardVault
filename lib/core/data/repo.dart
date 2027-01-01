import 'package:cardvault/core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final storeProvider = Provider<RecordStore>((ref) => createStore());

final dataProvider = NotifierProvider<DataNotifier, VaultData>(DataNotifier.new);

/// Loads the vault and saves every change to the store.
class DataNotifier extends Notifier<VaultData> {
  RecordStore get _s => ref.read(storeProvider);

  @override
  VaultData build() => VaultData(settings: Settings());

  Future<void> load() async {
    final all = await _s.loadAll();
    List<E> l<E>(String k, E Function(Map<String, dynamic>) f) => (all[k] ?? []).map(f).toList();
    final cards = l('card', CardItem.fromMap)..sort((a, b) => a.order.compareTo(b.order));
    final act = l('activity', Activity.fromMap)..sort((a, b) => b.at.compareTo(a.at));
    final st = (all['settings'] ?? []).isEmpty ? Settings() : Settings.fromMap(all['settings']!.first);
    state = VaultData(
      loaded: true, cards: cards, collections: l('collection', Collection.fromMap),
      benefits: l('benefit', Benefit.fromMap), txns: l('txn', Txn.fromMap)..sort((a, b) => b.date.compareTo(a.date)),
      payments: l('payment', Payment.fromMap)..sort((a, b) => b.date.compareTo(a.date)),
      subs: l('sub', Subscription.fromMap), loans: l('loan', Loan.fromMap), goals: l('goal', Goal.fromMap),
      docs: l('doc', DocItem.fromMap), contacts: l('contact', Contact.fromMap), activity: act,
      budgets: l('budget', Budget.fromMap), settings: st,
    );
  }

  void clear() => state = VaultData(settings: Settings());

  VaultData _copy({List<CardItem>? cards, List<Collection>? collections, List<Benefit>? benefits, List<Txn>? txns,
          List<Payment>? payments, List<Subscription>? subs, List<Loan>? loans, List<Goal>? goals,
          List<DocItem>? docs, List<Contact>? contacts, List<Activity>? activity, List<Budget>? budgets,
          Settings? settings}) =>
      VaultData(loaded: true, cards: cards ?? state.cards, collections: collections ?? state.collections,
          benefits: benefits ?? state.benefits, txns: txns ?? state.txns, payments: payments ?? state.payments,
          subs: subs ?? state.subs, loans: loans ?? state.loans, goals: goals ?? state.goals,
          docs: docs ?? state.docs, contacts: contacts ?? state.contacts, activity: activity ?? state.activity,
          budgets: budgets ?? state.budgets, settings: settings ?? state.settings);

  List<E> _upsert<E extends Entity>(List<E> l, E e) {
    final i = l.indexWhere((x) => x.id == e.id);
    return i < 0 ? [...l, e] : ([...l]..[i] = e);
  }

  Future<void> log(String text, [String icon = 'dot']) async {
    final a = Activity(text: text, icon: icon);
    await _s.put('activity', a.id, a.toMap());
    state = _copy(activity: [a, ...state.activity].take(200).toList());
  }

  // ---- Cards ----
  Future<void> saveCard(CardItem c, {bool isNew = false}) async {
    if (isNew) c.order = state.cards.length;
    await _s.put('card', c.id, c.toMap());
    state = _copy(cards: _upsert(state.cards, c));
    await log(isNew ? 'Added card ${c.title}' : 'Updated card ${c.title}', 'card');
  }

  Future<void> deleteCard(String id) async {
    final c = state.card(id);
    await _s.remove('card', id);
    for (final b in state.benefits.where((b) => b.cardId == id).toList()) {
      await _s.remove('benefit', b.id);
    }
    for (final col in state.collections) {
      if (col.cardIds.remove(id)) await _s.put('collection', col.id, col.toMap());
    }
    state = _copy(cards: state.cards.where((x) => x.id != id).toList(),
        benefits: state.benefits.where((b) => b.cardId != id).toList(), collections: [...state.collections]);
    if (c != null) await log('Deleted card ${c.title}', 'trash');
  }

  Future<void> reorderCards(List<CardItem> ordered, {String? collectionId}) async {
    if (collectionId != null) {
      final col = state.collections.firstWhere((c) => c.id == collectionId);
      col.cardIds = ordered.map((c) => c.id).toList();
      await saveCollection(col, silent: true);
      return;
    }
    // reorder only the visible subset, keeping relative slots of the rest
    final slots = ordered.map((c) => state.cards.indexOf(c)).toList()..sort();
    final all = [...state.cards];
    for (var i = 0; i < ordered.length; i++) {
      all[slots[i]] = ordered[i];
    }
    for (var i = 0; i < all.length; i++) {
      all[i].order = i;
      await _s.put('card', all[i].id, all[i].toMap());
    }
    state = _copy(cards: all);
  }

  // ---- Collections ----
  Future<void> saveCollection(Collection c, {bool silent = false}) async {
    final isNew = !state.collections.any((x) => x.id == c.id);
    await _s.put('collection', c.id, c.toMap());
    state = _copy(collections: _upsert(state.collections, c));
    if (!silent) await log('${isNew ? 'Created' : 'Updated'} collection ${c.name}', 'folder');
  }

  Future<void> deleteCollection(String id) async {
    await _s.remove('collection', id);
    state = _copy(collections: state.collections.where((c) => c.id != id).toList());
  }

  // ---- Generic entity helpers ----
  Future<void> saveBenefit(Benefit b) async {
    await _s.put('benefit', b.id, b.toMap());
    state = _copy(benefits: _upsert(state.benefits, b));
  }

  Future<void> deleteBenefit(String id) async {
    await _s.remove('benefit', id);
    state = _copy(benefits: state.benefits.where((x) => x.id != id).toList());
  }

  Future<void> saveTxn(Txn t) async {
    final isNew = !state.txns.any((x) => x.id == t.id);
    await _s.put('txn', t.id, t.toMap());
    final l = _upsert(state.txns, t)..sort((a, b) => b.date.compareTo(a.date));
    state = _copy(txns: l);
    if (isNew) await log('Recorded ₹${t.amount.toStringAsFixed(0)} at ${t.merchant}', 'receipt');
    await _checkBudgets();
  }

  /// Saves many transactions at once (statement import) with a single state update.
  Future<void> importTxns(List<Txn> list, {String source = 'statement'}) async {
    if (list.isEmpty) return;
    for (final t in list) {
      await _s.put('txn', t.id, t.toMap());
    }
    final all = [...state.txns, ...list]..sort((a, b) => b.date.compareTo(a.date));
    state = _copy(txns: all);
    await log('Imported ${list.length} transaction${list.length == 1 ? '' : 's'} from $source', 'import');
    await _checkBudgets();
  }

  Future<void> deleteTxn(String id) async {
    await _s.remove('txn', id);
    state = _copy(txns: state.txns.where((x) => x.id != id).toList());
    await _checkBudgets();
  }

  // ---- Budgets ----
  Future<void> saveBudget(Budget b) async {
    final isNew = !state.budgets.any((x) => x.id == b.id);
    await _s.put('budget', b.id, b.toMap());
    state = _copy(budgets: _upsert(state.budgets, b));
    if (isNew) await log('Set a ${money(b.limit)} budget for ${b.category}', 'budget');
    await _checkBudgets();
  }

  Future<void> deleteBudget(String id) async {
    await _s.remove('budget', id);
    state = _copy(budgets: state.budgets.where((x) => x.id != id).toList());
  }

  /// Fires a local notification the first time a budget passes 80 % and 100 % in a month.
  Future<void> _checkBudgets() async {
    if (state.budgets.isEmpty) return;
    final changed = pendingBudgetAlerts(state.budgets, state.txns);
    if (changed.isEmpty) return;
    for (final c in changed) {
      await _s.put('budget', c.status.budget.id, c.status.budget.toMap());
      if (!c.notify || !state.settings.budgetAlerts) continue;
      final s = c.status;
      final over = s.level >= 100;
      await NotificationService.instance.showNow(
        over ? '${s.budget.category} budget exceeded' : '${s.budget.category} budget at ${(s.ratio * 100).floor()}%',
        over
            ? 'Spent ${money(s.spent)} of ${money(s.budget.limit)} this month.'
            : '${money(s.left)} left of ${money(s.budget.limit)} this month.',
      );
    }
    state = _copy(budgets: [...state.budgets]);
  }

  Future<void> savePayment(Payment p) async {
    await _s.put('payment', p.id, p.toMap());
    final l = _upsert(state.payments, p)..sort((a, b) => b.date.compareTo(a.date));
    state = _copy(payments: l);
    // Paying reduces tracked outstanding on the card.
    final c = state.card(p.cardId);
    if (c != null && p.amount > 0) {
      c.outstanding = (c.outstanding - p.amount).clamp(0, double.infinity);
      await saveCard(c);
    }
    await log('Payment ₹${p.amount.toStringAsFixed(0)} recorded', 'pay');
  }

  Future<void> deletePayment(String id) async {
    await _s.remove('payment', id);
    state = _copy(payments: state.payments.where((x) => x.id != id).toList());
  }

  Future<void> saveSub(Subscription s) async {
    await _s.put('sub', s.id, s.toMap());
    state = _copy(subs: _upsert(state.subs, s));
  }

  Future<void> deleteSub(String id) async {
    await _s.remove('sub', id);
    state = _copy(subs: state.subs.where((x) => x.id != id).toList());
  }

  Future<void> saveLoan(Loan l) async {
    await _s.put('loan', l.id, l.toMap());
    state = _copy(loans: _upsert(state.loans, l));
  }

  Future<void> deleteLoan(String id) async {
    await _s.remove('loan', id);
    state = _copy(loans: state.loans.where((x) => x.id != id).toList());
  }

  Future<void> saveGoal(Goal g) async {
    await _s.put('goal', g.id, g.toMap());
    state = _copy(goals: _upsert(state.goals, g));
  }

  Future<void> deleteGoal(String id) async {
    await _s.remove('goal', id);
    state = _copy(goals: state.goals.where((x) => x.id != id).toList());
  }

  Future<void> saveDoc(DocItem d) async {
    await _s.put('doc', d.id, d.toMap());
    state = _copy(docs: _upsert(state.docs, d));
  }

  Future<void> deleteDoc(String id) async {
    await _s.remove('doc', id);
    state = _copy(docs: state.docs.where((x) => x.id != id).toList());
  }

  Future<void> saveContact(Contact c) async {
    await _s.put('contact', c.id, c.toMap());
    state = _copy(contacts: _upsert(state.contacts, c));
  }

  Future<void> deleteContact(String id) async {
    await _s.remove('contact', id);
    state = _copy(contacts: state.contacts.where((x) => x.id != id).toList());
  }

  Future<void> saveSettings(Settings s) async {
    await _s.put('settings', 'main', s.toMap());
    state = _copy(settings: s);
  }

  /// Raw export/import for encrypted backups.
  Map<String, dynamic> exportAll() => {
        'version': 1,
        'cards': state.cards.map((e) => e.toMap()).toList(),
        'collections': state.collections.map((e) => e.toMap()).toList(),
        'benefits': state.benefits.map((e) => e.toMap()).toList(),
        'txns': state.txns.map((e) => e.toMap()).toList(),
        'payments': state.payments.map((e) => e.toMap()).toList(),
        'subs': state.subs.map((e) => e.toMap()).toList(),
        'loans': state.loans.map((e) => e.toMap()).toList(),
        'goals': state.goals.map((e) => e.toMap()).toList(),
        'docs': state.docs.map((e) => e.toMap()).toList(),
        'contacts': state.contacts.map((e) => e.toMap()).toList(),
        'budgets': state.budgets.map((e) => e.toMap()).toList(),
        'settings': state.settings.toExportMap(),
      };

  Future<void> importAll(Map<String, dynamic> m) async {
    // Keep this device's automatic-backup setup: it is not part of a backup file.
    final keep = state.settings;
    await _s.wipe();
    Future<void> put(String key, String kind) async {
      for (final e in (m[key] as List? ?? [])) {
        await _s.put(kind, e['id'], Map<String, dynamic>.from(e));
      }
    }

    await put('cards', 'card');
    await put('collections', 'collection');
    await put('benefits', 'benefit');
    await put('txns', 'txn');
    await put('payments', 'payment');
    await put('subs', 'sub');
    await put('loans', 'loan');
    await put('goals', 'goal');
    await put('docs', 'doc');
    await put('contacts', 'contact');
    await put('budgets', 'budget');
    if (m['settings'] != null) {
      final st = Settings.fromMap(Map<String, dynamic>.from(m['settings']))
        ..autoBackup = keep.autoBackup
        ..backupDir = keep.backupDir
        ..backupPassword = keep.backupPassword
        ..backupEveryDays = keep.backupEveryDays
        ..backupKeep = keep.backupKeep
        ..lastAutoBackup = keep.lastAutoBackup;
      await _s.put('settings', 'main', st.toMap());
    }
    await load();
    await log('Backup restored', 'backup');
  }

  Future<void> wipeAll() async {
    await _s.wipe();
    state = VaultData(loaded: true, settings: Settings());
  }
}
