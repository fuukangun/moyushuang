import 'package:sqflite/sqflite.dart';

/// 数据库 schema 版本与 DDL（技术方案 4.2）。
const int dbSchemaVersion = 7;

/// 饮用记录表 DDL（v4 → v5 迁移与新建库共用；v7 起含 bag_id）。
String drinkLogsTableDdl(String tableName) => '''
CREATE TABLE $tableName (
  id          TEXT PRIMARY KEY,
  bean_id     TEXT NOT NULL REFERENCES beans(id),
  bag_id      TEXT REFERENCES bags(id),
  drunk_date  TEXT NOT NULL,
  grams       INTEGER NOT NULL CHECK (grams BETWEEN 1 AND 500),
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL,
  deleted_at  TEXT
)''';

/// 豆款表 DDL（新建库与 v2 → v3 迁移重建表时复用；含 v4 与 v6 新增列）。
String beansTableDdl(String tableName) => '''
CREATE TABLE $tableName (
  id           TEXT PRIMARY KEY,
  name         TEXT NOT NULL,
  roaster      TEXT NOT NULL,
  variety      TEXT NOT NULL,
  origin       TEXT,
  estate       TEXT,
  altitude     TEXT,
  station      TEXT,
  process      TEXT NOT NULL,
  roast_level  TEXT NOT NULL CHECK (roast_level IN ('extraLight','light','mediumLight','medium','mediumDark','dark')),
  flavor_notes TEXT NOT NULL,
  repurchase   TEXT CHECK (repurchase IN ('yes','no')),
  is_favorite  INTEGER NOT NULL DEFAULT 0,
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_at   TEXT
)''';

