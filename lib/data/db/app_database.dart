import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'schema.dart';

/// 数据库入口：打开、建表、事务与一致性校验。
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;
  static AppDatabase? _instance;

  static const String dbFileName = 'moyushuang.db';

  /// 生产环境初始化（单例）。
  static Future<AppDatabase> init() async {
    final existing = _instance;
    if (existing != null) return existing;
    final path = p.join(await getDatabasesPath(), dbFileName);
    final instance = await open(path: path);
    _instance = instance;
    return instance;
  }

  /// 打开数据库；测试可传入自定义 factory 与 path（如内存库）。
  static Future<AppDatabase> open({
    required String path,
    DatabaseFactory? factory,
    bool singleInstance = true,
  }) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: dbSchemaVersion,
        singleInstance: singleInstance,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          // 升级期间临时关闭外键：v2 → v3 需重建被 bags / brew_plans 引用的 beans 表，
          // 提交后由 onOpen 重新开启并做 foreign_key_check 校验。
          final rows = await db.rawQuery('PRAGMA user_version');
          final version = (rows.first.values.first as num?)?.toInt() ?? 0;
          if (version > 0 && version < dbSchemaVersion) {
            await db.execute('PRAGMA foreign_keys = OFF');
          }
        },
        onCreate: (db, version) async {
          await createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await migrateSchema(db, oldVersion, newVersion);
        },
        onOpen: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          final broken = await db.rawQuery('PRAGMA foreign_key_check');
          if (broken.isNotEmpty) {
            throw StateError('foreign key check failed after migration');
          }
        },
      ),
    );
    await _verifyMeta(db);
    return AppDatabase._(db);
  }

  static Future<void> _verifyMeta(Database db) async {
    final rows = await db.query('app_meta', where: 'key = ?', whereArgs: ['db_schema_version']);
    if (rows.isEmpty) {
      throw StateError('app_meta.db_schema_version missing');
    }
    final value = rows.first['value'];
    if (value != '$dbSchemaVersion') {
      throw StateError('app_meta.db_schema_version mismatch: $value');
    }
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) =>
      db.transaction<T>(action);

  Future<void> close() async {
    await db.close();
    if (identical(_instance, this)) _instance = null;
  }
}
