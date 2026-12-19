import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/formatters.dart';
import 'package:moyushuang/core/result.dart';
import 'package:moyushuang/data/backup/backup_export_service.dart';
import 'package:moyushuang/data/backup/backup_import_service.dart';
import 'package:moyushuang/data/backup/checksum.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/data/repositories/bag_repository.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/equipment_repository.dart';
import 'package:moyushuang/data/repositories/plan_repository.dart';
import 'package:moyushuang/data/repositories/settings_repository.dart';
import 'package:moyushuang/data/repositories/stats_repository.dart';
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
  });

  tearDown(() async {
    await db.close();
  });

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

    test('清空全部数据保留主题', () async {
      await settingsRepo.setThemeMode(ThemeMode.dark);
      final filter = await equipmentRepo.create(
        type: EquipmentType.filter,
        name: 'Hario V60 02',
        filterType: FilterType.v60,
      );
      final bean = await beanRepo.createBeanWithFirstBag(beanDraft(), bagDraft());
      await planRepo.savePlan(beanId: bean.id, draft: planDraft(filterId: filter.id));

      await settingsRepo.clearAll();

      final summary = await exportService.summary();
      expect(summary.equipmentCount, 0);
      expect(summary.beanCount, 0);
      expect(summary.bagCount, 0);
      expect(summary.planCount, 0);
      expect(await settingsRepo.getThemeMode(), ThemeMode.dark);
    });
  });

  group('数据库迁移', () {
    test('v2 → v4 保留旧数据、放宽烘焙程度约束、新增庄园/海拔/处理站列并保持外键', () async {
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
            {'db_schema_version': '4', 'theme_mode': 'dark'},
          );

          final detail = (await BeanRepository(migrated).detail('bean-1'))!;
          expect(detail.bean.name, '旧豆');
          expect(detail.bean.roastLevel, RoastLevel.light);
          // v4 新增列默认 NULL
          expect(detail.bean.estate, isNull);
          expect(detail.bean.altitude, isNull);
          expect(detail.bean.station, isNull);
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

    test('v3 → v4 为 beans 表追加庄园/海拔/处理站列并保留数据与索引', () async {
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
            {'db_schema_version': '4', 'theme_mode': 'system'},
          );

          final cols = await migrated.db.rawQuery('PRAGMA table_info(beans)');
          final names = cols.map((r) => r['name'] as String).toSet();
          expect(names.containsAll({'origin', 'estate', 'altitude', 'station'}), isTrue);

          final repo = BeanRepository(migrated);
          final before = (await repo.findValidById('bean-1'))!;
          expect(before.name, '旧豆');
          expect(before.roastLevel, RoastLevel.extraLight);
          expect(before.estate, isNull);
          expect(before.altitude, isNull);
          expect(before.station, isNull);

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
      expect(doc['schemaVersion'], 2);
      expect(doc['appVersion'], '1.0.0');
      expect(doc['exportedAt'], isA<String>());
      expect((doc['device'] as Map)['platform'], 'android');
      final data = doc['data'] as Map<String, dynamic>;
      expect((data['equipment'] as List).length, 2);
      expect((data['beans'] as List).length, 2);
      expect((data['bags'] as List).length, 2);
      expect((data['brewPlans'] as List).length, 1);
      expect(doc['checksum'], checksumOf(data));
      final beans = (data['beans'] as List).cast<Map<String, dynamic>>();
      expect(beans.where((b) => b['deletedAt'] != null).length, 1);
      final validBean = beans.firstWhere((b) => b['deletedAt'] == null);
      expect(validBean['origin'], '埃塞俄比亚 · 古吉 · 罕贝拉');
      expect(validBean['estate'], '罕贝拉合作社');
      expect(validBean['altitude'], '2000–2300m');
      expect(validBean['station'], '罕贝拉处理站');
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
        expect(preview.result.invalidTotal, 0);
        expect(preview.result.noChanges, isFalse);

        await service2.applyMerge(preview.local, preview.result);

        final snapshot = await BackupExportService(db2).loadAll();
        expect(snapshot.equipment.length, 2);
        expect(snapshot.beans.length, 2);
        expect(snapshot.bags.length, 2);
        expect(snapshot.brewPlans.length, 1);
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

      final tooNew = Map<String, dynamic>.from(base)..['schemaVersion'] = 3;
      await expectMessage(await encode(tooNew), '备份来自更高版本，请升级磨遇爽后重试');

      final tooOld = Map<String, dynamic>.from(base)..['schemaVersion'] = 1;
      await expectMessage(await encode(tooOld), '备份版本过旧或不受支持');

      final brokenData = Map<String, dynamic>.from(base);
      final dataCopy = Map<String, dynamic>.from(base['data'] as Map);
      dataCopy.remove('bags');
      brokenData['data'] = dataCopy;
      await expectMessage(await encode(brokenData), '备份数据结构不完整，无法导入');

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
      } finally {
        await db2.close();
      }
    });
  });
}