final List<String> _ddl = [
  '''
CREATE TABLE app_meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
)''',
  '''
CREATE TABLE equipment (
  id          TEXT PRIMARY KEY,
  type        TEXT NOT NULL CHECK (type IN ('filter','grinder')),
  name        TEXT NOT NULL,
  filter_type TEXT CHECK (filter_type IN ('v60','flat','trapezoid','clever','other')),
  notes       TEXT,
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL,
  deleted_at  TEXT,
  CHECK (
    (type = 'filter'  AND filter_type IS NOT NULL) OR
    (type = 'grinder' AND filter_type IS NULL)
  )
)''',
  'CREATE INDEX idx_equipment_type       ON equipment(type)',
  'CREATE INDEX idx_equipment_updated_at ON equipment(updated_at)',
  'CREATE INDEX idx_equipment_type_name  ON equipment(type, name)',
  beansTableDdl('beans'),
  'CREATE INDEX idx_beans_updated_at    ON beans(updated_at)',
  'CREATE INDEX idx_beans_name_roaster  ON beans(name, roaster)',
  '''
CREATE TABLE bags (
  id               TEXT PRIMARY KEY,
  bean_id          TEXT NOT NULL REFERENCES beans(id),
  weight_grams     INTEGER NOT NULL CHECK (weight_grams BETWEEN 1 AND 99999),
  price_cents      INTEGER NOT NULL CHECK (price_cents BETWEEN 1 AND 99999999),
  roast_date       TEXT NOT NULL,
  purchase_date    TEXT,
  purchase_channel TEXT CHECK (purchase_channel IN ('淘宝','抖音','京东','小红书','拼多多','快团团','线下店','微店','小程序','其它')),
  status           TEXT NOT NULL CHECK (status IN ('unopened','drinking','finished')),
  opened_date      TEXT,
  notes            TEXT,
  created_at       TEXT NOT NULL,
  updated_at       TEXT NOT NULL,
  deleted_at       TEXT
)''',
  'CREATE INDEX idx_bags_bean_id       ON bags(bean_id)',
  'CREATE INDEX idx_bags_status        ON bags(status)',
  'CREATE INDEX idx_bags_purchase_date ON bags(purchase_date)',
  'CREATE INDEX idx_bags_updated_at    ON bags(updated_at)',
  '''
CREATE TABLE brew_plans (
  id                    TEXT PRIMARY KEY,
  bean_id               TEXT NOT NULL REFERENCES beans(id),
  name                  TEXT NOT NULL,
  method                TEXT NOT NULL DEFAULT 'pourOver' CHECK (method = 'pourOver'),
  filter_equipment_id   TEXT NOT NULL REFERENCES equipment(id),
  grinder_equipment_id  TEXT REFERENCES equipment(id),
  grind_setting         TEXT NOT NULL,
  dose_tenths           INTEGER CHECK (dose_tenths BETWEEN 1 AND 5000),
  water_ml              INTEGER CHECK (water_ml BETWEEN 1 AND 9999),
  water_temp_c          INTEGER CHECK (water_temp_c BETWEEN 0 AND 100),
  total_time_seconds    INTEGER CHECK (total_time_seconds BETWEEN 1 AND 5999),
  steps                 TEXT,
  notes                 TEXT,
  is_current            INTEGER NOT NULL DEFAULT 0 CHECK (is_current IN (0,1)),
  created_at            TEXT NOT NULL,
  updated_at            TEXT NOT NULL,
  deleted_at            TEXT
)''',
  'CREATE INDEX idx_brew_plans_bean_id              ON brew_plans(bean_id)',
  'CREATE INDEX idx_brew_plans_filter_equipment_id  ON brew_plans(filter_equipment_id)',
  'CREATE INDEX idx_brew_plans_grinder_equipment_id ON brew_plans(grinder_equipment_id)',
  'CREATE INDEX idx_brew_plans_updated_at           ON brew_plans(updated_at)',
  'CREATE INDEX idx_brew_plans_bean_current         ON brew_plans(bean_id, is_current)',
  'CREATE INDEX idx_brew_plans_bean_name            ON brew_plans(bean_id, name)',
  drinkLogsTableDdl('drink_logs'),
  'CREATE INDEX idx_drink_logs_drunk_date ON drink_logs(drunk_date)',
  'CREATE INDEX idx_drink_logs_bean_id    ON drink_logs(bean_id)',
  'CREATE INDEX idx_drink_logs_updated_at ON drink_logs(updated_at)',
  'CREATE INDEX idx_drink_logs_bag_id     ON drink_logs(bag_id)',
];

Future<void> createSchema(DatabaseExecutor db) async {
  for (final sql in _ddl) {
    await db.execute(sql);
  }
  await db.insert('app_meta', {'key': 'db_schema_version', 'value': '$dbSchemaVersion'});
  await db.insert('app_meta', {'key': 'theme_mode', 'value': 'system'});
}

/// 升级已有数据库：v2 → v3（重建 beans 表）、v3 → v4（beans 表新增庄园/海拔/处理站列）、
/// v4 → v5（新增 drink_logs 表）、v5 → v6（beans 表新增 is_favorite 列）、
/// v6 → v7（drink_logs 新增 bag_id 列与索引）。
Future<void> migrateSchema(DatabaseExecutor db, int oldVersion, int newVersion) async {
  if (oldVersion < 3) {
    await _migrateV2ToV3(db);
  }
  if (oldVersion < 4) {
    await _migrateV3ToV4(db);
  }
  if (oldVersion < 5) {
    await _migrateV4ToV5(db);
  }
  if (oldVersion < 6) {
    await _migrateV5ToV6(db);
  }
  if (oldVersion < 7) {
    await _migrateV6ToV7(db);
  }
}

