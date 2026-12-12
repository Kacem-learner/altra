import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/money.dart';
import '../models/app_settings.dart';

class BackupFormatException implements Exception {
  BackupFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// CSV export plus local JSON backup and restore. Nothing is uploaded:
/// files are written to app storage and handed to the Android share sheet,
/// where the user chooses where to save them.
class DataTransferService {
  DataTransferService(this._db);
  final AppDatabase _db;

  static const backupFormat = 'altra-backup';
  /// 2 adds subscriptions and their payment links (older backups have none).
  static const backupVersion = 2;

  static String _stamp(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}_'
      '${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}';

  Future<Directory> _exportDir() async {
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'exports'));
    await dir.create(recursive: true);
    return dir;
  }

  /// Builds the CSV text for all transactions (newest first).
  Future<String> buildCsv(String currencyCode) async {
    final cats = {for (final c in await _db.select(_db.categories).get()) c.id: c.name};
    final txs = await (_db.select(_db.txEntries)
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .get();
    final rows = <List<dynamic>>[
      ['Date', 'Time', 'Type', 'Category', 'Amount ($currencyCode)', 'Payment method', 'Description'],
      for (final t in txs)
        [
          '${t.occurredAt.year}-${t.occurredAt.month.toString().padLeft(2, '0')}-${t.occurredAt.day.toString().padLeft(2, '0')}',
          '${t.occurredAt.hour.toString().padLeft(2, '0')}:${t.occurredAt.minute.toString().padLeft(2, '0')}',
          t.type == 'income' ? 'Income' : 'Expense',
          cats[t.categoryId] ?? 'Unknown',
          (t.type == 'income' ? '' : '-') + Money.plain(t.amountCents).replaceAll(',', ''),
          t.paymentMethod ?? '',
          t.description ?? '',
        ],
    ];
    return csv.encode(rows);
  }

  Future<int> transactionCount() async {
    final count = _db.txEntries.id.count();
    final row = await (_db.selectOnly(_db.txEntries)..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
  }

  Future<void> shareCsv(String currencyCode) async {
    final text = await buildCsv(currencyCode);
    final file = File(p.join((await _exportDir()).path,
        'altra_transactions_${_stamp(DateTime.now())}.csv'));
    await file.writeAsString(text);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'text/csv')],
      subject: 'ALTRA transactions',
    ));
  }

  /// Serializes all data. The app lock PIN is not included.
  Future<Map<String, dynamic>> buildBackup(AppSettings settings) async {
    String iso(DateTime d) => d.toIso8601String();
    final s = settings.toMap()
      ..remove('pinHash')
      ..remove('pinSalt')
      ..remove('lockEnabled')
      ..remove('biometricEnabled');
    if ((s['avatar'] ?? '').startsWith('file:')) s.remove('avatar');
    return {
      'format': backupFormat,
      'version': backupVersion,
      'createdAt': iso(DateTime.now()),
      'settings': s..removeWhere((k, v) => v == null),
      'categories': [
        for (final c in await _db.select(_db.categories).get())
          {
            'id': c.id,
            'name': c.name,
            'type': c.type,
            'iconKey': c.iconKey,
            'isDefault': c.isDefault,
            'studentOnly': c.studentOnly,
            'archived': c.archived,
            'sortOrder': c.sortOrder,
          },
      ],
      'transactions': [
        for (final t in await _db.select(_db.txEntries).get())
          {
            'id': t.id,
            'amountCents': t.amountCents,
            'type': t.type,
            'categoryId': t.categoryId,
            'description': t.description,
            'paymentMethod': t.paymentMethod,
            'occurredAt': iso(t.occurredAt),
            'createdAt': iso(t.createdAt),
            'updatedAt': iso(t.updatedAt),
          },
      ],
      'allowanceReceipts': [
        for (final r in await _db.select(_db.allowanceReceipts).get())
          {
            'id': r.id,
            'periodStart': iso(r.periodStart),
            'periodEnd': iso(r.periodEnd),
            'transactionId': r.transactionId,
          },
      ],
      'budgets': [
        for (final b in await _db.select(_db.budgets).get())
          {'id': b.id, 'categoryId': b.categoryId, 'limitCents': b.limitCents},
      ],
      'subscriptions': [
        for (final s in await _db.select(_db.subscriptions).get())
          {
            'id': s.id,
            'name': s.name,
            'amountCents': s.amountCents,
            'categoryId': s.categoryId,
            'startDate': iso(s.startDate),
            'description': s.description,
            'paymentMethod': s.paymentMethod,
            'cancelledAt': s.cancelledAt == null ? null : iso(s.cancelledAt!),
            'createdAt': iso(s.createdAt),
            'updatedAt': iso(s.updatedAt),
          },
      ],
      'subscriptionPayments': [
        for (final p in await _db.select(_db.subscriptionPayments).get())
          {
            'id': p.id,
            'subscriptionId': p.subscriptionId,
            'cycle': p.cycle,
            'dueDate': iso(p.dueDate),
            'transactionId': p.transactionId,
          },
      ],
    };
  }

  Future<void> shareBackup(AppSettings settings) async {
    final data = await buildBackup(settings);
    final file = File(p.join(
        (await _exportDir()).path, 'altra_backup_${_stamp(DateTime.now())}.json'));
    await file.writeAsString(const JsonEncoder.withIndent(' ').convert(data));
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/json')],
      subject: 'ALTRA backup',
    ));
  }

  /// Parses and validates a backup without changing anything.
  Map<String, dynamic> parseBackup(String raw) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw BackupFormatException('This file is not a valid ALTRA backup.');
    }
    if (decoded is! Map<String, dynamic> || decoded['format'] != backupFormat) {
      throw BackupFormatException('This file is not an ALTRA backup.');
    }
    if ((decoded['version'] as int? ?? 0) > backupVersion) {
      throw BackupFormatException('This backup was made by a newer version of ALTRA.');
    }
    for (final key in ['categories', 'transactions', 'allowanceReceipts', 'budgets']) {
      if (decoded[key] is! List) throw BackupFormatException('Backup is missing "$key".');
    }
    return decoded;
  }

  /// Replaces all data with the backup in a single database transaction.
  /// Security settings on this device are kept. Returns the restored
  /// settings.
  Future<AppSettings> restore(Map<String, dynamic> data, AppSettings current) async {
    DateTime d(dynamic v) => DateTime.parse(v as String);
    final settingsMap = <String, String>{
      for (final e in (data['settings'] as Map? ?? {}).entries)
        if (e.value != null) e.key as String: '${e.value}',
    };
    final restored = AppSettings.fromMap(settingsMap).copyWith(
      onboarded: true,
      lockEnabled: current.lockEnabled,
      pinHash: current.pinHash,
      pinSalt: current.pinSalt,
      biometricEnabled: current.biometricEnabled,
      avatar: settingsMap['avatar'] ?? current.avatar,
    );

    try {
      await _db.transaction(() async {
        await _db.delete(_db.subscriptionPayments).go();
        await _db.delete(_db.subscriptions).go();
        await _db.delete(_db.allowanceReceipts).go();
        await _db.delete(_db.budgets).go();
        await _db.delete(_db.txEntries).go();
        await _db.delete(_db.categories).go();
        await _db.batch((b) {
          for (final c in (data['categories'] as List).cast<Map<String, dynamic>>()) {
            b.insert(
                _db.categories,
                CategoriesCompanion.insert(
                  id: Value(c['id'] as int),
                  name: c['name'] as String,
                  type: c['type'] == 'income' ? 'income' : 'expense',
                  iconKey: Value(c['iconKey'] as String? ?? 'other'),
                  isDefault: Value(c['isDefault'] == true),
                  studentOnly: Value(c['studentOnly'] == true),
                  archived: Value(c['archived'] == true),
                  sortOrder: Value(c['sortOrder'] as int? ?? 100),
                ));
          }
          for (final t in (data['transactions'] as List).cast<Map<String, dynamic>>()) {
            b.insert(
                _db.txEntries,
                TxEntriesCompanion.insert(
                  id: Value(t['id'] as int),
                  amountCents: t['amountCents'] as int,
                  type: t['type'] == 'income' ? 'income' : 'expense',
                  categoryId: t['categoryId'] as int,
                  description: Value(t['description'] as String?),
                  paymentMethod: Value(t['paymentMethod'] as String?),
                  occurredAt: d(t['occurredAt']),
                  createdAt: d(t['createdAt']),
                  updatedAt: d(t['updatedAt']),
                ));
          }
          for (final r in (data['allowanceReceipts'] as List).cast<Map<String, dynamic>>()) {
            b.insert(
                _db.allowanceReceipts,
                AllowanceReceiptsCompanion.insert(
                  id: Value(r['id'] as int),
                  periodStart: d(r['periodStart']),
                  periodEnd: d(r['periodEnd']),
                  transactionId: r['transactionId'] as int,
                ));
          }
          for (final bu in (data['budgets'] as List).cast<Map<String, dynamic>>()) {
            b.insert(
                _db.budgets,
                BudgetsCompanion.insert(
                  id: Value(bu['id'] as int),
                  categoryId: Value(bu['categoryId'] as int?),
                  limitCents: bu['limitCents'] as int,
                ));
          }
          for (final s in (data['subscriptions'] as List? ?? const [])
              .cast<Map<String, dynamic>>()) {
            b.insert(
                _db.subscriptions,
                SubscriptionsCompanion.insert(
                  id: Value(s['id'] as int),
                  name: s['name'] as String,
                  amountCents: s['amountCents'] as int,
                  categoryId: s['categoryId'] as int,
                  startDate: d(s['startDate']),
                  description: Value(s['description'] as String?),
                  paymentMethod: Value(s['paymentMethod'] as String?),
                  cancelledAt:
                      Value(s['cancelledAt'] == null ? null : d(s['cancelledAt'])),
                  createdAt: d(s['createdAt']),
                  updatedAt: d(s['updatedAt']),
                ));
          }
          for (final p in (data['subscriptionPayments'] as List? ?? const [])
              .cast<Map<String, dynamic>>()) {
            b.insert(
                _db.subscriptionPayments,
                SubscriptionPaymentsCompanion.insert(
                  id: Value(p['id'] as int),
                  subscriptionId: p['subscriptionId'] as int,
                  cycle: p['cycle'] as String,
                  dueDate: d(p['dueDate']),
                  transactionId: p['transactionId'] as int,
                ));
          }
        });
        // Ensure the default categories exist even for very old backups.
        final cats = await _db.select(_db.categories).get();
        if (cats.isEmpty) await _db.seedDefaultCategories();
      });
    } on BackupFormatException {
      rethrow;
    } catch (e) {
      throw BackupFormatException('The backup could not be restored: it is damaged or incomplete.');
    }
    return restored;
  }
}
