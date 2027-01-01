import 'dart:io';
import 'dart:typed_data';
import 'package:cardvault/core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // ------------------------------------------------------------------ statement import
  group('Statement import · CSV', () {
    test('HDFC savings layout: withdrawal / deposit columns, preamble rows skipped', () {
      const csv = 'HDFC BANK Ltd.,,,,,,\n'
          'Statement of account,,,,,,\n'
          'Date,Narration,Chq./Ref.No.,Value Dt,Withdrawal Amt.,Deposit Amt.,Closing Balance\n'
          '05/11/26,UPI-SWIGGY-swiggy@icici-412345678901,0000412345678901,05/11/26,640.00,,"1,20,000.00"\n'
          '06/11/26,NEFT-ACME CORP SALARY,N1234,06/11/26,,"85,000.00","2,05,000.00"\n'
          '07/11/26,POS 4111XXXXXXXX1111 INDIAN OIL,0000,07/11/26,"2,500.00",,"2,02,500.00"\n';
      final rows = StatementImporter.parseCsv(csv);
      final h = StatementImporter.findHeader(rows);
      expect(h, 2);
      final roles = StatementImporter.guessColumns(rows[h]);
      expect(roles, [ColRole.date, ColRole.description, ColRole.ignore, ColRole.ignore, ColRole.debit, ColRole.credit, ColRole.ignore]);
      final out = StatementImporter.mapRows(rows, roles, headerIndex: h);
      expect(out.length, 3);
      expect(out[0].date, DateTime(2026, 11, 5));
      expect(out[0].amount, 640);
      expect(out[0].isCredit, isFalse);
      expect(out[0].merchant.toLowerCase(), contains('swiggy'));
      expect(out[0].category, 'Food & dining');
      expect(out[1].isCredit, isTrue);
      expect(out[1].selected, isFalse, reason: 'credits are opt-in');
      expect(out[1].amount, 85000);
      expect(out[2].category, 'Fuel');
    });

    test('ICICI credit-card layout: single amount column + Dr/Cr marker', () {
      const csv = 'Transaction Date,Details,Amount (INR),Debit/Credit\n'
          '2026-11-02,AMAZON PAY INDIA,3499.00,Debit\n'
          '2026-11-03,PAYMENT RECEIVED - THANK YOU,20000.00,Credit\n';
      final rows = StatementImporter.parseCsv(csv);
      final roles = StatementImporter.guessColumns(rows[0]);
      expect(roles, [ColRole.date, ColRole.description, ColRole.amount, ColRole.type]);
      final out = StatementImporter.mapRows(rows, roles);
      expect(out.map((r) => r.isCredit), [false, true]);
      expect(out.first.category, 'Shopping');
    });

    test('SBI / BOI layouts are detected', () {
      final sbi = StatementImporter.guessColumns(['Txn Date', 'Value Date', 'Description', 'Ref No./Cheque No.', 'Debit', 'Credit', 'Balance']);
      expect(sbi, [ColRole.date, ColRole.ignore, ColRole.description, ColRole.ignore, ColRole.debit, ColRole.credit, ColRole.ignore]);
      final boi = StatementImporter.guessColumns(['Txn Date', 'Description', 'Cheque No', 'Withdrawal (Dr)', 'Deposit (Cr)', 'Balance']);
      expect(boi, [ColRole.date, ColRole.description, ColRole.ignore, ColRole.debit, ColRole.credit, ColRole.ignore]);
    });

    test('dates, amounts and merchant clean-up', () {
      expect(StatementImporter.parseDate('05/11/2026'), DateTime(2026, 11, 5));
      expect(StatementImporter.parseDate('5-Nov-26'), DateTime(2026, 11, 5));
      expect(StatementImporter.parseDate('05 Sept 2026'), DateTime(2026, 9, 5));
      expect(StatementImporter.parseDate('Nov 5, 2026'), DateTime(2026, 11, 5));
      expect(StatementImporter.parseDate('2026-11-05 14:22:01'), DateTime(2026, 11, 5));
      expect(StatementImporter.parseDate('31/02/2026'), isNull);
      expect(StatementImporter.parseDate('Opening balance'), isNull);
      expect(StatementImporter.parseAmount('₹1,23,456.78'), 123456.78);
      expect(StatementImporter.parseAmount('Rs. 500'), 500);
      expect(StatementImporter.parseAmount('(250.00)'), -250);
      expect(StatementImporter.parseAmount('1,200.00 Cr'), -1200);
      expect(StatementImporter.parseAmount('1,200.00 Dr'), 1200);
      expect(StatementImporter.parseAmount(''), isNull);
      expect(StatementImporter.cleanMerchant('UPI/412345678901/ZOMATO LTD/zomato@hdfc'), 'Zomato');
      expect(StatementImporter.guessCategory('Netflix.com'), 'Entertainment');
      expect(StatementImporter.guessCategory('Mystery Shop'), 'Other');
    });

    test('duplicates against existing transactions are flagged and deselected; repeats inside a file are kept', () {
      final existing = [Txn(merchant: 'Swiggy', amount: 640, date: DateTime(2026, 11, 5, 13), cardId: 'c1')];
      final rows = [
        ImportRow(date: DateTime(2026, 11, 5), merchant: 'Swiggy Bangalore', amount: 640),
        ImportRow(date: DateTime(2026, 11, 6), merchant: 'Cafe', amount: 120),
        ImportRow(date: DateTime(2026, 11, 6), merchant: 'Cafe', amount: 120),
      ];
      expect(StatementImporter.markDuplicates(rows, existing, cardId: 'c1'), 1);
      expect(rows[0].duplicate && !rows[0].selected, isTrue);
      expect(rows[1].duplicate || rows[2].duplicate, isFalse);
      // a different card does not count
      final again = [ImportRow(date: DateTime(2026, 11, 5), merchant: 'Swiggy', amount: 640)];
      expect(StatementImporter.markDuplicates(again, existing, cardId: 'c2'), 0);
    });
  });

  group('Statement import · PDF text', () {
    test('credit-card statement lines with Cr suffix', () {
      const text = 'Statement Period: 01/10/2026 to 31/10/2026\n'
          'Date        Transaction Details                      Amount (Rs.)\n'
          '03/10/2026  BIGBASKET BANGALORE                       2,210.00\n'
          '05/10/2026  PAYMENT RECEIVED THANK YOU               15,000.00 Cr\n'
          '09/10/2026  NETFLIX.COM MUMBAI                          649.00\n'
          'Total Amount Due                                     2,859.00\n';
      final rows = StatementImporter.parseStatementText(text);
      expect(rows.length, 3);
      expect(rows[0].merchant.toLowerCase(), contains('bigbasket'));
      expect(rows[0].category, 'Groceries');
      expect(rows[1].isCredit, isTrue);
      expect(rows[2].amount, 649);
    });

    test('bank statement: running balance decides debit vs credit; value dates ignored', () {
      const text = '01-11-2026  Opening Balance                                   50,000.00\n'
          '02-11-2026  02-11-2026  UPI/DMART/AVENUE              1,500.00     48,500.00\n'
          '04-11-2026  04-11-2026  NEFT SALARY ACME             80,000.00  1,28,500.00\n'
          '05.11.2026  ATM WDL 05.11.2026                         2,000.00  1,26,500.00\n';
      final rows = StatementImporter.parseStatementText(text);
      expect(rows.length, 3);
      expect(rows.map((r) => r.isCredit), [false, true, false]);
      expect(rows.map((r) => r.amount), [1500, 80000, 2000]);
      expect(rows[0].category, 'Groceries');
    });
  });

  // ------------------------------------------------------------------ budgets
  group('Budgets', () {
    final now = DateTime(2026, 11, 20);
    Txn t(double a, String cat, {int day = 10, bool refund = false, int month = 11}) =>
        Txn(amount: a, category: cat, date: DateTime(2026, month, day), isRefund: refund);

    test('spend is net of refunds, per category and month', () {
      final txns = [t(1000, 'Food & dining'), t(200, 'Food & dining', refund: true), t(5000, 'Travel'), t(999, 'Food & dining', month: 10)];
      expect(spentIn(txns, 'Food & dining', now), 800);
      expect(spentIn(txns, kAllSpending, now), 5800);
    });

    test('alerts fire once per threshold per month and re-arm after a refund', () {
      final b = Budget(category: 'Food & dining', limit: 1000);
      final txns = [t(500, 'Food & dining')];
      expect(pendingBudgetAlerts([b], txns, now), isEmpty);
      txns.add(t(350, 'Food & dining')); // 85 %
      var a = pendingBudgetAlerts([b], txns, now);
      expect(a.single.notify, isTrue);
      expect(a.single.status.level, 80);
      expect(pendingBudgetAlerts([b], txns, now), isEmpty, reason: 'no repeat');
      txns.add(t(300, 'Food & dining')); // 115 %
      a = pendingBudgetAlerts([b], txns, now);
      expect(a.single.status.level, 100);
      txns.add(t(600, 'Food & dining', refund: true)); // back to 55 %
      a = pendingBudgetAlerts([b], txns, now);
      expect(a.single.notify, isFalse);
      expect(b.alertLevel, 0);
      // next month starts fresh
      expect(pendingBudgetAlerts([b], [t(900, 'Food & dining', month: 12)], DateTime(2026, 12, 3)).single.status.level, 80);
    });

    test('budgets persist and are part of backups', () async {
      final c = ProviderContainer(overrides: [storeProvider.overrideWithValue(MemoryStore())]);
      addTearDown(c.dispose);
      final n = c.read(dataProvider.notifier);
      await n.saveBudget(Budget(category: 'Travel', limit: 20000));
      await n.load();
      expect(c.read(dataProvider).budgets.single.limit, 20000);
      final exported = n.exportAll();
      expect((exported['budgets'] as List).length, 1);
      await n.importAll(exported);
      expect(c.read(dataProvider).budgets.single.category, 'Travel');
    });

    test('bulk import adds transactions in one go and logs it', () async {
      final c = ProviderContainer(overrides: [storeProvider.overrideWithValue(MemoryStore())]);
      addTearDown(c.dispose);
      final n = c.read(dataProvider.notifier);
      await n.importTxns([for (var i = 0; i < 5; i++) Txn(merchant: 'M$i', amount: 10.0 * i, imported: true)]);
      final d = c.read(dataProvider);
      expect(d.txns.length, 5);
      expect(d.txns.every((t) => t.imported), isTrue);
      expect(d.activity.first.text, contains('Imported 5 transactions'));
    });
  });

  // ------------------------------------------------------------------ security health
  group('Security health', () {
    test('weak PIN patterns', () {
      for (final p in ['1234', '0000', '7777', '9876', '1990', '2525', '123456', '111111', '121212']) {
        expect(isWeakPin(p), isTrue, reason: p);
      }
      for (final p in ['4827', '9163', '305871', '']) {
        expect(isWeakPin(p), isFalse, reason: p);
      }
      expect(isWeakPin('4821', last4: '4821'), isTrue);
    });

    test('score reflects backups, auto-lock, PINs and expired cards', () {
      final good = VaultData(
        loaded: true,
        cards: [CardItem(pin: '4827', expYear: DateTime.now().year + 3)],
        settings: Settings(lastBackup: DateTime.now().toIso8601String(), autoBackup: true, biometrics: true, autoLockSeconds: 60),
      );
      final r1 = assessSecurity(good, biometricsAvailable: true);
      expect(r1.score, 100);
      expect(r1.issues, isEmpty);

      final bad = VaultData(
        loaded: true,
        cards: [CardItem(pin: '1234', expYear: 2020, status: CardStatus.active)],
        settings: Settings(autoLockSeconds: 0, notificationsOn: false),
      );
      final r2 = assessSecurity(bad, biometricsAvailable: false);
      expect(r2.score, lessThan(30));
      final titles = r2.issues.map((c) => c.title).toList();
      expect(titles, containsAll(['Encrypted backup exists', 'Auto-lock', 'No easy-to-guess card PINs', 'No expired cards marked active']));
      expect(titles.contains('Biometric unlock'), isFalse, reason: 'not applicable without hardware');
      expect(r2.issues.first.weight, greaterThanOrEqualTo(r2.issues.last.weight));
    });
  });

  // ------------------------------------------------------------------ decoy vault
  group('Decoy vault', () {
    setUp(() => Crypt.kdfIterations = 1000);

    test('service: separate key, either password unlocks, key changes stay scoped', () async {
      final svc = VaultService(MemoryKv());
      final real = await svc.setup('master-pass-1');
      await expectLater(svc.setupDecoy('master-pass-1'), throwsA(isA<AuthFailure>()));
      final decoyRoot = await svc.setupDecoy('decoy-pass-1');
      expect(await svc.hasDecoy(), isTrue);
      expect(decoyRoot, isNot(real.root));

      final a = await svc.unlock('master-pass-1');
      expect(a.decoy, isFalse);
      expect(a.root, real.root);
      final b = await svc.unlock('decoy-pass-1');
      expect(b.decoy, isTrue);
      expect(b.root, decoyRoot);
      await expectLater(svc.unlock('nope-nope-1'), throwsA(isA<AuthFailure>()));

      // decoy-side changes never touch the real password or recovery code
      await svc.changePassword(decoyRoot, 'decoy-pass-2', decoy: true);
      expect((await svc.unlock('master-pass-1')).decoy, isFalse);
      expect((await svc.unlock('decoy-pass-2')).decoy, isTrue);
      await svc.regenerateRecovery(decoyRoot, decoy: true);
      expect(await svc.recover(real.recovery, 'master-pass-3'), real.root);
      // the real password cannot be set to the decoy one
      await expectLater(svc.changePassword(real.root, 'decoy-pass-2'), throwsA(isA<AuthFailure>()));
      // re-authentication only accepts the open vault's password
      expect(await svc.reauthenticate(password: 'decoy-pass-2', decoy: true), isTrue);
      expect(await svc.reauthenticate(password: 'decoy-pass-2'), isFalse);

      await svc.removeDecoy();
      await expectLater(svc.unlock('decoy-pass-2'), throwsA(isA<AuthFailure>()));
    });

    test('session: decoy password opens a separate, empty dataset; erase there spares the real vault', () async {
      final kv = MemoryKv();
      final store = MemoryStore();
      final c = ProviderContainer(overrides: [kvProvider.overrideWithValue(kv), storeProvider.overrideWithValue(store)]);
      addTearDown(c.dispose);
      final auth = c.read(authProvider.notifier);
      await auth.boot();
      await auth.setup('master-pass-1');
      await auth.finishSetup();
      await c.read(dataProvider.notifier).saveCard(CardItem(bank: 'HDFC Bank', last4: '1111'), isNew: true);
      await auth.setupDecoy('decoy-pass-1');
      expect(c.read(dataProvider).cards.length, 1, reason: 'creating the decoy leaves the open vault alone');
      await auth.lock();

      await auth.unlockWithPassword('decoy-pass-1');
      expect(auth.isDecoy, isTrue);
      expect(c.read(dataProvider).cards, isEmpty);
      await c.read(dataProvider.notifier).saveCard(CardItem(bank: 'Decoy Bank', last4: '2222'), isNew: true);
      await auth.destroy(); // inside the decoy: wipes only the decoy, then locks
      expect(c.read(authProvider).status, AuthStatus.locked);

      await auth.unlockWithPassword('master-pass-1');
      expect(auth.isDecoy, isFalse);
      expect(c.read(dataProvider).cards.single.bank, 'HDFC Bank');
    });
  });

  // ------------------------------------------------------------------ automatic backups
  group('Automatic backups', () {
    test('due logic', () {
      final s = Settings(autoBackup: true, backupPassword: 'pw-123456', backupEveryDays: 7);
      expect(AutoBackupService.isDue(s), isTrue);
      s.lastAutoBackup = DateTime.now().subtract(const Duration(days: 3)).toIso8601String();
      expect(AutoBackupService.isDue(s), isFalse);
      s.lastAutoBackup = DateTime.now().subtract(const Duration(days: 7)).toIso8601String();
      expect(AutoBackupService.isDue(s), isTrue);
      expect(AutoBackupService.isDue(Settings(autoBackup: true)), isFalse, reason: 'no password');
    });

    test('writes files and keeps only the newest N; manual exports untouched', () async {
      final dir = await Directory.systemTemp.createTemp('cv_auto_');
      addTearDown(() => dir.delete(recursive: true));
      await File('${dir.path}/cardvault-2026-01-01.cvbackup').writeAsString('manual');
      for (var i = 0; i < 6; i++) {
        await AutoBackupService.write(Uint8List.fromList([i]), dir.path, keep: 3, now: DateTime(2026, 11, 1 + i, 9));
      }
      final names = await AutoBackupService.list(dir.path);
      expect(names, ['cardvault-auto-2026-11-06_090000.cvbackup', 'cardvault-auto-2026-11-05_090000.cvbackup', 'cardvault-auto-2026-11-04_090000.cvbackup']);
      expect(File('${dir.path}/cardvault-2026-01-01.cvbackup').existsSync(), isTrue);
      expect(await AutoBackupService.canWrite(dir.path), isTrue);
    });

    test('backup files never carry the automatic-backup password or folder', () {
      final s = Settings(autoBackup: true, backupPassword: 'secret-pw-1', backupDir: '/x');
      final m = s.toExportMap();
      expect(m.containsKey('backupPassword'), isFalse);
      expect(m.containsKey('backupDir'), isFalse);
      expect(m['autoBackup'], isFalse);
    });
  });

  // ------------------------------------------------------------------ card scanning
  group('Card scan parsing', () {
    test('reads a Luhn-valid number, the latest expiry and the name', () {
      const ocr = 'HDFC BANK\nRegalia\n4111 1111 1111 1111\nVALID FROM 08/23  VALID THRU 08/29\nARJUN MEHTA\nVISA';
      final r = CardTextParser.parse(ocr);
      expect(r.number, '4111111111111111');
      expect(r.expMonth, 8);
      expect(r.expYear, 2029);
      expect(r.holder, 'ARJUN MEHTA');
      expect(networkFor(r.number), 'Visa');
    });

    test('rejects numbers that fail the checksum and handles O-for-0 misreads', () {
      expect(CardTextParser.parse('4111 1111 1111 1112').hasNumber, isFalse);
      expect(CardTextParser.parse('5555 5555 5555 4444').number, '5555555555554444');
      expect(CardTextParser.parse('5105 1051 0510 51OO').number, '5105105105105100');
      expect(CardTextParser.parse('4111 1111 1111 1111 08/29').number, '4111111111111111', reason: 'expiry on the same line');
    });

    test('network detection', () {
      expect(networkFor('378282246310005'), 'American Express');
      expect(networkFor('5105105105105100'), 'Mastercard');
      expect(networkFor('2221000000000009'), 'Mastercard');
      expect(networkFor('6522000000000000'), 'RuPay');
      expect(networkFor('36227206271667'), 'Diners Club');
      expect(networkFor('9'), isNull);
    });
  });

  // ------------------------------------------------------------------ home widget
  group('Home widget entries', () {
    test('only names, dates and (opt-in) amounts — never card numbers', () {
      final now = DateTime.now();
      final card = CardItem(bank: 'Axis Bank', product: 'Magnus', number: '4111111111111111', last4: '1111', outstanding: 12000, dueDay: (now.day % 28) + 1, billingDay: 0);
      var d = VaultData(loaded: true, cards: [card], subs: [Subscription(name: 'Netflix', amount: 649, renewal: now.add(const Duration(days: 4)))], settings: Settings(widgetOn: true));
      final e = HomeWidgetSync.entries(d);
      expect(e, isNotEmpty);
      final flat = e.toString();
      expect(flat.contains('4111'), isFalse);
      expect(flat.contains('1111'), isFalse);
      expect(e.every((x) => !x.containsKey('amount')), isTrue);
      d = VaultData(loaded: true, cards: [card], subs: d.subs, settings: Settings(widgetOn: true, widgetAmounts: true));
      expect(HomeWidgetSync.entries(d).any((x) => x['amount'] != null), isTrue);
    });
  });
}