/// v2 → v3：重建 beans 表，放宽 roast_level 约束以支持「极浅烘 extraLight」。
/// 调用前由 [AppDatabase.open] 在升级窗口内临时关闭外键，提交后统一校验。
Future<void> _migrateV2ToV3(DatabaseExecutor db) async {
  await db.execute(beansTableDdl('beans_v3'));
  await db.execute('''
INSERT INTO beans_v3 (
  id, name, roaster, variety, origin, process, roast_level,
  flavor_notes, repurchase, created_at, updated_at, deleted_at
)
SELECT
  id, name, roaster, variety, origin, process, roast_level,
  flavor_notes, repurchase, created_at, updated_at, deleted_at
FROM beans
''');
  await db.execute('DROP TABLE beans');
  await db.execute('ALTER TABLE beans_v3 RENAME TO beans');
  await db.execute('CREATE INDEX idx_beans_updated_at   ON beans(updated_at)');
  await db.execute('CREATE INDEX idx_beans_name_roaster ON beans(name, roaster)');
  await db.execute("UPDATE app_meta SET value = '3' WHERE key = 'db_schema_version'");
}

/// v3 → v4：beans 表新增 estate / altitude / station 三个可空文本列。
/// 仅追加列、不重建表，外键无需关闭；若列已存在（v2 直接升级到 v4 时重建表已带新列）则跳过。
Future<void> _migrateV3ToV4(DatabaseExecutor db) async {
  final cols = await db.rawQuery('PRAGMA table_info(beans)');
  final existing = cols.map((r) => r['name'] as String).toSet();
  const added = ['estate', 'altitude', 'station'];
  for (final name in added) {
    if (!existing.contains(name)) {
      await db.execute('ALTER TABLE beans ADD COLUMN $name TEXT');
    }
  }
  await db.execute("UPDATE app_meta SET value = '4' WHERE key = 'db_schema_version'");
}

/// v4 → v5：新增 drink_logs 表与 3 条索引，不改动既有表与数据。
/// 建表前检查 sqlite_master 保证幂等。
Future<void> _migrateV4ToV5(DatabaseExecutor db) async {
  final existing = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'drink_logs'",
  );
  if (existing.isEmpty) {
    await db.execute(drinkLogsTableDdl('drink_logs'));
    await db.execute('CREATE INDEX idx_drink_logs_drunk_date ON drink_logs(drunk_date)');
    await db.execute('CREATE INDEX idx_drink_logs_bean_id    ON drink_logs(bean_id)');
    await db.execute('CREATE INDEX idx_drink_logs_updated_at ON drink_logs(updated_at)');
  }
  await db.execute("UPDATE app_meta SET value = '5' WHERE key = 'db_schema_version'");
}

/// v5 → v6：beans 表新增 is_favorite 列（INTEGER NOT NULL DEFAULT 0）。
/// 只追加列、不重建表；v2 直接升级时重建表已带该列，先查 PRAGMA 保证幂等。
Future<void> _migrateV5ToV6(DatabaseExecutor db) async {
  final cols = await db.rawQuery('PRAGMA table_info(beans)');
  final existing = cols.map((r) => r['name'] as String).toSet();
  if (!existing.contains('is_favorite')) {
    await db.execute('ALTER TABLE beans ADD COLUMN is_favorite INTEGER NOT NULL DEFAULT 0');
  }
  await db.execute("UPDATE app_meta SET value = '6' WHERE key = 'db_schema_version'");
}

/// v6 → v7：drink_logs 表新增可空列 bag_id（引用 bags.id）与索引 idx_drink_logs_bag_id。
/// 只追加列与索引、不重建表；v2～v4 直接升级时建表 DDL 已含该列，先查 PRAGMA 保证幂等。
Future<void> _migrateV6ToV7(DatabaseExecutor db) async {
  final cols = await db.rawQuery('PRAGMA table_info(drink_logs)');
  final existing = cols.map((r) => r['name'] as String).toSet();
  if (!existing.contains('bag_id')) {
    await db.execute('ALTER TABLE drink_logs ADD COLUMN bag_id TEXT REFERENCES bags(id)');
  }
  await db.execute('CREATE INDEX IF NOT EXISTS idx_drink_logs_bag_id ON drink_logs(bag_id)');
  await db.execute("UPDATE app_meta SET value = '7' WHERE key = 'db_schema_version'");
}
