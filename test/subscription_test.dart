import 'dart:convert';
import 'dart:io';

import 'package:altra/core/database/app_database.dart';
import 'package:altra/data/models/app_settings.dart';
import 'package:altra/data/providers.dart';
import 'package:altra/data/repositories/settings_repository.dart';
import 'package:altra/data/repositories/subscription_repository.dart';
import 'package:altra/data/repositories/transaction_repository.dart';
import 'package:altra/data/services/data_transfer_service.dart';
import 'package:altra/data/services/subscription_reminders.dart';
import 'package:altra/data/services/subscription_schedule.dart';
import 'package:altra/data/services/subscription_service.dart';
import 'package:altra/data/services/transaction_entry_service.dart';
import 'package:altra/features/calendar/calendar_math.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

SubscriptionPlan plan(DateTime start, {int id = 1, DateTime? cancelledAt}) => SubscriptionPlan(
    id: id, name: 'Netflix', amountCents: 54900, startDate: start, cancelledAt: cancelledAt);

void main() {
  group('monthly recurrence', () {
    test('a 31st due date moves to the last day of shorter months', () {
      expect(SubscriptionSchedule.dueIn(31, 2027, 2), DateTime(2027, 2, 28));
      expect(SubscriptionSchedule.dueIn(31, 2028, 2), DateTime(2028, 2, 29));
      expect(SubscriptionSchedule.dueIn(31, 2027, 4), DateTime(2027, 4, 30));
      expect(SubscriptionSchedule.dueIn(31, 2027, 3), DateTime(2027, 3, 31));
      expect(SubscriptionSchedule.dueIn(30, 2027, 2), DateTime(2027, 2, 28));
      expect(SubscriptionSchedule.dueIn(15, 2027, 2), DateTime(2027, 2, 15));
    });

    test('cycles run from the start date, once per month, up to a cancellation', () {
      final s = plan(DateTime(2027, 1, 31));
      final cycles =
          SubscriptionSchedule.cyclesBetween(s, DateTime(2026, 11, 1), DateTime(2027, 6, 1));
      expect(cycles.map((c) => c.due), [
        DateTime(2027, 1, 31),
        DateTime(2027, 2, 28),
        DateTime(2027, 3, 31),
        DateTime(2027, 4, 30),
        DateTime(2027, 5, 31),
      ]);
      expect(cycles.map((c) => c.key).toSet(), hasLength(5)); // no duplicates
      final cancelled = plan(DateTime(2027, 1, 31), cancelledAt: DateTime(2027, 3, 10));
      expect(
          SubscriptionSchedule.cyclesBetween(
                  cancelled, DateTime(2027, 1, 1), DateTime(2027, 6, 1))
              .map((c) => c.key),
          ['2027-01', '2027-02']);
    });

    test('next payment: due today, overdue, after paying, paid ahead, cancelled', () {
      final s = plan(DateTime(2026, 10, 18));
      expect(SubscriptionSchedule.nextPayment(s, {}, DateTime(2026, 12, 18, 9))!.due,
          DateTime(2026, 12, 18));
      // Past the due date and unpaid: still that cycle (overdue).
      final overdue = SubscriptionSchedule.nextPayment(s, {}, DateTime(2026, 12, 20))!;
      expect(overdue.key, '2026-12');
      expect(SubscriptionSchedule.statusOf(overdue, {}, DateTime(2026, 12, 20), next: overdue),
          PaymentStatus.overdue);
      // Paid: the next month.
      expect(SubscriptionSchedule.nextPayment(s, {'2026-12'}, DateTime(2026, 12, 20))!.key,
          '2027-01');
      // Paid ahead too: the month after.
      expect(
          SubscriptionSchedule.nextPayment(s, {'2026-12', '2027-01'}, DateTime(2026, 12, 20))!
              .key,
          '2027-02');
      // Before the start date: the first due date.
      expect(SubscriptionSchedule.nextPayment(s, {}, DateTime(2026, 9, 1))!.due,
          DateTime(2026, 10, 18));
      expect(
          SubscriptionSchedule.nextPayment(
              plan(DateTime(2026, 10, 18), cancelledAt: DateTime(2026, 11, 1)), {},
              DateTime(2026, 12, 1)),
          isNull);
    });

    test('status: due soon within 5 days, upcoming after, older unpaid not recorded', () {
      final s = plan(DateTime(2026, 1, 18));
      final now = DateTime(2026, 12, 13);
      const paidNov = {'2026-11'};
      final next = SubscriptionSchedule.nextPayment(s, paidNov, now)!;
      expect(next.due, DateTime(2026, 12, 18));
      expect(SubscriptionSchedule.statusOf(next, paidNov, now, next: next), PaymentStatus.dueSoon);
      expect(SubscriptionSchedule.statusOf(next, paidNov, DateTime(2026, 12, 12), next: next),
          PaymentStatus.upcoming);
      // November unpaid instead: that is the latest due date, so it is overdue
      // (until December's due date passes).
      final unpaid = SubscriptionSchedule.nextPayment(s, {}, now)!;
      expect(unpaid.key, '2026-11');
      expect(SubscriptionSchedule.statusOf(unpaid, {}, now, next: unpaid), PaymentStatus.overdue);
      final older = SubscriptionSchedule.cycleIn(s, 2026, 10);
      expect(SubscriptionSchedule.statusOf(older, {}, now, next: next), PaymentStatus.notRecorded);
      expect(SubscriptionSchedule.statusOf(older, {'2026-10'}, now), PaymentStatus.paid);
    });
  });

  group('reminder schedule', () {
    final s = plan(DateTime(2026, 12, 18));

    test('5 days before through the due date at 8 AM, 1 PM and 9 PM local time', () {
      final now = DateTime(2026, 12, 1, 10);
      final slots = SubscriptionSchedule.reminderSlots(
          subscriptions: [s], paidCycles: {}, now: now, cyclesAhead: 1);
      expect(slots, hasLength(18)); // 6 days x 3 times
      expect(slots.first.at, DateTime(2026, 12, 13, 8));
      expect(slots.last.at, DateTime(2026, 12, 18, 21));
      expect({for (final x in slots) x.at.hour}, {8, 13, 21});
      expect({for (final x in slots) x.at.day}, {13, 14, 15, 16, 17, 18});
      expect(slots.first.daysLeft, 5);
      expect(slots.last.daysLeft, 0);
      expect({for (final x in slots) x.id}, hasLength(18)); // no duplicate ids
      for (final x in slots) {
        expect(x.at.isUtc, isFalse); // device local time
        expect(x.at.minute, 0);
      }
    });

    test('only future times; nothing once paid; nothing when cancelled', () {
      final at1pm = DateTime(2026, 12, 18, 13, 0);
      final today = SubscriptionSchedule.reminderSlots(
          subscriptions: [s], paidCycles: {}, now: at1pm, cyclesAhead: 1);
      expect(today.map((x) => x.at), [DateTime(2026, 12, 18, 21)]);

      expect(
          SubscriptionSchedule.reminderSlots(
              subscriptions: [s],
              paidCycles: {1: {'2026-12'}},
              now: DateTime(2026, 12, 14),
              cyclesAhead: 1)
              .every((x) => x.cycle.key == '2027-01'),
          isTrue);
      expect(
          SubscriptionSchedule.reminderSlots(
              subscriptions: [plan(DateTime(2026, 12, 18), cancelledAt: DateTime(2026, 12, 14))],
              paidCycles: {},
              now: DateTime(2026, 12, 14)),
          isEmpty);
    });

    test('times can be turned off individually; two cycles never share ids', () {
      final slots = SubscriptionSchedule.reminderSlots(
          subscriptions: [s, plan(DateTime(2026, 12, 18), id: 2)],
          paidCycles: {},
          now: DateTime(2026, 12, 1),
          hours: const [8, 21]);
      expect({for (final x in slots) x.at.hour}, {8, 21});
      expect(slots, hasLength(2 * 2 * 12)); // 2 subs x 2 cycles x 6 days x 2 times
      expect({for (final x in slots) x.id}, hasLength(slots.length));
      expect(slots.every((x) => x.id >= SubscriptionSchedule.notificationIdBase), isTrue);
      // Ids of a paid cycle are known, so its reminders can be cleared.
      final dec = SubscriptionSchedule.cycleIn(s, 2026, 12);
      expect(SubscriptionSchedule.notificationIdsFor(1, dec),
          containsAll(slots.where((x) => x.subscriptionId == 1 && x.cycle == dec).map((x) => x.id)));
    });

    test('notification text has name, amount, due date and days left', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = SubscriptionRepository(db);
      final cat = (await (db.select(db.categories)..where((c) => c.name.equals('Entertainment')))
              .getSingle())
          .id;
      await repo.add(SubscriptionInput(
          name: 'Netflix', amountCents: 54900, categoryId: cat, startDate: DateTime(2026, 12, 18)));
      final r = subscriptionReminders(
        subscriptions: await repo.all(),
        payments: await repo.payments(),
        settings: const AppSettings(onboarded: true),
        now: DateTime(2026, 12, 13, 7),
      );
      expect(r.first.title, 'Upcoming Subscription Payment');
      expect(r.first.body, 'Netflix — ₱549.00\nPayment due in 5 days. Due Fri, Dec 18.');
      expect(r.firstWhere((x) => x.at.day == 17).body, contains('Payment due tomorrow.'));
      expect(r.firstWhere((x) => x.at.day == 18).body, contains('Payment due today.'));
      expect(ReminderPayload.parse(r.first.payload)!.cycleKey, '2026-12');
      expect(
          subscriptionReminders(
            subscriptions: await repo.all(),
            payments: const [],
            settings: const AppSettings(onboarded: true, subscriptionReminders: false),
            now: DateTime(2026, 12, 13),
          ),
          isEmpty);
    });
  });

  group('payments are ordinary expenses', () {
    late AppDatabase db;
    late ProviderContainer c;
    late int netflixCat;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      c = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboarded: true)),
      ]);
      c.listen(categoriesProvider, (_, _) {});
      await c.read(categoriesProvider.future);
      netflixCat = (await (db.select(db.categories)
                ..where((x) => x.name.equals('Entertainment')))
              .getSingle())
          .id;
    });
    tearDown(() async {
      c.dispose();
      await db.close();
    });

    Future<int> addNetflix({DateTime? start}) => c.read(subscriptionRepositoryProvider).add(
        SubscriptionInput(
            name: 'Netflix',
            amountCents: 54900,
            categoryId: netflixCat,
            startDate: start ?? DateTime(2026, 12, 5),
            paymentMethod: 'Card'));

    test('marking paid saves one expense with the amount and category, once', () async {
      final id = await addNetflix();
      final service = c.read(subscriptionServiceProvider);
      final first = await service.recordPayment(subscriptionId: id, cycleKey: '2026-12');
      expect(first.duplicate, isFalse);
      final again = await service.recordPayment(subscriptionId: id, cycleKey: '2026-12');
      expect(again.duplicate, isTrue);
      expect(again.transactionId, first.transactionId);

      final txs = await db.select(db.txEntries).get();
      expect(txs, hasLength(1));
      final tx = txs.single;
      expect(tx.amountCents, 54900);
      expect(tx.type, 'expense');
      expect(tx.categoryId, netflixCat);
      expect(tx.description, 'Netflix');
      expect(tx.paymentMethod, 'Card');
      // Due date already passed (Dec 5): recorded on the due date.
      expect(DateTime(tx.occurredAt.year, tx.occurredAt.month, tx.occurredAt.day),
          DateTime(2026, 12, 5));
      // It counts like any expense.
      final b = computeBalance(txs, 100000, DateTime(2026, 12, 13));
      expect(b.balanceCents, 100000 - 54900);
      expect(b.monthExpenseCents, 54900);
      // And the link is visible.
      final pays = await c.read(subscriptionRepositoryProvider).payments();
      expect(pays.single.cycle, '2026-12');
      expect(pays.single.transactionId, tx.id);
    });

    test('a changed amount and date can be recorded', () async {
      final id = await addNetflix();
      await c.read(subscriptionServiceProvider).recordPayment(
          subscriptionId: id,
          cycleKey: '2026-12',
          amountCents: 61900,
          paidOn: DateTime(2026, 12, 7));
      final tx = (await db.select(db.txEntries).get()).single;
      expect(tx.amountCents, 61900);
      expect(tx.occurredAt.day, 7);
    });

    test('cancelling keeps history; reactivating resumes; cancelled cannot be paid', () async {
      final id = await addNetflix();
      final repo = c.read(subscriptionRepositoryProvider);
      final service = c.read(subscriptionServiceProvider);
      await service.recordPayment(subscriptionId: id, cycleKey: '2026-12');
      await repo.setCancelled(id, true);
      expect((await repo.byId(id))!.cancelledAt, isNotNull);
      expect(await db.select(db.txEntries).get(), hasLength(1));
      expect(await repo.payments(), hasLength(1));
      await expectLater(service.recordPayment(subscriptionId: id, cycleKey: '2027-01'),
          throwsA(isA<EntryException>()));
      // Deleting one with payments is refused; it can only be cancelled.
      await expectLater(repo.delete(id), throwsA(isA<StateError>()));
      await repo.setCancelled(id, false);
      expect((await repo.byId(id))!.cancelledAt, isNull);
      await service.recordPayment(subscriptionId: id, cycleKey: '2027-01');
      expect(await db.select(db.txEntries).get(), hasLength(2));
    });

    test('editing changes future payments, not recorded expenses', () async {
      final id = await addNetflix();
      final repo = c.read(subscriptionRepositoryProvider);
      await c.read(subscriptionServiceProvider).recordPayment(subscriptionId: id, cycleKey: '2026-12');
      await repo.update(
          id,
          SubscriptionInput(
              name: 'Netflix Premium',
              amountCents: 61900,
              categoryId: netflixCat,
              startDate: DateTime(2027, 1, 20)));
      final tx = (await db.select(db.txEntries).get()).single;
      expect(tx.amountCents, 54900);
      expect(tx.description, 'Netflix');
      final s = (await repo.byId(id))!;
      expect(SubscriptionSchedule.nextPayment(s.plan, {'2026-12'}, DateTime(2026, 12, 13))!.due,
          DateTime(2027, 1, 20));
    });

    test('deleting the expense reopens the cycle; it must stay an expense', () async {
      final id = await addNetflix();
      final r = await c
          .read(subscriptionServiceProvider)
          .recordPayment(subscriptionId: id, cycleKey: '2026-12');
      final txRepo = c.read(transactionRepositoryProvider);
      final salary =
          (await (db.select(db.categories)..where((x) => x.name.equals('Salary'))).getSingle()).id;
      await expectLater(
          txRepo.update(
              r.transactionId,
              TransactionInput(
                  amountCents: 100,
                  type: TxType.income,
                  categoryId: salary,
                  occurredAt: DateTime.now())),
          throwsA(isA<StateError>()));
      await c.read(transactionEntryServiceProvider).delete(r.transactionId);
      expect(await c.read(subscriptionRepositoryProvider).payments(), isEmpty);
      final again = await c
          .read(subscriptionServiceProvider)
          .recordPayment(subscriptionId: id, cycleKey: '2026-12');
      expect(again.duplicate, isFalse);
    });

    test('calendar shows each due date once, paid history after cancelling', () async {
      final id = await addNetflix(start: DateTime(2026, 10, 31));
      final repo = c.read(subscriptionRepositoryProvider);
      await c.read(subscriptionServiceProvider).recordPayment(subscriptionId: id, cycleKey: '2026-11');
      final now = DateTime(2026, 12, 13);
      var dues = subscriptionDuesIn(DateTime(2026, 11), await repo.all(), await repo.payments(), now);
      expect(dues.keys, [30]); // Nov 30, the last day
      expect(dues[30]!.single.status, PaymentStatus.paid);
      dues = subscriptionDuesIn(DateTime(2026, 12), await repo.all(), await repo.payments(), now);
      expect(dues[31]!.single.status, PaymentStatus.upcoming);
      // Income filter hides them; another category filter too.
      expect(
          subscriptionDuesIn(DateTime(2026, 12), await repo.all(), await repo.payments(), now,
              filter: const TxFilter(type: TypeFilter.income)),
          isEmpty);

      await repo.setCancelled(id, true);
      dues = subscriptionDuesIn(DateTime(2026, 11), await repo.all(), await repo.payments(), now);
      expect(dues[30]!.single.status, PaymentStatus.paid); // history stays
      dues = subscriptionDuesIn(DateTime(2027, 1), await repo.all(), await repo.payments(), now);
      expect(dues, isEmpty); // no future due dates
    });

    test('backup round-trips subscriptions and payment links', () async {
      final id = await addNetflix();
      await c.read(subscriptionServiceProvider).recordPayment(subscriptionId: id, cycleKey: '2026-12');
      final transfer = DataTransferService(db);
      final backup = await transfer.buildBackup(const AppSettings(onboarded: true));
      await c.read(subscriptionRepositoryProvider).setCancelled(id, true);
      await transfer.restore(backup, const AppSettings(onboarded: true));
      final subs = await db.select(db.subscriptions).get();
      expect(subs.single.name, 'Netflix');
      expect(subs.single.cancelledAt, isNull);
      expect((await db.select(db.subscriptionPayments).get()).single.cycle, '2026-12');
      // Older backups without subscriptions still restore.
      final old = Map<String, dynamic>.from(backup)
        ..remove('subscriptions')
        ..remove('subscriptionPayments')
        ..['version'] = 1;
      await transfer.restore(transfer.parseBackup(jsonEncode(old)), const AppSettings(onboarded: true));
      expect(await db.select(db.subscriptions).get(), isEmpty);
      expect(await db.select(db.txEntries).get(), hasLength(1));
    });
  });

  test('"Mark as paid" from a notification records once and clears that cycle', () async {
    final dir = await Directory.systemTemp.createTemp('altra_sub_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/altra.sqlite');
    AppDatabase open() => AppDatabase(NativeDatabase(file));

    var db = open();
    await SettingsRepository(db).save(const AppSettings(onboarded: true));
    final cat = (await (db.select(db.categories)..where((x) => x.name.equals('Entertainment')))
            .getSingle())
        .id;
    final id = await SubscriptionRepository(db).add(SubscriptionInput(
        name: 'Spotify', amountCents: 19400, categoryId: cat, startDate: DateTime(2026, 12, 18)));
    await db.close();

    final payload = ReminderPayload.parse('sub:$id:2026-12:123:e')!;
    final first = await recordPaymentFromReminder(payload, open);
    expect(first.message, '₱194.00 Spotify payment recorded as an expense');
    expect(first.cancelIds, hasLength(18));
    final second = await recordPaymentFromReminder(payload, open);
    expect(second.message, 'This Spotify payment was already recorded');

    db = open();
    expect(await db.select(db.txEntries).get(), hasLength(1));
    expect(await db.select(db.subscriptionPayments).get(), hasLength(1));
    await db.close();
  });

  test('upgrading a version 2 database adds subscriptions and keeps records', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
        CREATE TABLE categories (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL, type TEXT NOT NULL, icon_key TEXT NOT NULL DEFAULT 'other',
          is_default INTEGER NOT NULL DEFAULT 0, student_only INTEGER NOT NULL DEFAULT 0,
          archived INTEGER NOT NULL DEFAULT 0, sort_order INTEGER NOT NULL DEFAULT 100)''');
      raw.execute('''
        CREATE TABLE transactions (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          amount_cents INTEGER NOT NULL, type TEXT NOT NULL,
          category_id INTEGER NOT NULL REFERENCES categories (id),
          description TEXT NULL, payment_method TEXT NULL, occurred_at INTEGER NOT NULL,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, entry_key TEXT NULL)''');
      raw.execute("INSERT INTO categories (name, type) VALUES ('Entertainment', 'expense')");
      raw.execute('INSERT INTO transactions (amount_cents, type, category_id, description, '
          "occurred_at, created_at, updated_at) VALUES (999, 'expense', 1, 'Movie', 1, 1, 1)");
      raw.execute('PRAGMA user_version = 2');
    }));
    addTearDown(db.close);
    expect((await db.select(db.txEntries).get()).single.description, 'Movie');
    final id = await SubscriptionRepository(db).add(SubscriptionInput(
        name: 'Gym', amountCents: 150000, categoryId: 1, startDate: DateTime(2026, 12, 1)));
    expect((await SubscriptionRepository(db).byId(id))!.name, 'Gym');
  });
}

