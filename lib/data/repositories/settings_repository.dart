
import '../../core/database/app_database.dart';
import '../models/app_settings.dart';

class SettingsRepository {
  SettingsRepository(this._db);
  final AppDatabase _db;

  Future<AppSettings> load() async {
    final rows = await _db.select(_db.settings).get();
    return AppSettings.fromMap({for (final r in rows) r.key: r.value});
  }

  Future<void> save(AppSettings s) async {
    final map = s.toMap();
    await _db.transaction(() async {
      for (final e in map.entries) {
        if (e.value == null) {
          await (_db.delete(_db.settings)..where((t) => t.key.equals(e.key))).go();
        } else {
          await _db.into(_db.settings).insertOnConflictUpdate(
              SettingsCompanion.insert(key: e.key, value: e.value!));
        }
      }
    });
  }
}
