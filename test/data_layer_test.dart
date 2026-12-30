import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/formatters.dart';
import 'package:moyushuang/core/result.dart';
import 'package:moyushuang/data/backup/backup_export_service.dart';
import 'package:moyushuang/data/backup/backup_import_service.dart';
import 'package:moyushuang/data/backup/checksum.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/db/schema.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/data/models/drink_log.dart';
import 'package:moyushuang/data/repositories/bag_repository.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/drink_log_repository.dart';
import 'package:moyushuang/data/repositories/equipment_repository.dart';
import 'package:moyushuang/data/repositories/plan_repository.dart';
import 'package:moyushuang/data/repositories/settings_repository.dart';
import 'package:moyushuang/data/repositories/stats_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

BeanDraft beanDraft({
  String name = '花魁 8.0',
  String roaster = '某某烘焙',
  String variety = '原生种',
  String? origin = '埃塞俄比亚 · 古吉 · 罕贝拉',
  String? estate = '罕贝拉合作社',
  String? altitude = '2000–2300m',
  String? station = '罕贝拉处理站',
  String process = '日晒',
  RoastLevel level = RoastLevel.light,
  String flavor = '柑橘、白桃、茉莉',
  Repurchase? repurchase = Repurchase.yes,
}) =>
    BeanDraft(
      name: name,
      roaster: roaster,
      variety: variety,
      origin: origin,
      estate: estate,
      altitude: altitude,
      station: station,
      process: process,
      roastLevel: level,
      flavorNotes: flavor,
      repurchase: repurchase,
    );

BagDraft bagDraft({
  int weight = 200,
  int price = 12800,
  String roastDate = '2026-01-01',
  String? purchaseDate = '2026-12-10',
  String? channel = '淘宝',
  BagStatus status = BagStatus.unopened,
  String? openedDate,
  String? notes,
}) =>
    BagDraft(
      weightGrams: weight,
      priceCents: price,
      roastDate: roastDate,
      purchaseDate: purchaseDate,
      purchaseChannel: channel,
      status: status,
      openedDate: openedDate,
      notes: notes,
    );

PlanDraft planDraft({
  String name = '日常手冲',
  required String filterId,
  String? grinderId,
  String grind = '22 格',
  int doseTenths = 150,
  int water = 240,
  int temp = 92,
  int time = 150,
  String steps = '闷蒸 30g / 30s，两段注水至 240g。',
  String? notes,
}) =>
    PlanDraft(
      name: name,
      filterEquipmentId: filterId,
      grinderEquipmentId: grinderId,
      grindSetting: grind,
      doseTenths: doseTenths,
      waterMl: water,
      waterTempC: temp,
      totalTimeSeconds: time,
      steps: steps,
      notes: notes,
    );

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase db;
  late EquipmentRepository equipmentRepo;
  late BeanRepository beanRepo;
  late BagRepository bagRepo;
  late PlanRepository planRepo;
  late StatsRepository statsRepo;
  late SettingsRepository settingsRepo;
  late BackupExportService exportService;
  late BackupImportService importService;
  late DrinkLogRepository drinkLogRepo;

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
      singleInstance: false,
    );
    equipmentRepo = EquipmentRepository(db);
    beanRepo = BeanRepository(db);
    bagRepo = BagRepository(db);
    planRepo = PlanRepository(db);
    statsRepo = StatsRepository(db);
    settingsRepo = SettingsRepository(db);
    exportService = BackupExportService(db);
    importService = BackupImportService(db);
    drinkLogRepo = DrinkLogRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> drinkingBagId(String beanId) async {
    final bags = await bagRepo.listValidByBean(beanId);
    return bags.firstWhere((b) => b.status == BagStatus.drinking).id;
  }

  group('数据库与主题', () {
    test('初始元数据与主题读写', () async {
      final meta = await db.db.query('app_meta');
      expect(meta.length, 2);
      expect(await settingsRepo.getThemeMode(), ThemeMode.system);
      await settingsRepo.setThemeMode(ThemeMode.dark);
      expect(await settingsRepo.getThemeMode(), ThemeMode.dark);
      await settingsRepo.setThemeMode(ThemeMode.light);
      expect(await settingsRepo.getThemeMode(), ThemeMode.light);
    });

    test('新建库为 schema 7，beans 含 is_favorite 与 drink_logs 含 bag_id', () async {
      final meta = await db.db.query(
        'app_meta',
        where: 'key = ?',
        whereArgs: ['db_schema_version'],
      );
      expect(meta.single['value'], '7');
      final logCols = await db.db.rawQuery('PRAGMA table_info(drink_logs)');
      expect(logCols.map((r) => r['name']).toList(), contains('bag_id'));
      final cols = await db.db.rawQuery('PRAGMA table_info(beans)');
      final fav = cols.firstWhere((r) => r['name'] == 'is_favorite');
      expect(fav['type'], 'INTEGER');
      expect(fav['notnull'], 1);
      expect(fav['dflt_value'], '0');
      final names = cols.map((r) => r['name'] as String).toList();
      expect(names.indexOf('is_favorite'), names.indexOf('repurchase') + 1);
      expect(names.indexOf('is_favorite'), names.indexOf('created_at') - 1);
    });

    test('清空全部数据保留主题', () async {
      await settingsRepo.setThemeMode(ThemeMode.dark);
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final bean = await beanRepo.createBeanWithFirstBag(
        beanDraft(),
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-12'),
      );
      await planRepo.savePlan(beanId: bean.id, draft: planDraft(filterId: filter.id));
      final bagId = await drinkingBagId(bean.id);
      final log = await drinkLogRepo.addLog(
        beanId: bean.id,
        bagId: bagId,
        drunkDate: '2026-12-19',
        grams: 15,
      );
      await drinkLogRepo.softDelete(log.id);
      await drinkLogRepo.addLog(
        beanId: bean.id,
        bagId: bagId,
        drunkDate: '2026-12-20',
        grams: 18,
      );

      await settingsRepo.clearAll();

      final summary = await exportService.summary();
      expect(summary.equipmentCount, 0);
      expect(summary.beanCount, 0);
      expect(summary.bagCount, 0);
      expect(summary.planCount, 0);
      expect(summary.drinkLogCount, 0);
      expect(await db.db.query('drink_logs'), isEmpty);
      expect(await settingsRepo.getThemeMode(), ThemeMode.dark);
    });
  });

  group('数据库迁移', () {
    test('v2 → v7 保留旧数据、放宽烘焙程度约束、新增列并创建 drink_logs 表', () async {
      final dir = await Directory.systemTemp.createTemp('moyushuang_mig_');
      final path = p.join(dir.path, 'mig.db');
      try {
        final old = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 2,
            onCreate: (db, version) async {
              await db.execute('CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
              await db.execute('''
CREATE TABLE equipment (
  id          TEXT PRIMARY KEY,
  type        TEXT NOT NULL CHECK (type IN ('filter','grinder')),
  name        TEXT NOT NULL,
  filter_type TEXT CHECK (filter_type IN ('v60','flat','trapezoid','clever','other')),
  notes       TEXT,
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL,
  deleted_at  TEXT
)''');
              await db.execute('''
CREATE TABLE beans (
  id           TEXT PRIMARY KEY,
  name         TEXT NOT NULL,
  roaster      TEXT NOT NULL,
  variety      TEXT NOT NULL,
  origin       TEXT,
  process      TEXT NOT NULL,
  roast_level  TEXT NOT NULL CHECK (roast_level IN ('light','mediumLight','medium','mediumDark','dark')),
  flavor_notes TEXT NOT NULL,
  repurchase   TEXT CHECK (repurchase IN ('yes','no')),
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_at   TEXT
)''');
              await db.execute('CREATE INDEX idx_beans_updated_at ON beans(updated_at)');
              await db.execute('CREATE INDEX idx_beans_name_roaster ON beans(name, roaster)');
              await db.execute('''
CREATE TABLE bags (
  id               TEXT PRIMARY KEY,
  bean_id          TEXT NOT NULL REFERENCES beans(id),
  weight_grams     INTEGER NOT NULL CHECK (weight_grams BETWEEN 1 AND 99999),
  price_cents      INTEGER NOT NULL CHECK (price_cents BETWEEN 1 AND 99999999),
  roast_date       TEXT NOT NULL,
  purchase_date    TEXT,
  purchase_channel TEXT,
  status           TEXT NOT NULL CHECK (status IN ('unopened','drinking','finished')),
  opened_date      TEXT,
  notes            TEXT,
  created_at       TEXT NOT NULL,
  updated_at       TEXT NOT NULL,
  deleted_at       TEXT
)''');
              await db.execute('CREATE INDEX idx_bags_bean_id ON bags(bean_id)');
              await db.execute('''
CREATE TABLE brew_plans (
  id                    TEXT PRIMARY KEY,
  bean_id               TEXT NOT NULL REFERENCES beans(id),
  name                  TEXT NOT NULL,
  method                TEXT NOT NULL DEFAULT 'pourOver' CHECK (method = 'pourOver'),
  filter_equipment_id   TEXT NOT NULL REFERENCES equipment(id),
  grinder_equipment_id  TEXT REFERENCES equipment(id),
  grind_setting         TEXT NOT NULL,
  dose_tenths           INTEGER,
  water_ml              INTEGER,
  water_temp_c          INTEGER,
  total_time_seconds    INTEGER,
  steps                 TEXT,
  notes                 TEXT,
  is_current            INTEGER NOT NULL DEFAULT 0 CHECK (is_current IN (0,1)),
  created_at            TEXT NOT NULL,
  updated_at            TEXT NOT NULL,
  deleted_at            TEXT
)''');
              await db.execute('CREATE INDEX idx_brew_plans_bean_id ON brew_plans(bean_id)');

              await db.insert('app_meta', {'key': 'db_schema_version', 'value': '2'});
              await db.insert('app_meta', {'key': 'theme_mode', 'value': 'dark'});
              await db.insert('equipment', {
                'id': 'eq-1',
                'type': 'filter',
                'name': 'Hario V60 02',
                'filter_type': 'v60',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('beans', {
                'id': 'bean-1',
                'name': '旧豆',
                'roaster': '某某烘焙',
                'variety': '原生种',
                'origin': '埃塞俄比亚',
                'process': '日晒',
                'roast_level': 'light',
                'flavor_notes': '柑橘',
                'repurchase': 'yes',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('bags', {
                'id': 'bag-1',
                'bean_id': 'bean-1',
                'weight_grams': 200,
                'price_cents': 10000,
                'roast_date': '2026-01-01',
                'status': 'unopened',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('brew_plans', {
                'id': 'plan-1',
                'bean_id': 'bean-1',
                'name': '日常手冲',
                'filter_equipment_id': 'eq-1',
                'grind_setting': '22 格',
                'is_current': 1,
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
            },
          ),
        );
        await old.close();

        final migrated = await AppDatabase.open(
          path: path,
          factory: databaseFactoryFfi,
          singleInstance: false,
        );
        try {
          final meta = await migrated.db.query('app_meta', orderBy: 'key');
          expect(
            {for (final r in meta) r['key']: r['value']},
            {'db_schema_version': '7', 'theme_mode': 'dark'},
          );
          final logTable = await migrated.db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'drink_logs'",
          );
          expect(logTable, hasLength(1));

          final detail = (await BeanRepository(migrated).detail('bean-1'))!;
          expect(detail.bean.name, '旧豆');
          expect(detail.bean.roastLevel, RoastLevel.light);
          // v4 新增列默认 NULL；v6 新增 is_favorite 默认 0
          expect(detail.bean.estate, isNull);
          expect(detail.bean.altitude, isNull);
          expect(detail.bean.station, isNull);
          expect(detail.bean.isFavorite, isFalse);
          expect(detail.bagCount, 1);
          expect(detail.planCount, 1);
          expect(detail.totalGrams, 200);
          expect(detail.averagePricePerGramText, '¥0.50/g');

          // 重建后索引仍在
          final indexes = await migrated.db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'beans'",
          );
          expect(
            indexes
                .map((r) => r['name'] as String)
                .where((name) => name.startsWith('idx_'))
                .toSet(),
            {'idx_beans_updated_at', 'idx_beans_name_roaster'},
          );

          // 迁移后可写入极浅烘与庄园/海拔/处理站
          final created = await BeanRepository(migrated).createBeanWithFirstBag(
            beanDraft(name: '极浅豆', roaster: '晨光烘焙', level: RoastLevel.extraLight),
            bagDraft(purchaseDate: '2026-12-20'),
          );
          expect(created.roastLevel, RoastLevel.extraLight);
          expect(created.estate, '罕贝拉合作社');
          expect(created.altitude, '2000–2300m');
          expect(created.station, '罕贝拉处理站');

          // 外键约束仍然生效
          await expectLater(
            migrated.db.insert('bags', {
              'id': 'bag-bad',
              'bean_id': 'missing-bean',
              'weight_grams': 200,
              'price_cents': 10000,
              'roast_date': '2026-01-01',
              'status': 'unopened',
              'created_at': '2026-01-01T00:00:00.000Z',
              'updated_at': '2026-01-01T00:00:00.000Z',
            }),
            throwsA(isA<DatabaseException>()),
          );
        } finally {
          await migrated.close();
        }
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('v3 → v7 为 beans 表追加列并创建 drink_logs 表，保留数据与索引', () async {
      final dir = await Directory.systemTemp.createTemp('moyushuang_mig34_');
      final path = p.join(dir.path, 'mig.db');
      try {
        final old = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 3,
            onCreate: (db, version) async {
              await db.execute('CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
              await db.execute('''
CREATE TABLE equipment (
  id          TEXT PRIMARY KEY,
  type        TEXT NOT NULL CHECK (type IN ('filter','grinder')),
  name        TEXT NOT NULL,
  filter_type TEXT CHECK (filter_type IN ('v60','flat','trapezoid','clever','other')),
  notes       TEXT,
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL,
  deleted_at  TEXT
)''');
              await db.execute('''
CREATE TABLE beans (
  id           TEXT PRIMARY KEY,
  name         TEXT NOT NULL,
  roaster      TEXT NOT NULL,
  variety      TEXT NOT NULL,
  origin       TEXT,
  process      TEXT NOT NULL,
  roast_level  TEXT NOT NULL CHECK (roast_level IN ('extraLight','light','mediumLight','medium','mediumDark','dark')),
  flavor_notes TEXT NOT NULL,
  repurchase   TEXT CHECK (repurchase IN ('yes','no')),
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_at   TEXT
)''');
              await db.execute('CREATE INDEX idx_beans_updated_at ON beans(updated_at)');
              await db.execute('CREATE INDEX idx_beans_name_roaster ON beans(name, roaster)');
              await db.execute('''
CREATE TABLE bags (
  id               TEXT PRIMARY KEY,
  bean_id          TEXT NOT NULL REFERENCES beans(id),
  weight_grams     INTEGER NOT NULL CHECK (weight_grams BETWEEN 1 AND 99999),
  price_cents      INTEGER NOT NULL CHECK (price_cents BETWEEN 1 AND 99999999),
  roast_date       TEXT NOT NULL,
  purchase_date    TEXT,
  purchase_channel TEXT,
  status           TEXT NOT NULL CHECK (status IN ('unopened','drinking','finished')),
  opened_date      TEXT,
  notes            TEXT,
  created_at       TEXT NOT NULL,
  updated_at       TEXT NOT NULL,
  deleted_at       TEXT
)''');
              await db.execute('CREATE INDEX idx_bags_bean_id ON bags(bean_id)');
              await db.execute('''
CREATE TABLE brew_plans (
  id                    TEXT PRIMARY KEY,
  bean_id               TEXT NOT NULL REFERENCES beans(id),
  name                  TEXT NOT NULL,
  method                TEXT NOT NULL DEFAULT 'pourOver' CHECK (method = 'pourOver'),
  filter_equipment_id   TEXT NOT NULL REFERENCES equipment(id),
  grinder_equipment_id  TEXT REFERENCES equipment(id),
  grind_setting         TEXT NOT NULL,
  dose_tenths           INTEGER,
  water_ml              INTEGER,
  water_temp_c          INTEGER,
  total_time_seconds    INTEGER,
  steps                 TEXT,
  notes                 TEXT,
  is_current            INTEGER NOT NULL DEFAULT 0 CHECK (is_current IN (0,1)),
  created_at            TEXT NOT NULL,
  updated_at            TEXT NOT NULL,
  deleted_at            TEXT
)''');
              await db.execute('CREATE INDEX idx_brew_plans_bean_id ON brew_plans(bean_id)');

              await db.insert('app_meta', {'key': 'db_schema_version', 'value': '3'});
              await db.insert('app_meta', {'key': 'theme_mode', 'value': 'system'});
              await db.insert('beans', {
                'id': 'bean-1',
                'name': '旧豆',
                'roaster': '某某烘焙',
                'variety': '原生种',
                'origin': '埃塞俄比亚',
                'process': '日晒',
                'roast_level': 'extraLight',
                'flavor_notes': '柑橘',
                'repurchase': 'yes',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('bags', {
                'id': 'bag-1',
                'bean_id': 'bean-1',
                'weight_grams': 200,
                'price_cents': 10000,
                'roast_date': '2026-01-01',
                'status': 'unopened',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
            },
          ),
        );
        await old.close();

        final migrated = await AppDatabase.open(
          path: path,
          factory: databaseFactoryFfi,
          singleInstance: false,
        );
        try {
          final meta = await migrated.db.query('app_meta', orderBy: 'key');
          expect(
            {for (final r in meta) r['key']: r['value']},
            {'db_schema_version': '7', 'theme_mode': 'system'},
          );
          final logTable = await migrated.db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'drink_logs'",
          );
          expect(logTable, hasLength(1));

          final cols = await migrated.db.rawQuery('PRAGMA table_info(beans)');
          final names = cols.map((r) => r['name'] as String).toSet();
          expect(
            names.containsAll({'origin', 'estate', 'altitude', 'station', 'is_favorite'}),
            isTrue,
          );

          final repo = BeanRepository(migrated);
          final before = (await repo.findValidById('bean-1'))!;
          expect(before.name, '旧豆');
          expect(before.roastLevel, RoastLevel.extraLight);
          expect(before.estate, isNull);
          expect(before.altitude, isNull);
          expect(before.station, isNull);
          expect(before.isFavorite, isFalse);

          // 迁移后可更新新字段，购买袋保持不变
          final updated = await repo.updateBean(
            'bean-1',
            beanDraft(
              name: '旧豆',
              roaster: '某某烘焙',
              variety: '原生种',
              origin: '埃塞俄比亚',
              estate: ' 旧庄园 ',
              altitude: '1900m',
              station: '旧处理站',
              process: '日晒',
              level: RoastLevel.extraLight,
              flavor: '柑橘',
            ),
          );
          expect(updated.estate, '旧庄园');
          expect(updated.altitude, '1900m');
          expect(updated.station, '旧处理站');
          expect((await repo.detail('bean-1'))!.bagCount, 1);

          final indexes = await migrated.db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'beans'",
          );
          expect(
            indexes
                .map((r) => r['name'] as String)
                .where((name) => name.startsWith('idx_'))
                .toSet(),
            {'idx_beans_updated_at', 'idx_beans_name_roaster'},
          );
        } finally {
          await migrated.close();
        }
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('v5 → v7 追加 is_favorite 与 bag_id 列，旧豆款（含软删除）全为 0，其余数据与索引保留', () async {
      final dir = await Directory.systemTemp.createTemp('moyushuang_mig56_');
      final path = p.join(dir.path, 'mig.db');
      try {
        final old = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 5,
            onCreate: (db, version) async {
              await db.execute('CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
              await db.execute('''
CREATE TABLE equipment (
  id          TEXT PRIMARY KEY,
  type        TEXT NOT NULL CHECK (type IN ('filter','grinder')),
  name        TEXT NOT NULL,
  filter_type TEXT CHECK (filter_type IN ('v60','flat','trapezoid','clever','other')),
  notes       TEXT,
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL,
  deleted_at  TEXT
)''');
              // v5 的 beans DDL：尚无 is_favorite 列
              await db.execute('''
CREATE TABLE beans (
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
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_at   TEXT
)''');
              await db.execute('CREATE INDEX idx_beans_updated_at ON beans(updated_at)');
              await db.execute('CREATE INDEX idx_beans_name_roaster ON beans(name, roaster)');
              await db.execute('''
CREATE TABLE bags (
  id               TEXT PRIMARY KEY,
  bean_id          TEXT NOT NULL REFERENCES beans(id),
  weight_grams     INTEGER NOT NULL CHECK (weight_grams BETWEEN 1 AND 99999),
  price_cents      INTEGER NOT NULL CHECK (price_cents BETWEEN 1 AND 99999999),
  roast_date       TEXT NOT NULL,
  purchase_date    TEXT,
  purchase_channel TEXT,
  status           TEXT NOT NULL CHECK (status IN ('unopened','drinking','finished')),
  opened_date      TEXT,
  notes            TEXT,
  created_at       TEXT NOT NULL,
  updated_at       TEXT NOT NULL,
  deleted_at       TEXT
)''');
              await db.execute('CREATE INDEX idx_bags_bean_id ON bags(bean_id)');
              await db.execute('''
CREATE TABLE brew_plans (
  id                    TEXT PRIMARY KEY,
  bean_id               TEXT NOT NULL REFERENCES beans(id),
  name                  TEXT NOT NULL,
  method                TEXT NOT NULL DEFAULT 'pourOver' CHECK (method = 'pourOver'),
  filter_equipment_id   TEXT NOT NULL REFERENCES equipment(id),
  grinder_equipment_id  TEXT REFERENCES equipment(id),
  grind_setting         TEXT NOT NULL,
  dose_tenths           INTEGER,
  water_ml              INTEGER,
  water_temp_c          INTEGER,
  total_time_seconds    INTEGER,
  steps                 TEXT,
  notes                 TEXT,
  is_current            INTEGER NOT NULL DEFAULT 0 CHECK (is_current IN (0,1)),
  created_at            TEXT NOT NULL,
  updated_at            TEXT NOT NULL,
  deleted_at            TEXT
)''');
              await db.execute('CREATE INDEX idx_brew_plans_bean_id ON brew_plans(bean_id)');
              await db.execute(drinkLogsTableDdl('drink_logs'));
              await db.execute('CREATE INDEX idx_drink_logs_drunk_date ON drink_logs(drunk_date)');
              await db.execute('CREATE INDEX idx_drink_logs_bean_id ON drink_logs(bean_id)');
              await db.execute('CREATE INDEX idx_drink_logs_updated_at ON drink_logs(updated_at)');

              await db.insert('app_meta', {'key': 'db_schema_version', 'value': '5'});
              await db.insert('app_meta', {'key': 'theme_mode', 'value': 'dark'});
              await db.insert('equipment', {
                'id': 'eq-1',
                'type': 'filter',
                'name': 'Hario V60 02',
                'filter_type': 'v60',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('beans', {
                'id': 'bean-1',
                'name': '旧豆',
                'roaster': '某某烘焙',
                'variety': '原生种',
                'origin': '埃塞俄比亚',
                'estate': '旧庄园',
                'process': '日晒',
                'roast_level': 'light',
                'flavor_notes': '柑橘',
                'repurchase': 'yes',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('beans', {
                'id': 'bean-2',
                'name': '已删除旧豆',
                'roaster': '某某烘焙',
                'variety': '原生种',
                'process': '水洗',
                'roast_level': 'medium',
                'flavor_notes': '坚果',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-02-01T00:00:00.000Z',
                'deleted_at': '2026-02-01T00:00:00.000Z',
              });
              await db.insert('bags', {
                'id': 'bag-1',
                'bean_id': 'bean-1',
                'weight_grams': 200,
                'price_cents': 10000,
                'roast_date': '2026-01-01',
                'status': 'drinking',
                'opened_date': '2026-01-02',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('brew_plans', {
                'id': 'plan-1',
                'bean_id': 'bean-1',
                'name': '日常手冲',
                'filter_equipment_id': 'eq-1',
                'grind_setting': '22 格',
                'is_current': 1,
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('drink_logs', {
                'id': 'log-1',
                'bean_id': 'bean-1',
                'drunk_date': '2026-12-19',
                'grams': 15,
                'created_at': '2026-12-19T00:00:00.000Z',
                'updated_at': '2026-12-19T00:00:00.000Z',
              });
            },
          ),
        );
        await old.close();

        final migrated = await AppDatabase.open(
          path: path,
          factory: databaseFactoryFfi,
          singleInstance: false,
        );
        try {
          final meta = await migrated.db.query('app_meta', orderBy: 'key');
          expect(
            {for (final r in meta) r['key']: r['value']},
            {'db_schema_version': '7', 'theme_mode': 'dark'},
          );
          final cols = await migrated.db.rawQuery('PRAGMA table_info(beans)');
          final fav = cols.firstWhere((r) => r['name'] == 'is_favorite');
          expect(fav['type'], 'INTEGER');
          expect(fav['notnull'], 1);
          expect(fav['dflt_value'], '0');

          final rows = await migrated.db.query('beans', orderBy: 'id ASC');
          expect(rows.map((r) => r['id']).toList(), ['bean-1', 'bean-2']);
          expect(rows.every((r) => r['is_favorite'] == 0), isTrue);
          expect(rows.last['deleted_at'], isNotNull);

          final repo = BeanRepository(migrated);
          final bean = (await repo.findValidById('bean-1'))!;
          expect(bean.estate, '旧庄园');
          expect(bean.repurchase, Repurchase.yes);
          expect(bean.isFavorite, isFalse);
          final detail = (await repo.detail('bean-1'))!;
          expect(detail.bagCount, 1);
          expect(detail.planCount, 1);
          expect((await DrinkLogRepository(migrated).monthLogs(DateTime(2026, 12, 1))).recordCount, 1);

          // 迁移后可写入喜爱并刷新 updated_at
          await repo.setFavorite('bean-1', true);
          expect((await repo.findValidById('bean-1'))!.isFavorite, isTrue);

          final beanIndexes = await migrated.db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'beans'",
          );
          expect(
            beanIndexes
                .map((r) => r['name'] as String)
                .where((name) => name.startsWith('idx_'))
                .toSet(),
            {'idx_beans_updated_at', 'idx_beans_name_roaster'},
          );
          final logIndexes = await migrated.db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'drink_logs'",
          );
          expect(
            logIndexes
                .map((r) => r['name'] as String)
                .where((name) => name.startsWith('idx_'))
                .toSet(),
            {
              'idx_drink_logs_drunk_date',
              'idx_drink_logs_bean_id',
              'idx_drink_logs_bag_id',
              'idx_drink_logs_updated_at',
            },
          );
        } finally {
          await migrated.close();
        }
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('v6 → v7 真实迁移：旧 drink_logs 追加可空 bag_id 列与索引，历史记录 bag_id 为 NULL 且外键校验通过',
        () async {
      final dir = await Directory.systemTemp.createTemp('moyushuang_mig67_');
      final path = p.join(dir.path, 'mig.db');
      try {
        final old = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 6,
            onCreate: (db, version) async {
              await db.execute('CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
              await db.execute('''
CREATE TABLE beans (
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
)''');
              await db.execute('''
CREATE TABLE bags (
  id               TEXT PRIMARY KEY,
  bean_id          TEXT NOT NULL REFERENCES beans(id),
  weight_grams     INTEGER NOT NULL CHECK (weight_grams BETWEEN 1 AND 99999),
  price_cents      INTEGER NOT NULL CHECK (price_cents BETWEEN 1 AND 99999999),
  roast_date       TEXT NOT NULL,
  purchase_date    TEXT,
  purchase_channel TEXT,
  status           TEXT NOT NULL CHECK (status IN ('unopened','drinking','finished')),
  opened_date      TEXT,
  notes            TEXT,
  created_at       TEXT NOT NULL,
  updated_at       TEXT NOT NULL,
  deleted_at       TEXT
)''');
              // v6 的 drink_logs：尚无 bag_id 列
              await db.execute('''
CREATE TABLE drink_logs (
  id          TEXT PRIMARY KEY,
  bean_id     TEXT NOT NULL REFERENCES beans(id),
  drunk_date  TEXT NOT NULL,
  grams       INTEGER NOT NULL CHECK (grams BETWEEN 1 AND 500),
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL,
  deleted_at  TEXT
)''');
              await db.execute('CREATE INDEX idx_drink_logs_drunk_date ON drink_logs(drunk_date)');
              await db.execute('CREATE INDEX idx_drink_logs_bean_id ON drink_logs(bean_id)');
              await db.execute('CREATE INDEX idx_drink_logs_updated_at ON drink_logs(updated_at)');

              await db.insert('app_meta', {'key': 'db_schema_version', 'value': '6'});
              await db.insert('app_meta', {'key': 'theme_mode', 'value': 'light'});
              await db.insert('beans', {
                'id': 'bean-1',
                'name': '旧豆',
                'roaster': '某某烘焙',
                'variety': '原生种',
                'process': '日晒',
                'roast_level': 'light',
                'flavor_notes': '柑橘',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('bags', {
                'id': 'bag-1',
                'bean_id': 'bean-1',
                'weight_grams': 200,
                'price_cents': 10000,
                'roast_date': '2026-01-01',
                'status': 'drinking',
                'opened_date': '2026-01-02',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('drink_logs', {
                'id': 'log-1',
                'bean_id': 'bean-1',
                'drunk_date': '2026-12-19',
                'grams': 15,
                'created_at': '2026-12-19T00:00:00.000Z',
                'updated_at': '2026-12-19T00:00:00.000Z',
              });
            },
          ),
        );
        await old.close();

        final migrated = await AppDatabase.open(
          path: path,
          factory: databaseFactoryFfi,
          singleInstance: false,
        );
        try {
          final meta = await migrated.db.query('app_meta', orderBy: 'key');
          expect(
            {for (final r in meta) r['key']: r['value']},
            {'db_schema_version': '7', 'theme_mode': 'light'},
          );

          final cols = await migrated.db.rawQuery('PRAGMA table_info(drink_logs)');
          final names = cols.map((r) => r['name'] as String).toList();
          expect(names, contains('bag_id'));
          final bagCol = cols.firstWhere((r) => r['name'] == 'bag_id');
          expect(bagCol['type'], 'TEXT');
          expect(bagCol['notnull'], 0);

          final logs = await migrated.db.query('drink_logs');
          expect(logs.length, 1);
          expect(logs.single['bag_id'], isNull);
          expect(logs.single['grams'], 15);

          final indexes = await migrated.db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'drink_logs'",
          );
          expect(
            indexes
                .map((r) => r['name'] as String)
                .where((name) => name.startsWith('idx_'))
                .toSet(),
            {
              'idx_drink_logs_drunk_date',
              'idx_drink_logs_bean_id',
              'idx_drink_logs_bag_id',
              'idx_drink_logs_updated_at',
            },
          );

          // 旧记录可在迁移后绑定到购买袋
          await migrated.db.update(
            'drink_logs',
            {'bag_id': 'bag-1'},
            where: 'id = ?',
            whereArgs: ['log-1'],
          );
          final updated = await migrated.db.query('drink_logs', where: 'id = ?', whereArgs: ['log-1']);
          expect(updated.single['bag_id'], 'bag-1');

          final fk = await migrated.db.rawQuery('PRAGMA foreign_key_check');
          expect(fk, isEmpty);
        } finally {
          await migrated.close();
        }
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });

  group('豆款与购买袋', () {
    test('豆款庄园/海拔/处理站字段读写、去空白与清空', () async {
      final bean = await beanRepo.createBeanWithFirstBag(
        beanDraft(
          name: '花魁 8.0',
          roaster: '某某烘焙',
          estate: ' 罕贝拉合作社 ',
          altitude: ' 1900-2100m ',
          station: ' 罕贝拉处理站 ',
        ),
        bagDraft(),
      );
      final loaded = (await beanRepo.findValidById(bean.id))!;
      expect(loaded.estate, '罕贝拉合作社');
      expect(loaded.altitude, '1900-2100m');
      expect(loaded.station, '罕贝拉处理站');

      // 全部留空 → 存 NULL
      final cleared = await beanRepo.updateBean(
        bean.id,
        beanDraft(estate: '   ', altitude: '', station: null),
      );
      expect(cleared.estate, isNull);
      expect(cleared.altitude, isNull);
      expect(cleared.station, isNull);
      final reloaded = (await beanRepo.findValidById(bean.id))!;
      expect(reloaded.estate, isNull);
      expect(reloaded.altitude, isNull);
      expect(reloaded.station, isNull);

      // 只填其中一项时其余保持 NULL
      final partial = await beanRepo.updateBean(
        bean.id,
        beanDraft(estate: null, altitude: '2000m', station: '  '),
      );
      expect(partial.estate, isNull);
      expect(partial.altitude, '2000m');
      expect(partial.station, isNull);
    });

    test('新建豆款 + 首袋事务与唯一性校验', () async {
      final bean = await beanRepo.createBeanWithFirstBag(beanDraft(), bagDraft());
      expect(bean.name, '花魁 8.0');
      expect(bean.origin, '埃塞俄比亚 · 古吉 · 罕贝拉');
      expect(bean.estate, '罕贝拉合作社');
      expect(bean.altitude, '2000–2300m');
      expect(bean.station, '罕贝拉处理站');
      expect((await bagRepo.listValidByBean(bean.id)).length, 1);
      expect((await beanRepo.detail(bean.id))!.totalSpentCents, 12800);

      await expectLater(
        beanRepo.createBeanWithFirstBag(
          beanDraft(name: ' 花魁   8.0 ', roaster: '某某烘焙'),
          bagDraft(),
        ),
        throwsA(isA<DuplicateBeanException>()),
      );

      // 编辑自身不算重复
      final updated = await beanRepo.updateBean(bean.id, beanDraft(flavor: '白桃、茉莉'));
      expect(updated.flavorNotes, '白桃、茉莉');

      final bean2 = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '肯尼亚 AA', roaster: '晨光烘焙', process: '水洗', level: RoastLevel.mediumLight),
        bagDraft(),
      );
      await expectLater(
        beanRepo.updateBean(bean2.id, beanDraft()),
        throwsA(isA<ValidationException>()),
      );

      // 软删除后可复用同款名称
      await beanRepo.deleteBean(bean.id);
      final bean3 = await beanRepo.createBeanWithFirstBag(beanDraft(), bagDraft());
      expect(bean3.id, isNot(bean.id));
    });

    test('豆款详情汇总累计克价（累计花费 ÷ 累计克数）', () async {
      final bean = await beanRepo.createBeanWithFirstBag(
        beanDraft(),
        bagDraft(price: 9900, weight: 227),
      );
      await beanRepo.addBagToBean(
        bean.id,
        bagDraft(price: 11800, weight: 200, purchaseDate: '2026-12-11'),
      );
      await beanRepo.addBagToBean(
        bean.id,
        bagDraft(price: 12800, weight: 200, purchaseDate: '2026-12-12'),
      );
      final detail = (await beanRepo.detail(bean.id))!;
      expect(detail.bagCount, 3);
      expect(detail.totalSpentCents, 34500);
      expect(detail.totalGrams, 627);
      expect(detail.averagePricePerGramText, '¥0.55/g');
      expect(detail.latestPricePerGramText, '¥0.64/g');
    });

    test('极浅烘可保存读回，统计按烘焙程度固定顺序排在最前', () async {
      expect(RoastLevel.extraLight.code, 'extraLight');
      expect(RoastLevel.extraLight.label, '极浅烘');
      expect(RoastLevel.labelOf('extraLight'), '极浅烘');
      expect(RoastLevel.tryFromCode('extraLight'), RoastLevel.extraLight);
      expect(RoastLevel.values.first, RoastLevel.extraLight);

      await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '浅烘豆', roaster: 'R1', level: RoastLevel.light),
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-01'),
      );
      final extra = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '极浅豆', roaster: 'R1', level: RoastLevel.extraLight),
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-02'),
      );
      expect((await beanRepo.findValidById(extra.id))!.roastLevel, RoastLevel.extraLight);

      final dec = await statsRepo.monthly(DateTime(2026, 12, 1));
      expect(dec.roastLevels.map((r) => r.name).toList(), ['极浅烘', '浅烘']);
      expect(dec.roastLevels.map((r) => r.count).toList(), [1, 1]);
      expect(dec.roastLevels.map((r) => r.percent).toList(), [50, 50]);
    });

    test('状态切换自动开袋日期；删除非最后一袋与最后一袋', () async {
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final bean = await beanRepo.createBeanWithFirstBag(
        beanDraft(),
        bagDraft(status: BagStatus.unopened, openedDate: null),
      );
      await planRepo.savePlan(beanId: bean.id, draft: planDraft(filterId: filter.id));

      final bag1 = (await bagRepo.listValidByBean(bean.id)).first;
      expect(bag1.openedDate, isNull);
      final changed = await bagRepo.updateStatus(bag1.id, BagStatus.drinking);
      expect(changed.openedDate, todayYmd());

      final bag2 = await beanRepo.addBagToBean(bean.id, bagDraft(purchaseDate: '2026-12-12'));

      final r1 = await bagRepo.deleteBag(bag2.id);
      expect(r1.beanDeleted, isFalse);
      expect(await bagRepo.countValidForBean(bean.id), 1);
      expect(await beanRepo.findValidById(bean.id), isNotNull);
      expect(await planRepo.countValidForBean(bean.id), 1);

      final r2 = await bagRepo.deleteBag(bag1.id);
      expect(r2.beanDeleted, isTrue);
      expect(r2.deletedPlans, 1);
      expect(await beanRepo.findValidById(bean.id), isNull);
      expect(await planRepo.countValidForBean(bean.id), 0);
      expect(await bagRepo.countValidForBean(bean.id), 0);
    });
  });

  group('豆款喜爱标记', () {
    test('新建默认未喜爱；setFavorite 只更新 is_favorite 与 updated_at，同款多袋卡片同步', () async {
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final bean = await beanRepo.createBeanWithFirstBag(
        beanDraft(),
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-12'),
      );
      await beanRepo.addBagToBean(bean.id, bagDraft(purchaseDate: '2026-11-28'));
      await planRepo.savePlan(beanId: bean.id, draft: planDraft(filterId: filter.id));

      expect(bean.isFavorite, isFalse);
      final beforeBean = (await beanRepo.findValidById(bean.id))!;
      final beforeBags = {
        for (final b in await bagRepo.listValidByBean(bean.id)) b.id: b.updatedAt,
      };
      final beforePlan = (await beanRepo.detail(bean.id))!.plans.first.plan;
      final rawBefore = await db.db.query('beans', where: 'id = ?', whereArgs: [bean.id]);
      expect(rawBefore.single['is_favorite'], 0);

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await beanRepo.setFavorite(bean.id, true);

      final afterBean = (await beanRepo.findValidById(bean.id))!;
      expect(afterBean.isFavorite, isTrue);
      expect(afterBean.updatedAt.isAfter(beforeBean.updatedAt), isTrue);
      expect(afterBean.name, beforeBean.name);
      expect(afterBean.repurchase, beforeBean.repurchase);
      expect(afterBean.origin, beforeBean.origin);
      final rawAfter = await db.db.query('beans', where: 'id = ?', whereArgs: [bean.id]);
      expect(rawAfter.single['is_favorite'], 1);

      // 只更新喜爱与 updated_at：购买袋、方案均不触碰
      final afterBags = await bagRepo.listValidByBean(bean.id);
      expect(afterBags.length, 2);
      for (final b in afterBags) {
        expect(b.updatedAt, beforeBags[b.id]);
      }
      final afterPlan = (await beanRepo.detail(bean.id))!.plans.first.plan;
      expect(afterPlan.updatedAt, beforePlan.updatedAt);

      // 同款两袋卡片都带出已喜爱；详情一致
      final cards = await bagRepo.listBagCards();
      expect(cards.length, 2);
      expect(cards.every((c) => c.bean.isFavorite), isTrue);
      final detail = (await beanRepo.detail(bean.id))!;
      expect(detail.bean.isFavorite, isTrue);

      // 再次切换回未喜爱
      await beanRepo.setFavorite(bean.id, false);
      expect((await beanRepo.findValidById(bean.id))!.isFavorite, isFalse);
      final rawReset = await db.db.query('beans', where: 'id = ?', whereArgs: [bean.id]);
      expect(rawReset.single['is_favorite'], 0);
      expect((await bagRepo.listBagCards()).every((c) => !c.bean.isFavorite), isTrue);
    });

    test('编辑豆款保留喜爱、软删除保留原值；仅有效豆款可切换', () async {
      final bean = await beanRepo.createBeanWithFirstBag(beanDraft(), bagDraft());
      await beanRepo.setFavorite(bean.id, true);

      final updated = await beanRepo.updateBean(
        bean.id,
        beanDraft(name: '花魁 8.1', flavor: '柑橘、红茶'),
      );
      expect(updated.isFavorite, isTrue);
      final reread = (await beanRepo.findValidById(bean.id))!;
      expect(reread.name, '花魁 8.1');
      expect(reread.isFavorite, isTrue);

      await beanRepo.deleteBean(bean.id);
      final tomb = await db.db.query('beans', where: 'id = ?', whereArgs: [bean.id]);
      expect(tomb.single['deleted_at'], isNotNull);
      expect(tomb.single['is_favorite'], 1);
      await expectLater(
        beanRepo.setFavorite(bean.id, false),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        beanRepo.setFavorite('missing-bean', true),
        throwsA(isA<ValidationException>()),
      );

      final fresh = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '新豆', roaster: '晨光烘焙'),
        bagDraft(),
      );
      expect(fresh.isFavorite, isFalse);
      expect((await beanRepo.findValidById(fresh.id))!.isFavorite, isFalse);
    });
  });

  group('冲煮方案', () {
    test('第一套自动当前常用、切换、删除接替与同名拦截', () async {
      final bean = await beanRepo.createBeanWithFirstBag(beanDraft(), bagDraft());
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final grinder = await equipmentRepo.create(
        type: EquipmentType.grinder,
        name: 'Comandante C40',
      );

      final p1 = await planRepo.savePlan(
        beanId: bean.id,
        draft: planDraft(filterId: filter.id, grinderId: grinder.id),
      );
      expect(p1.isCurrent, isTrue);

      await expectLater(
        planRepo.savePlan(beanId: bean.id, draft: planDraft(filterId: filter.id)),
        throwsA(isA<ValidationException>()),
      );

      final p2 = await planRepo.savePlan(
        beanId: bean.id,
        draft: planDraft(name: '平底高温快冲', filterId: filter.id, water: 225),
      );
      expect(p2.isCurrent, isFalse);

      final view = await planRepo.getPlanView(p2.id);
      expect(view!.filterName, 'Hario V60 02');
      expect(view.filterLabel, 'V60 · Hario V60 02');
      expect(view.plan.ratioText, '1:15');

      await planRepo.setCurrent(p2.id);
      var list = await planRepo.listPlansForBean(bean.id);
      expect(list.first.plan.id, p2.id);
      expect(list.first.plan.isCurrent, isTrue);
      final p1After = list.firstWhere((v) => v.plan.id == p1.id).plan;
      expect(p1After.isCurrent, isFalse);
      expect(p1After.updatedAt.isAfter(p1.updatedAt), isTrue);

      await planRepo.deletePlan(p2.id);
      list = await planRepo.listPlansForBean(bean.id);
      expect(list.length, 1);
      expect(list.first.plan.id, p1.id);
      expect(list.first.plan.isCurrent, isTrue);

      await planRepo.deletePlan(p1.id);
      expect(await planRepo.countValidForBean(bean.id), 0);
      final detail = await beanRepo.detail(bean.id);
      expect(detail!.planCount, 0);
    });
  });

  group('装备库', () {
    test('同名判重、引用计数与禁止删除', () async {
      final bean = await beanRepo.createBeanWithFirstBag(beanDraft(), bagDraft());
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      await expectLater(
        equipmentRepo.create(
          type: EquipmentType.filter,
          name: ' hario  v60  02 ',
          filterType: FilterType.flat,
        ),
        throwsA(isA<DuplicateEquipmentException>()),
      );

      // 滤杯与磨豆机可同名
      final grinder = await equipmentRepo.create(
        type: EquipmentType.grinder,
        name: 'Hario V60 02',
      );
      expect(grinder.id, isNot(filter.id));

      final plan = await planRepo.savePlan(
        beanId: bean.id,
        draft: planDraft(filterId: filter.id, grinderId: grinder.id),
      );
      expect(await equipmentRepo.usageCount(filter.id), 1);
      expect(await equipmentRepo.usageCount(grinder.id), 1);

      await expectLater(
        equipmentRepo.delete(filter.id),
        throwsA(isA<EquipmentInUseException>()),
      );
      expect((await equipmentRepo.findById(filter.id))!.deletedAt, isNull);

      await planRepo.deletePlan(plan.id);
      expect(await equipmentRepo.usageCount(filter.id), 0);
      await equipmentRepo.delete(filter.id);
      expect((await equipmentRepo.findById(filter.id))!.deletedAt, isNotNull);

      final counts = await equipmentRepo.validCountsByType();
      expect(counts, {'filter': 0, 'grinder': 1});
      final valid = await equipmentRepo.listValid(type: EquipmentType.grinder);
      expect(valid.single.name, 'Hario V60 02');
    });
  });

  group('豆仓查询', () {
    test('概览、排序、搜索与筛选', () async {
      final beanA = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '花魁 8.0', roaster: '某某烘焙', process: '日晒', level: RoastLevel.light, flavor: '柑橘、白桃、茉莉'),
        bagDraft(status: BagStatus.drinking, purchaseDate: '2026-12-05', channel: '淘宝'),
      );
      final a1 = (await bagRepo.listValidByBean(beanA.id)).first;
      final a2 = await beanRepo.addBagToBean(
        beanA.id,
        bagDraft(status: BagStatus.finished, purchaseDate: '2026-11-28', channel: '小程序'),
      );

      final beanB = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '肯尼亚 AA', roaster: '晨光烘焙', process: '水洗', level: RoastLevel.mediumLight, flavor: '乌梅、番茄'),
        bagDraft(status: BagStatus.unopened, purchaseDate: '2026-12-18', channel: '京东'),
      );
      final b1 = (await bagRepo.listValidByBean(beanB.id)).first;

      final beanC = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '耶加雪菲', roaster: '山野咖啡', process: '水洗', level: RoastLevel.mediumLight, flavor: '柠檬、茉莉'),
        bagDraft(status: BagStatus.unopened, purchaseDate: null, channel: '抖音'),
      );
      final c1 = (await bagRepo.listValidByBean(beanC.id)).first;

      final overview = await bagRepo.overview();
      expect(overview.bagCount, 4);
      expect(overview.beanCount, 3);
      expect(overview.drinkingCount, 1);
      expect(overview.unopenedCount, 2);
      expect(overview.finishedCount, 1);

      final all = await bagRepo.listBagCards();
      expect(all.map((c) => c.bag.id).toList(), [a1.id, b1.id, c1.id, a2.id]);
      expect(all.first.sameBeanBagCount, 2);
      expect(all.first.planSummary, '暂无冲煮方案');
      expect(all.first.bean.displayTitle, '花魁 8.0 · 某某烘焙');

      final byName = await bagRepo.listBagCards(keyword: '花魁');
      expect(byName.length, 2);
      final byChannel = await bagRepo.listBagCards(keyword: '京东');
      expect(byChannel.single.bag.id, b1.id);
      final byFlavor = await bagRepo.listBagCards(keyword: '茉莉');
      expect(byFlavor.map((c) => c.bag.id).toSet(), {a1.id, a2.id, c1.id});
      final byRoastLabel = await bagRepo.listBagCards(keyword: '中浅烘');
      expect(byRoastLabel.map((c) => c.bag.id).toSet(), {b1.id, c1.id});

      final byProcess = await bagRepo.listBagCards(processes: {'日晒'});
      expect(byProcess.map((c) => c.bag.id).toSet(), {a1.id, a2.id});
      final intersect = await bagRepo.listBagCards(
        processes: {'日晒', '水洗'},
        roasters: {'某某烘焙'},
      );
      expect(intersect.map((c) => c.bag.id).toSet(), {a1.id, a2.id});
      final empty = await bagRepo.listBagCards(
        processes: {'水洗'},
        roastLevels: {'light'},
      );
      expect(empty, isEmpty);
      final statusFiltered = await bagRepo.listBagCards(status: BagStatus.unopened);
      expect(statusFiltered.map((c) => c.bag.id).toSet(), {b1.id, c1.id});

      final options = await bagRepo.filterOptions();
      expect(options.processes.map((e) => e.value).toSet(), {'日晒', '水洗'});
      expect(options.roasters.map((e) => e.value).toSet(), {'某某烘焙', '晨光烘焙', '山野咖啡'});
      expect(options.origins.map((e) => e.value).toSet(), {'埃塞俄比亚 · 古吉 · 罕贝拉'});
    });

    test('是否回购筛选：单选项、组内并集、组间交集与三项全选', () async {
      final beanA = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 A', roaster: 'R1', process: '日晒', repurchase: Repurchase.yes),
        bagDraft(status: BagStatus.drinking, purchaseDate: '2026-12-05'),
      );
      final a1 = (await bagRepo.listValidByBean(beanA.id)).first;
      final a2 = await beanRepo.addBagToBean(
        beanA.id,
        bagDraft(status: BagStatus.finished, purchaseDate: '2026-11-28'),
      );
      final beanB = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 B', roaster: 'R2', process: '水洗', repurchase: Repurchase.no),
        bagDraft(status: BagStatus.unopened, purchaseDate: '2026-12-18'),
      );
      final b1 = (await bagRepo.listValidByBean(beanB.id)).first;
      final beanC = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 C', roaster: 'R3', process: '蜜处理', repurchase: null),
        bagDraft(status: BagStatus.unopened, purchaseDate: '2026-12-16'),
      );
      final c1 = (await bagRepo.listValidByBean(beanC.id)).first;

      final all = await bagRepo.listBagCards();
      expect(all.length, 4);

      Future<Set<String>> ids({Set<String> repurchases = const {}, BagStatus? status, Set<String> processes = const {}}) async {
        final list = await bagRepo.listBagCards(
          repurchases: repurchases,
          status: status,
          processes: processes,
        );
        return list.map((c) => c.bag.id).toSet();
      }

      expect(await ids(repurchases: {RepurchaseFilterOption.yes}), {a1.id, a2.id});
      expect(await ids(repurchases: {RepurchaseFilterOption.no}), {b1.id});
      expect(await ids(repurchases: {RepurchaseFilterOption.unmarked}), {c1.id});
      expect(
        await ids(repurchases: {RepurchaseFilterOption.yes, RepurchaseFilterOption.no}),
        {a1.id, a2.id, b1.id},
      );
      expect(
        await ids(repurchases: {RepurchaseFilterOption.yes, RepurchaseFilterOption.unmarked}),
        {a1.id, a2.id, c1.id},
      );
      // 组间 AND：是否回购 + 状态 / 处理法
      expect(
        await ids(
          repurchases: {RepurchaseFilterOption.yes, RepurchaseFilterOption.unmarked},
          status: BagStatus.drinking,
        ),
        {a1.id},
      );
      expect(
        await ids(
          repurchases: {RepurchaseFilterOption.yes, RepurchaseFilterOption.unmarked},
          processes: {'日晒'},
        ),
        {a1.id, a2.id},
      );
      // 三项全选等价于不限
      expect(
        await ids(repurchases: RepurchaseFilterOption.values.toSet()),
        all.map((c) => c.bag.id).toSet(),
      );

      // 概览统计不受筛选影响
      final overview = await bagRepo.overview();
      expect(overview.bagCount, 4);
      expect(overview.beanCount, 3);
    });
  });

  group('购买统计', () {
    test('按购买日期归集、未填与已删除不计入、分布与百分比', () async {
      // R1 两袋（浅烘 + 中烘），R2~R6 各一袋
      final r1a = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 A', roaster: 'R1', level: RoastLevel.light),
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-01'),
      );
      await beanRepo.addBagToBean(
        r1a.id,
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-02', status: BagStatus.drinking),
      );
      final r2 = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 B', roaster: 'R2', level: RoastLevel.light),
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-03'),
      );
      final r3 = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 C', roaster: 'R3', level: RoastLevel.light),
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-04'),
      );
      final r4 = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 D', roaster: 'R4', level: RoastLevel.light),
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-05'),
      );
      final r5 = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 E', roaster: 'R5', level: RoastLevel.medium),
        bagDraft(price: 20000, weight: 200, purchaseDate: '2026-12-06'),
      );
      final r6 = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 F', roaster: 'R6', level: RoastLevel.medium),
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-07'),
      );
      // 未填购买日期
      await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 G', roaster: 'R7'),
        bagDraft(price: 10000, weight: 200, purchaseDate: null),
      );
      // 上月
      await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 H', roaster: 'R8'),
        bagDraft(price: 5000, weight: 100, purchaseDate: '2026-11-30'),
      );
      // 本月但已删除
      final deletedBean = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '豆 I', roaster: 'R9'),
        bagDraft(price: 10000, weight: 200, purchaseDate: '2026-12-15'),
      );
      final deletedBag = (await bagRepo.listValidByBean(deletedBean.id)).first;
      await bagRepo.deleteBag(deletedBag.id);

      final dec = await statsRepo.monthly(DateTime(2026, 12, 1));
      expect(dec.bagCount, 7);
      expect(dec.totalCents, 80000);
      expect(dec.totalGrams, 1400);
      // 月报占比按花费（与年报表一致），不再按袋数
      expect(dec.roasters.length, 6);
      expect(dec.roasters.map((r) => r.name).toList(), ['R1', 'R5', 'R2', 'R3', 'R4', 'R6']);
      expect(dec.roasters.map((r) => r.cents).toList(), [20000, 20000, 10000, 10000, 10000, 10000]);
      expect(dec.roasters.map((r) => r.count).toList(), [2, 1, 1, 1, 1, 1]);
      expect(dec.roasters.map((r) => r.percent).toList(), [25, 25, 13, 13, 12, 12]);
      expect(dec.roasters.first.name, 'R1');
      expect(dec.roasters.any((r) => r.name == '其他'), isFalse);
      expect(dec.roasters.fold<int>(0, (s, r) => s + r.percent), 100);

      expect(dec.processes.single.name, '日晒');
      expect(dec.processes.single.cents, 80000);
      expect(dec.processes.single.count, 7);
      expect(dec.processes.single.percent, 100);

      expect(dec.roastLevels.map((r) => r.name).toList(), ['浅烘', '中烘']);
      expect(dec.roastLevels.map((r) => r.cents).toList(), [50000, 30000]);
      expect(dec.roastLevels.map((r) => r.count).toList(), [5, 2]);
      // 按花费：50000÷80000=62.5%、30000÷80000=37.5%，最大余数法取整为 63%/37%
      expect(dec.roastLevels.map((r) => r.percent).toList(), [63, 37]);

      final nov = await statsRepo.monthly(DateTime(2026, 11, 1));
      expect(nov.bagCount, 1);
      expect(nov.totalCents, 5000);
      expect(nov.totalGrams, 100);

      final emptyMonth = await statsRepo.monthly(DateTime(2026, 10, 1));
      expect(emptyMonth.isEmpty, isTrue);
      expect(emptyMonth.roasters, isEmpty);
      expect(emptyMonth.processes, isEmpty);
      expect(emptyMonth.roastLevels, isEmpty);
      // 避免未使用变量告警
      expect([r2.id, r3.id, r4.id, r5.id, r6.id].length, 5);
    });

    test('年报表：汇总、月度折线、三张花费占比、零花费兜底与最早年份', () async {
      // 2025 年 1 袋，用于最早年份判断
      await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '旧豆', roaster: '某某烘焙', process: '日晒', level: RoastLevel.light),
        bagDraft(price: 5000, weight: 100, purchaseDate: '2025-06-01'),
      );

      // 2026 年 5 袋（PRD FR-08 验收算例）
      final beanA = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '花魁', roaster: '某某烘焙', process: '日晒', level: RoastLevel.light),
        bagDraft(price: 9900, weight: 227, purchaseDate: '2026-01-15'),
      );
      await beanRepo.addBagToBean(
        beanA.id,
        bagDraft(price: 11800, weight: 200, purchaseDate: '2026-12-10'),
      );
      await beanRepo.addBagToBean(
        beanA.id,
        bagDraft(price: 12800, weight: 200, purchaseDate: '2026-12-12'),
      );
      await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '耶加雪菲', roaster: '某某烘焙', process: '水洗', level: RoastLevel.medium),
        bagDraft(price: 10800, weight: 200, purchaseDate: '2026-03-05'),
      );
      await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '肯尼亚', roaster: '山野咖啡', process: '水洗', level: RoastLevel.light),
        bagDraft(price: 8800, weight: 200, purchaseDate: '2026-07-08'),
      );

      final y2026 = await statsRepo.annual(2026);
      expect(y2026.bagCount, 5);
      expect(y2026.totalCents, 54100);
      expect(y2026.totalGrams, 1027);
      expect(y2026.monthlyCents, [9900, 0, 10800, 0, 0, 0, 8800, 0, 0, 0, 0, 24600]);
      expect(y2026.peakMonthIndex, 11);

      expect(y2026.roasters.map((r) => r.name).toList(), ['某某烘焙', '山野咖啡']);
      expect(y2026.roasters.map((r) => r.cents).toList(), [45300, 8800]);
      expect(y2026.roasters.map((r) => r.percent).toList(), [84, 16]);
      expect(y2026.processes.map((r) => r.name).toList(), ['日晒', '水洗']);
      expect(y2026.processes.map((r) => r.cents).toList(), [34500, 19600]);
      expect(y2026.processes.map((r) => r.percent).toList(), [64, 36]);
      expect(y2026.roastLevels.map((r) => r.name).toList(), ['浅烘', '中烘']);
      expect(y2026.roastLevels.map((r) => r.cents).toList(), [43300, 10800]);
      expect(y2026.roastLevels.map((r) => r.percent).toList(), [80, 20]);

      final y2025 = await statsRepo.annual(2025);
      expect(y2025.bagCount, 1);
      expect(y2025.monthlyCents[5], 5000);
      expect(y2025.peakMonthIndex, 5);

      expect(await statsRepo.earliestPurchaseYear(), 2025);

      final y2024 = await statsRepo.annual(2024);
      expect(y2024.isEmpty, isTrue);
      expect(y2024.totalCents, 0);
      expect(y2024.monthlyCents.every((c) => c == 0), isTrue);
      expect(y2024.peakMonthIndex, -1);
      expect(y2024.roasters, isEmpty);
      expect(y2024.roastLevels, isEmpty);
    });
  });

  group('导出与导入', () {
    Future<ExportResult> seedAndExport() async {
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final grinder = await equipmentRepo.create(
        type: EquipmentType.grinder,
        name: 'Comandante C40',
      );
      final bean = await beanRepo.createBeanWithFirstBag(
        beanDraft(),
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-12', notes: '香气很足'),
      );
      await planRepo.savePlan(
        beanId: bean.id,
        draft: planDraft(filterId: filter.id, grinderId: grinder.id),
      );
      final tombBean = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '已删除豆', roaster: '某某烘焙'),
        bagDraft(),
      );
      final tombBag = (await bagRepo.listValidByBean(tombBean.id)).first;
      await bagRepo.deleteBag(tombBag.id);
      final bagId = await drinkingBagId(bean.id);
      await drinkLogRepo.addLog(
        beanId: bean.id,
        bagId: bagId,
        drunkDate: '2026-11-15',
        grams: 15,
      );
      await drinkLogRepo.addLog(
        beanId: bean.id,
        bagId: bagId,
        drunkDate: '2026-12-19',
        grams: 18,
      );
      final tombLog = await drinkLogRepo.addLog(
        beanId: bean.id,
        bagId: bagId,
        drunkDate: '2026-12-18',
        grams: 12,
      );
      await drinkLogRepo.softDelete(tombLog.id);
      return exportService.buildBackup(
        appVersion: '1.0.0',
        device: const {'platform': 'android', 'model': 'Pixel', 'osVersion': '16'},
        now: DateTime.utc(2026, 12, 19, 4, 5, 6),
      );
    }

    test('导出文档结构、校验和与软删除标记', () async {
      final result = await seedAndExport();
      expect(result.fileName, matches(RegExp(r'^moyushuang-backup-\d{8}-\d{6}\.json$')));
      expect(result.bytes.first, isNot(0xEF)); // 无 BOM
      final doc = jsonDecode(result.jsonText) as Map<String, dynamic>;
      expect(doc.keys.toList(), [
        'format',
        'schemaVersion',
        'appVersion',
        'exportedAt',
        'device',
        'data',
        'checksum',
      ]);
      expect(doc['format'], 'moyushuang-backup');
      expect(doc['schemaVersion'], 5);
      expect(doc['appVersion'], '1.0.0');
      expect(doc['exportedAt'], isA<String>());
      expect((doc['device'] as Map)['platform'], 'android');
      final data = doc['data'] as Map<String, dynamic>;
      expect((data['equipment'] as List).length, 2);
      expect((data['beans'] as List).length, 2);
      expect((data['bags'] as List).length, 2);
      expect((data['brewPlans'] as List).length, 1);
      expect(data.keys.toList(), ['equipment', 'beans', 'bags', 'brewPlans', 'drinkLogs']);
      expect((data['drinkLogs'] as List).length, 3);
      expect(doc['checksum'], checksumOf(data));
      final logs = (data['drinkLogs'] as List).cast<Map<String, dynamic>>();
      expect(logs.where((l) => l['deletedAt'] != null).length, 1);
      final validLog = logs.firstWhere((l) => l['drunkDate'] == '2026-12-19');
      expect(validLog['grams'], 18);
      expect(validLog['beanId'], isNotEmpty);
      expect(validLog['bagId'], isA<String>());
      expect(logs.every((l) => l.containsKey('bagId')), isTrue);
      final beans = (data['beans'] as List).cast<Map<String, dynamic>>();
      expect(beans.where((b) => b['deletedAt'] != null).length, 1);
      final validBean = beans.firstWhere((b) => b['deletedAt'] == null);
      expect(validBean['origin'], '埃塞俄比亚 · 古吉 · 罕贝拉');
      expect(validBean['estate'], '罕贝拉合作社');
      expect(validBean['altitude'], '2000–2300m');
      expect(validBean['station'], '罕贝拉处理站');
      expect(validBean['isFavorite'], isFalse);
      expect(beans.every((b) => b['isFavorite'] is bool), isTrue);
      final bags = (data['bags'] as List).cast<Map<String, dynamic>>();
      expect(bags.where((b) => b['deletedAt'] != null).length, 1);
      final plans = (data['brewPlans'] as List).cast<Map<String, dynamic>>();
      expect(plans.single['doseGrams'], 15);
      expect(plans.single['isCurrent'], true);
    });

    test('导入到空库、再次导入幂等、主题保持不变', () async {
      final exported = await seedAndExport();
      final db2 = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        singleInstance: false,
      );
      try {
        final settings2 = SettingsRepository(db2);
        await settings2.setThemeMode(ThemeMode.dark);
        final service2 = BackupImportService(db2);

        final preview = await service2.previewFromBytes(
          exported.bytes,
          fileName: exported.fileName,
        );
        expect(preview.result.equipmentCounters.added, 2);
        expect(preview.result.beanCounters.added, 1);
        expect(preview.result.beanCounters.skipped, 1);
        expect(preview.result.bagCounters.added, 1);
        expect(preview.result.bagCounters.skipped, 1);
        expect(preview.result.planCounters.added, 1);
        expect(preview.result.drinkLogCounters.added, 2);
        expect(preview.result.drinkLogCounters.skipped, 1);
        expect(preview.schemaVersion, 5);
        expect(preview.result.finalDrinkLogCount, 2);
        expect(preview.result.invalidTotal, 0);
        expect(preview.result.noChanges, isFalse);

        await service2.applyMerge(preview.local, preview.result);

        final snapshot = await BackupExportService(db2).loadAll();
        expect(snapshot.equipment.length, 2);
        expect(snapshot.beans.length, 2);
        expect(snapshot.bags.length, 2);
        expect(snapshot.brewPlans.length, 1);
        expect(snapshot.drinkLogs.length, 3);
        final validLogs = snapshot.drinkLogs.values.where((l) => l.deletedAt == null).toList();
        expect(validLogs.length, 2);
        expect(validLogs.map((l) => l.drunkDate).toSet(), {'2026-11-15', '2026-12-19'});
        expect(validLogs.firstWhere((l) => l.drunkDate == '2026-12-19').grams, 18);
        expect((await BackupExportService(db2).summary()).drinkLogCount, 2);
        expect(snapshot.beans.values.where((b) => b.deletedAt == null).length, 1);
        final importedBean = snapshot.beans.values.firstWhere((b) => b.deletedAt == null);
        expect(importedBean.estate, '罕贝拉合作社');
        expect(importedBean.altitude, '2000–2300m');
        expect(importedBean.station, '罕贝拉处理站');
        expect(snapshot.bags.values.where((b) => b.deletedAt == null).length, 1);
        expect(snapshot.brewPlans.values.single.isCurrent, isTrue);

        // 主题不受导入影响
        expect(await settings2.getThemeMode(), ThemeMode.dark);

        final second = await service2.previewFromBytes(
          exported.bytes,
          fileName: exported.fileName,
        );
        expect(second.result.noChanges, isTrue);
        expect(second.result.added, 0);
        expect(second.result.updated, 0);
        expect(second.result.deleted, 0);
        expect(second.result.skipped, 0);
      } finally {
        await db2.close();
      }
    });

    test('校验失败：JSON、格式、版本、结构、校验和、文件过大', () async {
      final exported = await seedAndExport();
      final base = jsonDecode(exported.jsonText) as Map<String, dynamic>;

      Future<void> expectMessage(Uint8List bytes, String message) async {
        try {
          await importService.previewFromBytes(bytes);
          fail('应抛出 ImportValidationException：$message');
        } on ImportValidationException catch (e) {
          expect(e.message, message);
        }
      }

      Future<Uint8List> encode(Map<String, dynamic> doc) async =>
          Uint8List.fromList(utf8.encode(jsonEncode(doc)));

      await expectMessage(
        Uint8List.fromList(utf8.encode('{not json')),
        '文件不是有效的 JSON，无法导入',
      );

      final badFormat = Map<String, dynamic>.from(base)..['format'] = 'other';
      await expectMessage(await encode(badFormat), '这不是磨遇爽的备份文件');

      final tooNew = Map<String, dynamic>.from(base)..['schemaVersion'] = 6;
      await expectMessage(await encode(tooNew), '备份来自更高版本，请升级磨遇爽后重试');

      final tooOld = Map<String, dynamic>.from(base)..['schemaVersion'] = 1;
      await expectMessage(await encode(tooOld), '备份版本过旧或不受支持');

      final brokenData = Map<String, dynamic>.from(base);
      final dataCopy = Map<String, dynamic>.from(base['data'] as Map);
      dataCopy.remove('bags');
      brokenData['data'] = dataCopy;
      await expectMessage(await encode(brokenData), '备份数据结构不完整，无法导入');

      final missingLogs = Map<String, dynamic>.from(base);
      final dataNoLogs = Map<String, dynamic>.from(base['data'] as Map)..remove('drinkLogs');
      missingLogs['data'] = dataNoLogs;
      missingLogs['checksum'] = checksumOf(dataNoLogs);
      await expectMessage(await encode(missingLogs), '备份数据结构不完整，无法导入');

      final badLogsType = Map<String, dynamic>.from(base);
      final dataBadLogs = Map<String, dynamic>.from(base['data'] as Map)..['drinkLogs'] = {};
      badLogsType['data'] = dataBadLogs;
      badLogsType['checksum'] = checksumOf(dataBadLogs);
      await expectMessage(await encode(badLogsType), '备份数据结构不完整，无法导入');

      final badChecksum = Map<String, dynamic>.from(base)
        ..['checksum'] = 'sha256:${'0' * 64}';
      await expectMessage(await encode(badChecksum), '备份文件可能已损坏或被修改，校验未通过');

      await expectMessage(
        Uint8List(maxImportFileBytes + 1),
        '备份文件过大，无法导入',
      );
    });

    test('旧备份缺少庄园/海拔/处理站字段仍可导入，新字段按 null 处理', () async {
      final exported = await seedAndExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(doc['data'] as Map);
      final beans = (data['beans'] as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        m.remove('estate');
        m.remove('altitude');
        m.remove('station');
        return m;
      }).toList();
      data['beans'] = beans;
      doc['data'] = data;
      doc['checksum'] = checksumOf(data);
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));

      final db2 = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        singleInstance: false,
      );
      try {
        final service2 = BackupImportService(db2);
        final preview = await service2.previewFromBytes(bytes);
        expect(preview.result.invalidTotal, 0);
        expect(preview.result.beanCounters.added, 1);
        await service2.applyMerge(preview.local, preview.result);
        final imported = await BeanRepository(db2).findValidById(
          beans.firstWhere((b) => b['deletedAt'] == null)['id'] as String,
        );
        expect(imported, isNotNull);
        expect(imported!.estate, isNull);
        expect(imported.altitude, isNull);
        expect(imported.station, isNull);
      } finally {
        await db2.close();
      }
    });

    test('非法记录跳过并计数，校验和正确时其余记录正常导入', () async {
      final exported = await seedAndExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(doc['data'] as Map);
      final beans = List<dynamic>.from(data['beans'] as List);
      beans.add({'id': 'bad-bean'}); // 缺少必填字段
      data['beans'] = beans;
      doc['data'] = data;
      doc['checksum'] = checksumOf(data);
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));

      final db2 = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        singleInstance: false,
      );
      try {
        final service2 = BackupImportService(db2);
        final preview = await service2.previewFromBytes(bytes);
        expect(preview.result.invalidTotal, 1);
        expect(preview.result.beanCounters.skipped, 2); // 1 非法 + 1 墓碑
        expect(preview.result.beanCounters.added, 1);
        expect(preview.result.noChanges, isFalse);

        await service2.applyMerge(preview.local, preview.result);
        final summary = await BackupExportService(db2).summary();
        expect(summary.equipmentCount, 2);
        expect(summary.beanCount, 1);
        expect(summary.bagCount, 1);
        expect(summary.planCount, 1);
        expect(summary.drinkLogCount, 2);
      } finally {
        await db2.close();
      }
    });
  });

  group('饮用记录', () {
    Future<String> seedDrinkingBean({
      String name = '花魁 8.0',
      String roaster = '某某烘焙',
      String openedDate = '2026-12-12',
    }) async {
      final bean = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: name, roaster: roaster),
        bagDraft(status: BagStatus.drinking, openedDate: openedDate),
      );
      return bean.id;
    }

    test('新增校验：克数范围、日期与豆款在喝状态', () async {
      final beanId = await seedDrinkingBean();
      final bagId = await drinkingBagId(beanId);
      final nonDrinking = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '未开封豆'),
        bagDraft(),
      );

      Future<void> expectErr(Future<DrinkLog> Function() run, String message) async {
        try {
          await run();
          fail('应抛出 ValidationException：$message');
        } on ValidationException catch (e) {
          expect(e.message, message);
        }
      }

      await expectErr(
        () => drinkLogRepo.addLog(
          beanId: beanId,
          bagId: bagId,
          drunkDate: '2026-12-19',
          grams: 0,
        ),
        '克数需为 1–500 的整数',
      );
      await expectErr(
        () => drinkLogRepo.addLog(
          beanId: beanId,
          bagId: bagId,
          drunkDate: '2026-12-19',
          grams: 501,
        ),
        '克数需为 1–500 的整数',
      );
      final tomorrow = ymd(DateTime.now().add(const Duration(days: 1)));
      await expectErr(
        () => drinkLogRepo.addLog(
          beanId: beanId,
          bagId: bagId,
          drunkDate: tomorrow,
          grams: 15,
        ),
        '日期不能晚于今天',
      );
      await expectErr(
        () => drinkLogRepo.addLog(
          beanId: beanId,
          bagId: bagId,
          drunkDate: '2026-02-30',
          grams: 15,
        ),
        '请选择日期',
      );
      await expectErr(
        () => drinkLogRepo.addLog(
          beanId: nonDrinking.id,
          bagId: null,
          drunkDate: '2026-12-19',
          grams: 15,
        ),
        '该豆款已不在喝，请重新选择',
      );
      expect(await drinkLogRepo.findValidById('missing'), isNull);
      expect(await db.db.query('drink_logs'), isEmpty);
    });

    test('同日同豆可多条记录，编辑、软删除与不存在拦截', () async {
      final beanId = await seedDrinkingBean();
      final bagId = await drinkingBagId(beanId);
      final l1 = await drinkLogRepo.addLog(
        beanId: beanId,
        bagId: bagId,
        drunkDate: '2026-12-19',
        grams: 15,
      );
      final l2 = await drinkLogRepo.addLog(
        beanId: beanId,
        bagId: bagId,
        drunkDate: '2026-12-19',
        grams: 18,
      );
      expect(l1.id, isNot(l2.id));

      final found = await drinkLogRepo.findValidById(l1.id);
      expect(found, isNotNull);
      expect(found!.grams, 15);
      expect(found.drunkDate, '2026-12-19');
      expect(found.beanId, beanId);
      expect(found.isDeleted, isFalse);

      final updated = await drinkLogRepo.updateLog(
        l1.id,
        beanId: beanId,
        bagId: bagId,
        drunkDate: '2026-12-18',
        grams: 20,
      );
      expect(updated.grams, 20);
      expect(updated.drunkDate, '2026-12-18');
      expect(utcIso(updated.createdAt), utcIso(l1.createdAt)); // 库内毫秒精度
      expect((await drinkLogRepo.findValidById(l1.id))!.grams, 20);

      try {
        await drinkLogRepo.updateLog(
          'missing',
          beanId: beanId,
          bagId: bagId,
          drunkDate: '2026-12-18',
          grams: 20,
        );
        fail('应抛出 ValidationException');
      } on ValidationException catch (e) {
        expect(e.message, '记录不存在');
      }

      await drinkLogRepo.softDelete(l1.id);
      expect(await drinkLogRepo.findValidById(l1.id), isNull);
      try {
        await drinkLogRepo.softDelete(l1.id);
        fail('应抛出 ValidationException');
      } on ValidationException catch (e) {
        expect(e.message, '记录不存在');
      }
      try {
        await drinkLogRepo.updateLog(
          l1.id,
          beanId: beanId,
          bagId: bagId,
          drunkDate: '2026-12-18',
          grams: 20,
        );
        fail('应抛出 ValidationException');
      } on ValidationException catch (e) {
        expect(e.message, '记录不存在');
      }
      final raw = await db.db.query('drink_logs', where: 'id = ?', whereArgs: [l1.id]);
      expect(raw.single['deleted_at'], isNotNull);
      expect((await drinkLogRepo.findValidById(l2.id))!.grams, 18);
    });

    test('原豆款不在喝时仍可改克数与日期，改选非在喝豆款被拒绝', () async {
      final beanId = await seedDrinkingBean();
      final other = await seedDrinkingBean(name: '耶加雪菲');
      final otherBagId = await drinkingBagId(other);
      final nonDrinking = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '未开封豆'),
        bagDraft(),
      );
      final bagId = await drinkingBagId(beanId);
      final log = await drinkLogRepo.addLog(
        beanId: beanId,
        bagId: bagId,
        drunkDate: '2026-12-19',
        grams: 15,
      );

      // 追加一袋未开封，删除在喝袋后豆款仍有效但不再在喝
      await beanRepo.addBagToBean(beanId, bagDraft());
      final bags = await bagRepo.listValidByBean(beanId);
      final drinkingBag = bags.firstWhere((b) => b.status == BagStatus.drinking);
      await bagRepo.deleteBag(drinkingBag.id);
      expect(await beanRepo.findValidById(beanId), isNotNull);
      expect(await drinkLogRepo.isDrinkingBean(beanId), isFalse);

      final kept = await drinkLogRepo.updateLog(
        log.id,
        beanId: beanId,
        bagId: bagId,
        drunkDate: '2026-12-18',
        grams: 22,
      );
      expect(kept.grams, 22);
      expect(kept.beanId, beanId);

      try {
        await drinkLogRepo.updateLog(
          log.id,
          beanId: nonDrinking.id,
          bagId: otherBagId,
          drunkDate: '2026-12-18',
          grams: 22,
        );
        fail('应抛出 ValidationException');
      } on ValidationException catch (e) {
        expect(e.message, '该豆款已不在喝，请重新选择');
      }

      final switched = await drinkLogRepo.updateLog(
        log.id,
        beanId: other,
        bagId: otherBagId,
        drunkDate: '2026-12-18',
        grams: 22,
      );
      expect(switched.beanId, other);
      expect(switched.bagId, otherBagId);
    });

    test('按月聚合：排序、小计、软删除与跨月过滤、豆款移除标记', () async {
      final now = DateTime.now();
      final prev = DateTime(now.year, now.month - 1, 1);
      final prevPrev = DateTime(now.year, now.month - 2, 1);
      String d(DateTime m, int day) => ymd(DateTime(m.year, m.month, day));

      final beanA = await seedDrinkingBean(name: '花魁 8.0', roaster: '某某烘焙');
      final beanB = await seedDrinkingBean(name: '耶加雪菲', roaster: '山野咖啡');
      final bagA = await drinkingBagId(beanA);
      final bagB = await drinkingBagId(beanB);

      await drinkLogRepo.addLog(beanId: beanA, bagId: bagA, drunkDate: d(prev, 5), grams: 12);
      await drinkLogRepo.addLog(beanId: beanA, bagId: bagA, drunkDate: d(prev, 20), grams: 15);
      await Future<void>.delayed(const Duration(milliseconds: 3));
      await drinkLogRepo.addLog(beanId: beanB, bagId: bagB, drunkDate: d(prev, 20), grams: 18);
      final deleted =
          await drinkLogRepo.addLog(beanId: beanA, bagId: bagA, drunkDate: d(prev, 25), grams: 20);
      await drinkLogRepo.softDelete(deleted.id);
      await drinkLogRepo.addLog(beanId: beanA, bagId: bagA, drunkDate: d(prevPrev, 28), grams: 30);

      final month = await drinkLogRepo.monthLogs(prev);
      expect(month.month, prev);
      expect(month.recordCount, 3);
      expect(month.dayCount, 2);
      expect(month.totalGrams, 45);
      expect(month.beanCount, 2);
      expect(month.isEmpty, isFalse);
      expect(month.lastRecordedDay, 20);
      expect(month.byDate.keys.toList(), [d(prev, 5), d(prev, 20)]);

      final day20 = month.logsOf(d(prev, 20));
      expect(day20.map((v) => v.log.grams).toList(), [15, 18]);
      expect(day20[0].beanName, '花魁 8.0');
      expect(day20[0].subtitle, '某某烘焙 · 埃塞俄比亚 · 古吉 · 罕贝拉');
      expect(day20[0].beanRemoved, isFalse);
      expect(day20[1].beanName, '耶加雪菲');
      expect(day20[1].subtitle, '山野咖啡 · 埃塞俄比亚 · 古吉 · 罕贝拉');

      final empty = await drinkLogRepo.monthLogs(DateTime(now.year - 3, 1, 1));
      expect(empty.isEmpty, isTrue);
      expect(empty.lastRecordedDay, 1);
      expect(empty.logsOf('2020-01-01'), isEmpty);

      // 豆款被移除后，记录仍可读并标记「已移除」
      await beanRepo.deleteBean(beanB);
      final afterRemove = await drinkLogRepo.monthLogs(prev);
      final removed = afterRemove
          .logsOf(d(prev, 20))
          .firstWhere((v) => v.log.beanId == beanB);
      expect(removed.beanRemoved, isTrue);
      expect(removed.beanName, '耶加雪菲');
      expect(afterRemove.recordCount, 3);
    });

    test('在喝豆款列表：排序、在喝袋数、粉量带出与排除规则', () async {
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final beanA = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '花魁 8.0'),
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-12'),
      );
      await beanRepo.addBagToBean(
        beanA.id,
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-15'),
      );
      await beanRepo.addBagToBean(beanA.id, bagDraft(status: BagStatus.finished));
      await planRepo.savePlan(
        beanId: beanA.id,
        draft: planDraft(filterId: filter.id, doseTenths: 155),
      );
      final beanB = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '耶加雪菲', roaster: '山野咖啡'),
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-18'),
      );
      final beanC = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '未开封豆'),
        bagDraft(),
      );
      final beanD = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '已删豆'),
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-19'),
      );
      await beanRepo.deleteBean(beanD.id);

      final list = await drinkLogRepo.listDrinkingBeans();
      expect(list.map((b) => b.beanId).toList(), [beanB.id, beanA.id]);
      expect(list[0].drinkingBagCount, 1);
      expect(list[0].currentDoseTenths, isNull);
      expect(list[0].currentPlanName, isNull);
      expect(list[0].suggestedGrams, isNull);
      expect(list[1].drinkingBagCount, 2);
      expect(list[1].currentDoseTenths, 155);
      expect(list[1].currentPlanName, '日常手冲');
      expect(list[1].suggestedGrams, 16);

      expect(await drinkLogRepo.isDrinkingBean(beanA.id), isTrue);
      expect(await drinkLogRepo.isDrinkingBean(beanC.id), isFalse);
      expect(await drinkLogRepo.isDrinkingBean(beanD.id), isFalse);
      expect(await drinkLogRepo.isDrinkingBean('missing'), isFalse);
    });

    test('最早饮用年份：忽略软删除记录，无记录返回 null', () async {
      final beanId = await seedDrinkingBean();
      final bagId = await drinkingBagId(beanId);
      expect(await drinkLogRepo.earliestDrinkYear(), isNull);
      final old =
          await drinkLogRepo.addLog(beanId: beanId, bagId: bagId, drunkDate: '2025-03-08', grams: 15);
      await drinkLogRepo.addLog(beanId: beanId, bagId: bagId, drunkDate: '2026-01-02', grams: 15);
      expect(await drinkLogRepo.earliestDrinkYear(), 2025);
      await drinkLogRepo.softDelete(old.id);
      expect(await drinkLogRepo.earliestDrinkYear(), 2026);
    });

    test('数据库 CHECK 约束拒绝越界克数', () async {
      final beanId = await seedDrinkingBean();
      Future<void> insertRaw(String id, int grams) => db.db.insert('drink_logs', {
            'id': id,
            'bean_id': beanId,
            'drunk_date': '2026-12-19',
            'grams': grams,
            'created_at': '2026-12-19T00:00:00.000Z',
            'updated_at': '2026-12-19T00:00:00.000Z',
          });
      await expectLater(insertRaw('raw-0', 0), throwsA(isA<DatabaseException>()));
      await expectLater(insertRaw('raw-501', 501), throwsA(isA<DatabaseException>()));
      await insertRaw('raw-500', 500);
      expect(await drinkLogRepo.findValidById('raw-500'), isNotNull);
    });
  });

  group('日历最早可回看年份', () {
    Future<int> calendarEarliestYear(ProviderContainer container) async {
      // 与 calendarEarliestYearProvider 相同的计算规则
      final repo = container.read(drinkLogRepositoryProvider);
      final logYear = await repo.earliestDrinkYear();
      final purchaseYear = await container.read(statsRepositoryProvider).earliestPurchaseYear();
      var minYear = DateTime.now().year;
      if (logYear != null && logYear < minYear) minYear = logYear;
      if (purchaseYear != null && purchaseYear < minYear) minYear = purchaseYear;
      return minYear;
    }

    Future<int> yearFor(AppDatabase d) async {
      final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(d)]);
      addTearDown(container.dispose);
      return calendarEarliestYear(container);
    }

    test('仅饮用记录、仅购买袋、两者取小、均无为当前年', () async {
      expect(await yearFor(db), DateTime.now().year);

      // 仅购买袋（2024-05-01），无饮用记录
      final purchased = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '旧购买豆'),
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-12', purchaseDate: '2024-05-01'),
      );
      expect(await yearFor(db), 2024);

      // 早于购买年份的饮用记录（2023-03-08），且已删除的记录不计
      final purchasedBagId = await drinkingBagId(purchased.id);
      final early = await drinkLogRepo.addLog(
        beanId: purchased.id,
        bagId: purchasedBagId,
        drunkDate: '2023-03-08',
        grams: 15,
      );
      expect(await yearFor(db), 2023);
      await drinkLogRepo.softDelete(early.id);

      // 仅更晚的饮用记录（2025）时取两者较小值 2024
      await drinkLogRepo.addLog(
        beanId: purchased.id,
        bagId: purchasedBagId,
        drunkDate: '2025-06-01',
        grams: 15,
      );
      expect(await yearFor(db), 2024);

      // 饮用记录更早（2022）且未删除时取 2022
      await drinkLogRepo.addLog(
        beanId: purchased.id,
        bagId: purchasedBagId,
        drunkDate: '2022-01-10',
        grams: 15,
      );
      expect(await yearFor(db), 2022);
    });
  });

  group('备份 v5 兼容与迁移', () {
    Future<ExportResult> buildSampleExport() async {
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final bean = await beanRepo.createBeanWithFirstBag(
        beanDraft(),
        bagDraft(status: BagStatus.drinking, openedDate: '2026-12-12'),
      );
      await planRepo.savePlan(beanId: bean.id, draft: planDraft(filterId: filter.id));
      final bagId = await drinkingBagId(bean.id);
      await drinkLogRepo.addLog(
        beanId: bean.id,
        bagId: bagId,
        drunkDate: '2026-11-15',
        grams: 15,
      );
      await drinkLogRepo.addLog(
        beanId: bean.id,
        bagId: bagId,
        drunkDate: '2026-12-19',
        grams: 18,
      );
      final tombLog = await drinkLogRepo.addLog(
        beanId: bean.id,
        bagId: bagId,
        drunkDate: '2026-12-18',
        grams: 12,
      );
      await drinkLogRepo.softDelete(tombLog.id);
      return exportService.buildBackup(
        appVersion: '1.2.0',
        device: const {'platform': 'android'},
        now: DateTime.utc(2026, 12, 22, 2, 5, 6),
      );
    }

    Future<AppDatabase> openFreshDb() => AppDatabase.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
          singleInstance: false,
        );

    test('v4 → v7 保留既有数据、新增 is_favorite / bag_id 列与 drink_logs 表并可写入', () async {
      final dir = await Directory.systemTemp.createTemp('moyushuang_mig46_');
      final path = p.join(dir.path, 'mig.db');
      try {
        final old = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 4,
            onCreate: (db, version) async {
              await db.execute('CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
              await db.execute('''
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
)''');
              // v4 的 beans DDL：尚无 is_favorite 列（不使用新的 beansTableDdl，确保覆盖 ALTER 迁移路径）
              await db.execute('''
CREATE TABLE beans (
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
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_at   TEXT
)''');
              await db.execute('CREATE INDEX idx_beans_updated_at ON beans(updated_at)');
              await db.execute('CREATE INDEX idx_beans_name_roaster ON beans(name, roaster)');
              await db.execute('''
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
)''');
              await db.execute('''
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
)''');

              await db.insert('app_meta', {'key': 'db_schema_version', 'value': '4'});
              await db.insert('app_meta', {'key': 'theme_mode', 'value': 'dark'});
              await db.insert('beans', {
                'id': 'bean-1',
                'name': '旧豆',
                'roaster': '某某烘焙',
                'variety': '原生种',
                'origin': '埃塞俄比亚',
                'estate': '旧庄园',
                'process': '日晒',
                'roast_level': 'light',
                'flavor_notes': '柑橘',
                'repurchase': 'yes',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
              await db.insert('bags', {
                'id': 'bag-1',
                'bean_id': 'bean-1',
                'weight_grams': 200,
                'price_cents': 10000,
                'roast_date': '2026-01-01',
                'status': 'drinking',
                'opened_date': '2026-01-02',
                'created_at': '2026-01-01T00:00:00.000Z',
                'updated_at': '2026-01-01T00:00:00.000Z',
              });
            },
          ),
        );
        await old.close();

        final migrated = await AppDatabase.open(
          path: path,
          factory: databaseFactoryFfi,
          singleInstance: false,
        );
        try {
          final meta = await migrated.db.query('app_meta', orderBy: 'key');
          expect(
            {for (final r in meta) r['key']: r['value']},
            {'db_schema_version': '7', 'theme_mode': 'dark'},
          );
          final indexes = await migrated.db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'drink_logs'",
          );
          expect(
            indexes
                .map((r) => r['name'] as String)
                .where((name) => name.startsWith('idx_'))
                .toSet(),
            {
              'idx_drink_logs_drunk_date',
              'idx_drink_logs_bean_id',
              'idx_drink_logs_bag_id',
              'idx_drink_logs_updated_at',
            },
          );
          final beanCols = await migrated.db.rawQuery('PRAGMA table_info(beans)');
          final fav = beanCols.firstWhere((r) => r['name'] == 'is_favorite');
          expect(fav['type'], 'INTEGER');
          expect(fav['notnull'], 1);
          expect(fav['dflt_value'], '0');

          final bean = await BeanRepository(migrated).findValidById('bean-1');
          expect(bean, isNotNull);
          expect(bean!.estate, '旧庄园');
          expect(bean.isFavorite, isFalse);

          final repo = DrinkLogRepository(migrated);
          expect(await repo.isDrinkingBean('bean-1'), isTrue);
          final log = await repo.addLog(
            beanId: 'bean-1',
            bagId: 'bag-1',
            drunkDate: '2026-12-19',
            grams: 15,
          );
          expect(log.grams, 15);
          final month = await repo.monthLogs(DateTime(2026, 12, 1));
          expect(month.recordCount, 1);
          expect(month.logsOf('2026-12-19').single.beanName, '旧豆');
        } finally {
          await migrated.close();
        }
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('v2 备份不含 drinkLogs：本机饮用记录不受影响，预览标识 v2', () async {
      final exported = await buildSampleExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(doc['data'] as Map)..remove('drinkLogs');
      doc['schemaVersion'] = 2;
      doc['data'] = data;
      doc['checksum'] = checksumOf(data);
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));

      final db2 = await openFreshDb();
      try {
        final beanRepo2 = BeanRepository(db2);
        final logRepo2 = DrinkLogRepository(db2);
        final localBean = await beanRepo2.createBeanWithFirstBag(
          beanDraft(name: '本机豆'),
          bagDraft(status: BagStatus.drinking, openedDate: '2026-12-12'),
        );
        final localBagId = (await BagRepository(db2).listValidByBean(localBean.id)).first.id;
        final localLog = await logRepo2.addLog(
          beanId: localBean.id,
          bagId: localBagId,
          drunkDate: '2026-12-19',
          grams: 20,
        );

        final service2 = BackupImportService(db2);
        final preview = await service2.previewFromBytes(bytes, fileName: 'v2.json');
        expect(preview.schemaVersion, 2);
        expect(preview.backupData.drinkLogs, isEmpty);
        expect(preview.backupData.invalidTotal, 0);
        expect(preview.result.drinkLogCounters.added, 0);
        expect(preview.result.drinkLogCounters.updated, 0);
        expect(preview.result.drinkLogCounters.deleted, 0);
        expect(preview.result.drinkLogCounters.skipped, 0);
        expect(preview.result.finalDrinkLogCount, 1);

        await service2.applyMerge(preview.local, preview.result);
        final logs = await db2.db.query('drink_logs', where: 'deleted_at IS NULL');
        expect(logs.length, 1);
        expect(logs.single['id'], localLog.id);
        expect(logs.single['grams'], 20);

        final summary = await BackupExportService(db2).summary();
        expect(summary.equipmentCount, 1);
        expect(summary.beanCount, 2);
        expect(summary.bagCount, 2);
        expect(summary.planCount, 1);
        expect(summary.drinkLogCount, 1);
      } finally {
        await db2.close();
      }
    });

    test('v2 备份额外携带 drinkLogs 列表时参与合并', () async {
      final exported = await buildSampleExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      doc['schemaVersion'] = 2;
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));

      final db2 = await openFreshDb();
      try {
        final service2 = BackupImportService(db2);
        final preview = await service2.previewFromBytes(bytes);
        expect(preview.schemaVersion, 2);
        expect(preview.backupData.drinkLogs.length, 3);
        expect(preview.result.drinkLogCounters.added, 2);
        expect(preview.result.drinkLogCounters.skipped, 1);
        expect(preview.result.finalDrinkLogCount, 2);

        await service2.applyMerge(preview.local, preview.result);
        final summary = await BackupExportService(db2).summary();
        expect(summary.beanCount, 1);
        expect(summary.drinkLogCount, 2);
      } finally {
        await db2.close();
      }
    });

    test('v2 备份 drinkLogs 非数组时判定结构不完整', () async {
      final exported = await buildSampleExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(doc['data'] as Map)
        ..['drinkLogs'] = {'bad': true};
      doc['schemaVersion'] = 2;
      doc['data'] = data;
      doc['checksum'] = checksumOf(data);
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));
      try {
        await importService.previewFromBytes(bytes);
        fail('应抛出 ImportValidationException');
      } on ImportValidationException catch (e) {
        expect(e.message, '备份数据结构不完整，无法导入');
      }
    });

    test('v3 非法饮用记录跳过并计数，其余记录正常导入', () async {
      final exported = await buildSampleExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(doc['data'] as Map);
      final logs = List<dynamic>.from(data['drinkLogs'] as List);
      final valid = Map<String, dynamic>.from(
        logs.firstWhere((l) => (l as Map)['deletedAt'] == null) as Map,
      );
      Map<String, dynamic> variant(Map<String, dynamic> overrides) => {...valid, ...overrides};

      logs.addAll([
        {'id': 'bad-missing'},
        variant({'id': 'bad-0', 'grams': 0}),
        variant({'id': 'bad-501', 'grams': 501}),
        variant({'id': 'bad-float', 'grams': 15.5}),
        variant({'id': 'bad-str', 'grams': '15'}),
        variant({'id': 'bad-bool', 'grams': true}),
        variant({'id': 'bad-date', 'drunkDate': '2026-02-30'}),
        variant({'id': 'bad-created', 'createdAt': 'not-a-date'}),
      ]);
      data['drinkLogs'] = logs;
      doc['data'] = data;
      doc['checksum'] = checksumOf(data);
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));

      final db2 = await openFreshDb();
      try {
        final service2 = BackupImportService(db2);
        final preview = await service2.previewFromBytes(bytes);
        expect(preview.backupData.invalidDrinkLogs, 8);
        expect(preview.result.invalidTotal, 8);
        expect(preview.backupData.drinkLogs.length, 3);
        expect(preview.result.drinkLogCounters.added, 2);
        expect(preview.result.drinkLogCounters.skipped, 9); // 8 非法 + 1 墓碑
        await service2.applyMerge(preview.local, preview.result);
        final summary = await BackupExportService(db2).summary();
        expect(summary.equipmentCount, 1);
        expect(summary.drinkLogCount, 2);
      } finally {
        await db2.close();
      }
    });

    test('篡改饮用记录克数导致校验失败', () async {
      final exported = await buildSampleExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(doc['data'] as Map);
      final logs = (data['drinkLogs'] as List).cast<Map<String, dynamic>>();
      logs.firstWhere((l) => l['deletedAt'] == null)['grams'] = 16;
      data['drinkLogs'] = logs;
      doc['data'] = data;
      // 不重算校验和
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));
      try {
        await importService.previewFromBytes(bytes);
        fail('应抛出 ImportValidationException');
      } on ImportValidationException catch (e) {
        expect(e.message, '备份文件可能已损坏或被修改，校验未通过');
      }
    });

    test('v5 导出豆款 isFavorite 与记录 bagId；导入空库还原且重复导入无变化', () async {
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final favorite = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '喜爱豆'),
        bagDraft(),
      );
      final normal = await beanRepo.createBeanWithFirstBag(
        beanDraft(name: '普通豆'),
        bagDraft(),
      );
      await beanRepo.setFavorite(favorite.id, true);
      await planRepo.savePlan(beanId: favorite.id, draft: planDraft(filterId: filter.id));

      final exported = await exportService.buildBackup(
        appVersion: '1.2.0',
        device: const {'platform': 'android'},
        now: DateTime.utc(2026, 12, 22, 2, 5, 6),
      );
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      expect(doc['schemaVersion'], backupSchemaVersion);
      final beans = (doc['data']['beans'] as List).cast<Map<String, dynamic>>();
      expect(beans.firstWhere((b) => b['id'] == favorite.id)['isFavorite'], isTrue);
      expect(beans.firstWhere((b) => b['id'] == normal.id)['isFavorite'], isFalse);

      final db2 = await openFreshDb();
      try {
        final service2 = BackupImportService(db2);
        final preview = await service2.previewFromBytes(exported.bytes);
        expect(preview.schemaVersion, 5);
        expect(preview.result.invalidTotal, 0);
        expect(preview.result.beanCounters.added, 2);
        await service2.applyMerge(preview.local, preview.result);

        final repo2 = BeanRepository(db2);
        expect((await repo2.findValidById(favorite.id))!.isFavorite, isTrue);
        expect((await repo2.findValidById(normal.id))!.isFavorite, isFalse);
        final cards = await BagRepository(db2).listBagCards();
        expect(cards.firstWhere((c) => c.bean.id == favorite.id).bean.isFavorite, isTrue);
        expect(cards.firstWhere((c) => c.bean.id == normal.id).bean.isFavorite, isFalse);

        final second = await service2.previewFromBytes(exported.bytes);
        expect(second.result.noChanges, isTrue);
      } finally {
        await db2.close();
      }
    });

    test('v5 豆款 isFavorite 缺失或非布尔判定非法，其余豆款正常导入', () async {
      final exported = await buildSampleExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(doc['data'] as Map);
      final beans = List<dynamic>.from(data['beans'] as List);
      final valid = Map<String, dynamic>.from(beans.single as Map);
      final missing = Map<String, dynamic>.from(valid)..remove('isFavorite');
      Map<String, dynamic> variant(String id, Object? favorite) => {
            ...valid,
            'id': id,
            'name': '变体 $id',
            'isFavorite': favorite,
          };
      beans.addAll([
        missing,
        variant('bad-str', 'true'),
        variant('bad-null', null),
        variant('bad-num', 1),
      ]);
      data['beans'] = beans;
      doc['data'] = data;
      doc['checksum'] = checksumOf(data);
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));

      final db2 = await openFreshDb();
      try {
        final service2 = BackupImportService(db2);
        final preview = await service2.previewFromBytes(bytes);
        expect(preview.schemaVersion, 5);
        expect(preview.backupData.invalidBeans, 4);
        expect(preview.result.invalidTotal, 4);
        expect(preview.result.beanCounters.added, 1);
        expect(preview.result.beanCounters.skipped, 4);
        await service2.applyMerge(preview.local, preview.result);
        final summary = await BackupExportService(db2).summary();
        expect(summary.beanCount, 1);
        final imported = await BeanRepository(db2).findValidById(valid['id'] as String);
        expect(imported!.isFavorite, isFalse);
      } finally {
        await db2.close();
      }
    });

    test('v2/v3 备份缺少 isFavorite 按 false 导入；显式非布尔判定非法', () async {
      final exported = await buildSampleExport();
      final base = jsonDecode(exported.jsonText) as Map<String, dynamic>;

      Map<String, dynamic> stripFavorite(int version) {
        final doc = Map<String, dynamic>.from(base);
        final data = Map<String, dynamic>.from(base['data'] as Map);
        data['beans'] = (data['beans'] as List)
            .map((raw) => Map<String, dynamic>.from(raw as Map)..remove('isFavorite'))
            .toList();
        doc['schemaVersion'] = version;
        doc['data'] = data;
        doc['checksum'] = checksumOf(data);
        return doc;
      }

      for (final version in [2, 3]) {
        final doc = stripFavorite(version);
        final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));
        final db2 = await openFreshDb();
        try {
          final service2 = BackupImportService(db2);
          final preview = await service2.previewFromBytes(bytes);
          expect(preview.schemaVersion, version);
          expect(preview.result.invalidTotal, 0);
          await service2.applyMerge(preview.local, preview.result);
          final imported = await BeanRepository(db2).findValidById(
            ((doc['data']['beans'] as List).single as Map)['id'] as String,
          );
          expect(imported, isNotNull);
          expect(imported!.isFavorite, isFalse);
        } finally {
          await db2.close();
        }
      }

      final badDoc = Map<String, dynamic>.from(base);
      final badData = Map<String, dynamic>.from(base['data'] as Map);
      final badBeans = List<dynamic>.from(badData['beans'] as List);
      final validBean = Map<String, dynamic>.from(badBeans.single as Map);
      badBeans.addAll([
        {...validBean, 'id': 'bad-null', 'isFavorite': null},
        {...validBean, 'id': 'bad-str', 'isFavorite': 'false'},
      ]);
      badData['beans'] = badBeans;
      badDoc['schemaVersion'] = 3;
      badDoc['data'] = badData;
      badDoc['checksum'] = checksumOf(badData);
      final badBytes = Uint8List.fromList(utf8.encode(jsonEncode(badDoc)));
      final db3 = await openFreshDb();
      try {
        final preview = await BackupImportService(db3).previewFromBytes(badBytes);
        expect(preview.schemaVersion, 3);
        expect(preview.backupData.invalidBeans, 2);
        expect(preview.result.invalidTotal, 2);
        expect(preview.result.beanCounters.added, 1);
      } finally {
        await db3.close();
      }
    });

    test('本机喜爱较新时导入较早 v3 备份，保留本机收藏', () async {
      final exported = await buildSampleExport();
      final doc = jsonDecode(exported.jsonText) as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(doc['data'] as Map);
      const ancient = '2026-01-01T00:00:00.000Z';
      final beans = (data['beans'] as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map)
          ..remove('isFavorite')
          ..['createdAt'] = ancient
          ..['updatedAt'] = ancient;
        return m;
      }).toList();
      data['beans'] = beans;
      doc['schemaVersion'] = 3;
      doc['data'] = data;
      doc['checksum'] = checksumOf(data);
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(doc)));
      final beanId = beans.single['id'] as String;

      final db2 = await openFreshDb();
      try {
        final service2 = BackupImportService(db2);
        final first = await service2.previewFromBytes(bytes);
        await service2.applyMerge(first.local, first.result);
        final repo2 = BeanRepository(db2);
        expect((await repo2.findValidById(beanId))!.isFavorite, isFalse);

        await repo2.setFavorite(beanId, true);
        final second = await service2.previewFromBytes(bytes);
        expect(second.result.beanCounters.updated, 0);
        expect(second.result.beanCounters.skipped, 1);
        await service2.applyMerge(second.local, second.result);
        expect((await repo2.findValidById(beanId))!.isFavorite, isTrue);
      } finally {
        await db2.close();
      }
    });
  });
}
