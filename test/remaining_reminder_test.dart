import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/reminder.dart';
import 'package:moyushuang/core/remaining.dart';
import 'package:moyushuang/core/result.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/core/formatters.dart';
import 'package:moyushuang/data/repositories/bag_repository.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/drink_log_repository.dart';
import 'package:moyushuang/data/repositories/remaining_repository.dart';
import 'package:moyushuang/data/repositories/settings_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

BeanDraft _beanDraft(String name) => BeanDraft(
      name: name,
      roaster: '某某烘焙',
      variety: '原生种',
      process: '日晒',
      roastLevel: RoastLevel.light,
      flavorNotes: '柑橘',
      repurchase: Repurchase.yes,
    );

BagDraft _bag({
  int weight = 200,
  BagStatus status = BagStatus.drinking,
  String? opened,
}) =>
    BagDraft(
      weightGrams: weight,
      priceCents: 10000,
      roastDate: '2026-01-01',
      purchaseDate: '2026-12-01',
      purchaseChannel: '淘宝',
      status: status,
      openedDate: opened,
    );

RemainingBean _rb(String id, String name, int remaining,
        {int drinking = 1, int unopened = 0}) =>
    RemainingBean(
      id: id,
      name: name,
      remaining: remaining,
      drinkingCount: drinking,
      unopenedCount: unopened,
    );

RemainingBag _bagItem(
  String id,
  String beanId,
  String beanName, {
  int weight = 200,
  int remaining = 50,
  String? opened = '2026-12-01',
  BagStatus status = BagStatus.drinking,
  DateTime? createdAt,
}) =>
    RemainingBag(
      id: id,
      beanId: beanId,
      beanName: beanName,
      weightGrams: weight,
      openedDate: opened,
      createdAt: createdAt ?? DateTime.utc(2026, 12, 1),
      status: status,
      remaining: remaining,
    );

RemainingSummary _summary({
  List<RemainingBean> beans = const [],
  List<RemainingBag> drinkingBags = const [],
  int? total,
}) {
  final beanRemaining = {for (final b in beans) b.id: b.remaining};
  return RemainingSummary(
    beanRemaining: beanRemaining,
    bagRemaining: {for (final b in drinkingBags) b.id: b.remaining},
    beans: beans,
    bags: drinkingBags,
    drinkingBags: drinkingBags,
    totalRemaining: total ?? beans.fold<int>(0, (s, b) => s + b.remaining),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('余量核算', () {
    late AppDatabase db;
    late BeanRepository beanRepo;
    late BagRepository bagRepo;
    late DrinkLogRepository logRepo;
    late RemainingRepository remainingRepo;

    setUp(() async {
      db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        singleInstance: false,
      );
      beanRepo = BeanRepository(db);
      bagRepo = BagRepository(db);
      logRepo = DrinkLogRepository(db);
      remainingRepo = RemainingRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> insertRawLog(
      String id,
      String beanId,
      int grams, {
      String? bagId,
      String? deletedAt,
    }) async {
      await db.db.insert('drink_logs', {
        'id': id,
        'bean_id': beanId,
        'bag_id': bagId,
        'drunk_date': '2026-12-10',
        'grams': grams,
        'created_at': '2026-12-10T00:00:00.000Z',
        'updated_at': '2026-12-10T00:00:00.000Z',
        'deleted_at': deletedAt,
      });
    }

    test('已喝完袋恒 0、未开封袋按整袋计入且不扣减、在喝袋扣减不为负', () async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(weight: 100, opened: '2026-12-01'),
      );
      final drinking = (await bagRepo.listValidByBean(bean.id)).single;
      await beanRepo.addBagToBean(bean.id, _bag(weight: 200, status: BagStatus.finished));
      await beanRepo.addBagToBean(bean.id, _bag(weight: 50, status: BagStatus.unopened));
      final all = await bagRepo.listValidByBean(bean.id);
      final finished = all.firstWhere((b) => b.status == BagStatus.finished);
      final unopened = all.firstWhere((b) => b.status == BagStatus.unopened);

      await logRepo.addLog(
        beanId: bean.id,
        bagId: drinking.id,
        drunkDate: '2026-12-10',
        grams: 30,
      );
      await logRepo.addLog(
        beanId: bean.id,
        bagId: drinking.id,
        drunkDate: '2026-12-11',
        grams: 90,
      );

      final s = await remainingRepo.remainingSummary();
      expect(s.bagRemaining[drinking.id], 0);
      expect(s.bagRemaining[finished.id], 0);
      expect(s.bagRemaining[unopened.id], 50);
      expect(s.beanRemaining[bean.id], 50);
      expect(s.totalRemaining, 50);
      expect(s.beans.single.drinkingCount, 1);
      expect(s.beans.single.unopenedCount, 1);
      expect(s.drinkingBags.single.id, drinking.id);
      expect(s.drinkingBags.single.remaining, 0);
    });

    test('旧记录先由已喝完袋抵整袋，再按在喝袋 FIFO 分摊，溢出截断', () async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(weight: 100, opened: '2026-12-05'),
      );
      await beanRepo.addBagToBean(bean.id, _bag(weight: 80, opened: '2026-12-01'));
      await beanRepo.addBagToBean(bean.id, _bag(weight: 60, status: BagStatus.finished));
      await beanRepo.addBagToBean(bean.id, _bag(weight: 40, status: BagStatus.unopened));
      final all = await bagRepo.listValidByBean(bean.id);
      final b1 = all.firstWhere((b) => b.openedDate == '2026-12-05');
      final b2 = all.firstWhere((b) => b.openedDate == '2026-12-01');
      final unopened = all.firstWhere((b) => b.status == BagStatus.unopened);

      // 未绑定旧记录 200g：finished 60 抵扣 → 溢出 140；FIFO b2(80) → 0，b1 扣 60 → 40
      await insertRawLog('old-1', bean.id, 200);

      final s = await remainingRepo.remainingSummary();
      expect(s.bagRemaining[b2.id], 0);
      expect(s.bagRemaining[b1.id], 40);
      expect(s.bagRemaining[unopened.id], 40);
      expect(s.beanRemaining[bean.id], 80);
      expect(s.totalRemaining, 80);
      // drinkingBags 按 FIFO 排序：b2（12-01）→ b1（12-05）
      expect(s.drinkingBags.map((b) => b.id).toList(), [b2.id, b1.id]);

      // 再叠加旧记录 100g：溢出 100，b2/b1 容量已耗尽 → 全部截断为 0
      await insertRawLog('old-2', bean.id, 100);
      final s2 = await remainingRepo.remainingSummary();
      expect(s2.bagRemaining[b2.id], 0);
      expect(s2.bagRemaining[b1.id], 0);
      expect(s2.beanRemaining[bean.id], 40);
    });

    test('未绑定旧记录不足已喝完袋重量时不影响在喝袋', () async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(weight: 100, opened: '2026-12-01'),
      );
      await beanRepo.addBagToBean(bean.id, _bag(weight: 200, status: BagStatus.finished));
      final drinking = (await bagRepo.listValidByBean(bean.id))
          .firstWhere((b) => b.status == BagStatus.drinking);
      await insertRawLog('old', bean.id, 120);
      final s = await remainingRepo.remainingSummary();
      expect(s.bagRemaining[drinking.id], 100);
      expect(s.beanRemaining[bean.id], 100);
    });

    test('指向已删除袋或跨豆款袋的记录不参与扣减；软删除记录忽略', () async {
      final beanA = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(weight: 100, opened: '2026-12-01'),
      );
      final bagA = (await bagRepo.listValidByBean(beanA.id)).single;
      final beanB = await beanRepo.createBeanWithFirstBag(
        _beanDraft('耶加雪菲'),
        _bag(weight: 100, opened: '2026-12-01'),
      );
      final bagB = (await bagRepo.listValidByBean(beanB.id)).single;

      // beanC 的 drinking 袋删除后，记录仍指向它：不参与扣减
      final beanC = await beanRepo.createBeanWithFirstBag(
        _beanDraft('肯尼亚'),
        _bag(weight: 100, opened: '2026-12-01'),
      );
      final bagC = (await bagRepo.listValidByBean(beanC.id)).single;
      await beanRepo.addBagToBean(beanC.id, _bag(weight: 50, opened: '2026-12-02'));
      await logRepo.addLog(
        beanId: beanC.id,
        bagId: bagC.id,
        drunkDate: '2026-12-10',
        grams: 30,
      );
      await bagRepo.deleteBag(bagC.id);

      // 跨豆款：beanA 的 drinking 袋绑定一条 beanB 的记录（异常数据）
      await insertRawLog('cross', beanB.id, 40, bagId: bagA.id);
      // 软删除记录
      await insertRawLog('deleted', beanA.id, 30, bagId: bagA.id, deletedAt: '2026-12-11T00:00:00.000Z');

      final s = await remainingRepo.remainingSummary();
      expect(s.bagRemaining[bagA.id], 100);
      expect(s.bagRemaining[bagB.id], 100);
      expect(s.beanRemaining[beanA.id], 100);
      expect(s.beanRemaining[beanB.id], 100);
      // beanC 只剩新建的 50g 在喝袋
      expect(s.beanRemaining[beanC.id], 50);
      expect(s.totalRemaining, 250);
    });

    test('缺少开封日期的袋按创建日期参与 FIFO；删除豆款后整豆排除', () async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(weight: 100, status: BagStatus.unopened),
      );
      final bagNoOpened = (await bagRepo.listValidByBean(bean.id)).single;
      await beanRepo.addBagToBean(bean.id, _bag(weight: 100, opened: '2026-12-03'));
      final all = await bagRepo.listValidByBean(bean.id);
      final bagWithOpened = all.firstWhere((b) => b.openedDate == '2026-12-03');
      // 无开封日期的袋设为在喝，且创建日期早于另一袋
      await db.db.update(
        'bags',
        {
          'status': 'drinking',
          'created_at': '2026-12-01T00:00:00.000Z',
          'updated_at': '2026-12-01T00:00:00.000Z',
        },
        where: 'id = ?',
        whereArgs: [bagNoOpened.id],
      );
      await insertRawLog('old', bean.id, 30);

      final s = await remainingRepo.remainingSummary();
      // 无开封日期 → created_at 2026-12-01 优先于 12-03 袋
      expect(s.drinkingBags.map((b) => b.id).toList(), [bagNoOpened.id, bagWithOpened.id]);
      expect(s.bagRemaining[bagNoOpened.id], 70);
      expect(s.bagRemaining[bagWithOpened.id], 100);

      await beanRepo.deleteBean(bean.id);
      final s2 = await remainingRepo.remainingSummary();
      expect(s2.totalRemaining, 0);
      expect(s2.beans, isEmpty);
      expect(s2.bags, isEmpty);
      expect(s2.drinkingBags, isEmpty);
    });
  });

  group('提醒判定', () {
    test('默认三项关闭：不命中任何原因', () {
      final summary = _summary(
        beans: [_rb('a', '花魁', 10)],
        drinkingBags: [
          _bagItem('b1', 'a', '花魁', remaining: 10, opened: '2026-01-01'),
        ],
      );
      final banner = buildReminderBanner(
        summary: summary,
        settings: ReminderSettings.defaults,
        now: DateTime(2026, 12, 31),
      );
      expect(banner.hasReasons, isFalse);
      expect(banner.lines, isEmpty);
      expect(banner.totalAlert, isFalse);
      expect(banner.beanAlerts, isEmpty);
      expect(banner.overdueBags, isEmpty);
    });

    test('总量提醒：0 < 总剩余 < 阈值才命中，文案固定', () {
      const settings = ReminderSettings(totalEnabled: true, totalThreshold: 105);
      final now = DateTime(2026, 12, 31);
      final hit = buildReminderBanner(
        summary: _summary(beans: [_rb('a', '花魁', 104)]),
        settings: settings,
        now: now,
      );
      expect(hit.totalAlert, isTrue);
      expect(hit.lines, ['豆仓共剩 104g，低于阈值 105g']);

      final equal = buildReminderBanner(
        summary: _summary(beans: [_rb('a', '花魁', 105)]),
        settings: settings,
        now: now,
      );
      expect(equal.totalAlert, isFalse);

      final zero = buildReminderBanner(
        summary: const RemainingSummary(
          beanRemaining: {},
          bagRemaining: {},
          beans: [],
          bags: [],
          drinkingBags: [],
          totalRemaining: 0,
        ),
        settings: settings,
        now: now,
      );
      expect(zero.totalAlert, isFalse);
    });

    test('豆款提醒：仅在喝、无未开封、0<剩余<阈值；排序与 1/2/≥3 款文案', () {
      const settings = ReminderSettings(beanEnabled: true, beanThreshold: 45);
      final now = DateTime(2026, 12, 31);
      final summary = _summary(
        beans: [
          _rb('a', '花魁', 30),
          _rb('b', '无在喝', 10, drinking: 0),
          _rb('c', '有未开封', 20, unopened: 1),
          _rb('d', '已喝完', 0),
          _rb('e', '耶加雪菲', 44),
          _rb('f', '刚好阈值', 45),
          _rb('g', '肯尼亚', 5),
          _rb('h', '同余量乙', 30),
        ],
      );
      final banner = buildReminderBanner(summary: summary, settings: settings, now: now);
      expect(
        banner.beanAlerts.map((a) => a.beanId).toList(),
        ['g', 'h', 'a', 'e'],
      );
      expect(banner.beanAlertBeanIds, {'g', 'h', 'a', 'e'});
      expect(banner.beanLine, '肯尼亚 剩 5g 等 4 款，低于阈值 45g');

      final two = buildReminderBanner(
        summary: _summary(beans: [_rb('a', '花魁', 18), _rb('b', '耶加雪菲', 30)]),
        settings: settings,
        now: now,
      );
      expect(two.beanLine, '花魁 剩 18g、耶加雪菲 剩 30g，低于阈值 45g');

      final one = buildReminderBanner(
        summary: _summary(beans: [_rb('a', '花魁', 18)]),
        settings: settings,
        now: now,
      );
      expect(one.beanLine, '花魁 剩 18g，低于阈值 45g');
    });

    test('开封超期：按本地自然日、满天数当天命中；排序与 1/≥2 袋文案', () {
      const settings = ReminderSettings(openedEnabled: true, openedDays: 30);
      final now = DateTime(2026, 12, 31, 23, 59);
      final summary = _summary(
        beans: [_rb('a', '花魁', 100), _rb('b', '耶加雪菲', 100)],
        drinkingBags: [
          _bagItem('b1', 'a', '花魁', opened: '2026-12-01'), // 30 天 → 命中
          _bagItem('b2', 'b', '耶加雪菲', opened: '2026-11-30'), // 31 天 → 命中
          _bagItem('b3', 'a', '花魁', opened: '2026-12-02'), // 29 天 → 不命中
          _bagItem('b4', 'a', '花魁', opened: null),
          _bagItem('b5', 'a', '花魁', opened: '2026-02-30'),
        ],
      );
      final banner = buildReminderBanner(summary: summary, settings: settings, now: now);
      expect(banner.overdueBags.map((b) => b.bagId).toList(), ['b2', 'b1']);
      expect(banner.overdueBags.first.days, 31);
      expect(banner.overdueLine, '耶加雪菲 等 2 袋已开封超过 30 天');

      final single = buildReminderBanner(
        summary: _summary(
          beans: [_rb('a', '花魁', 100)],
          drinkingBags: [_bagItem('b1', 'a', '花魁', opened: '2026-12-01')],
        ),
        settings: settings,
        now: now,
      );
      expect(single.overdueLine, '花魁 已开封 30 天，尚未喝完');
    });

    test('同时命中：行序固定为总量 → 豆款 → 超期', () {
      const settings = ReminderSettings(
        beanEnabled: true,
        beanThreshold: 45,
        totalEnabled: true,
        totalThreshold: 105,
        openedEnabled: true,
        openedDays: 30,
      );
      final summary = _summary(
        beans: [_rb('a', '花魁', 30)],
        drinkingBags: [_bagItem('b1', 'a', '花魁', remaining: 30, opened: '2026-11-01')],
        total: 30,
      );
      final banner = buildReminderBanner(
        summary: summary,
        settings: settings,
        now: DateTime(2026, 12, 31),
      );
      expect(banner.lines, [
        '豆仓共剩 30g，低于阈值 105g',
        '花魁 剩 30g，低于阈值 45g',
        '花魁 已开封 60 天，尚未喝完',
      ]);
    });
  });

  group('bag 文案工具', () {
    test('开封日期格式与未知回退', () {
      expect(bagOpenedLabel('2026-12-01'), '12月1日开封');
      expect(bagOpenedLabel('2026-01-09'), '1月9日开封');
      expect(bagOpenedLabel(null), '开封日期未知');
      expect(bagOpenedLabel(''), '开封日期未知');
      expect(bagOpenedLabel('2026-02-30'), '开封日期未知');
      expect(bagOptionMainLabel(200, '2026-12-01'), '200g 袋 · 12月1日开封');
      expect(bagOptionMainLabel(200, null), '200g 袋 · 开封日期未知');
      expect(
        bagFieldLabel(weightGrams: 200, openedDate: '2026-12-01', remaining: 10),
        '200g 袋 · 12月1日开封 · 剩 10g',
      );
      expect(
        bagUnavailableFieldLabel(weightGrams: 200, openedDate: '2026-12-01'),
        '200g 袋 · 12月1日开封（已不可用）',
      );
    });
  });

  group('提醒设置与暂缓仓储', () {
    late AppDatabase db;
    late SettingsRepository settingsRepo;

    setUp(() async {
      db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        singleInstance: false,
      );
      settingsRepo = SettingsRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('默认三项关闭与默认阈值；保存后读取一致；非法值回退默认', () async {
      expect(await settingsRepo.getReminderSettings(), ReminderSettings.defaults);
      expect((await settingsRepo.getReminderSettings()).beanThreshold, 45);
      expect((await settingsRepo.getReminderSettings()).totalThreshold, 105);
      expect((await settingsRepo.getReminderSettings()).openedDays, 30);

      const next = ReminderSettings(
        beanEnabled: true,
        beanThreshold: 60,
        totalEnabled: true,
        totalThreshold: 120,
        openedEnabled: true,
        openedDays: 45,
      );
      await settingsRepo.saveReminderSettings(next);
      expect(await settingsRepo.getReminderSettings(), next);

      await db.db.update(
        'app_meta',
        {'value': 'abc'},
        where: 'key = ?',
        whereArgs: ['remind_bean_threshold'],
      );
      await db.db.update(
        'app_meta',
        {'value': '0'},
        where: 'key = ?',
        whereArgs: ['remind_total_threshold'],
      );
      await db.db.update(
        'app_meta',
        {'value': '366'},
        where: 'key = ?',
        whereArgs: ['remind_opened_days'],
      );
      await db.db.update(
        'app_meta',
        {'value': 'yes'},
        where: 'key = ?',
        whereArgs: ['remind_bean_enabled'],
      );
      final fallback = await settingsRepo.getReminderSettings();
      expect(fallback.beanEnabled, isFalse);
      expect(fallback.beanThreshold, 45);
      expect(fallback.totalEnabled, isTrue);
      expect(fallback.totalThreshold, 105);
      expect(fallback.openedEnabled, isTrue);
      expect(fallback.openedDays, 30);
    });

    test('暂缓写入 / 读取 / 清除；保存提醒设置清除暂缓', () async {
      expect(await settingsRepo.getSnoozeUntil(), isNull);
      final until = DateTime.utc(2026, 12, 26, 8, 30);
      await settingsRepo.setSnoozeUntil(until);
      expect(await settingsRepo.getSnoozeUntil(), until);

      await settingsRepo.saveReminderSettings(
        const ReminderSettings(beanEnabled: true),
      );
      expect(await settingsRepo.getSnoozeUntil(), isNull);

      await settingsRepo.setSnoozeUntil(until);
      await settingsRepo.clearSnoozeUntil();
      expect(await settingsRepo.getSnoozeUntil(), isNull);
    });

    test('清空全部数据保留提醒设置与主题，清除暂缓', () async {
      await settingsRepo.setThemeMode(ThemeMode.dark);
      const settings = ReminderSettings(
        beanEnabled: true,
        beanThreshold: 30,
        totalEnabled: true,
        totalThreshold: 90,
        openedEnabled: true,
        openedDays: 60,
      );
      await settingsRepo.saveReminderSettings(settings);
      await settingsRepo.setSnoozeUntil(DateTime.utc(2026, 12, 26));

      await settingsRepo.clearAll();

      expect(await settingsRepo.getThemeMode(), ThemeMode.dark);
      expect(await settingsRepo.getReminderSettings(), settings);
      expect(await settingsRepo.getSnoozeUntil(), isNull);
    });
  });

  group('扣减购买袋校验与查询', () {
    late AppDatabase db;
    late BeanRepository beanRepo;
    late BagRepository bagRepo;
    late DrinkLogRepository logRepo;

    setUp(() async {
      db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        singleInstance: false,
      );
      beanRepo = BeanRepository(db);
      bagRepo = BagRepository(db);
      logRepo = DrinkLogRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> expectValidation(Future<Object?> Function() run, String message) async {
      try {
        await run();
        fail('应抛出 ValidationException：$message');
      } on ValidationException catch (e) {
        expect(e.message, message);
      }
    }

    test('findByIdIncludingDeleted 返回软删除袋', () async {
      final bean = await beanRepo.createBeanWithFirstBag(_beanDraft('花魁'), _bag());
      final bag = (await bagRepo.listValidByBean(bean.id)).single;
      await bagRepo.deleteBag(bag.id);

      final found = await bagRepo.findByIdIncludingDeleted(bag.id);
      expect(found, isNotNull);
      expect(found!.id, bag.id);
      expect(found.deletedAt, isNotNull);
      expect(await bagRepo.findByIdIncludingDeleted('missing'), isNull);
    });

    test('addLog 校验扣减袋：空 / 不存在 / 跨豆款 / 未开封 / 已删除均拒绝', () async {
      final beanA = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(opened: '2026-12-01'),
      );
      final bagA = (await bagRepo.listValidByBean(beanA.id)).single;
      final beanB = await beanRepo.createBeanWithFirstBag(
        _beanDraft('耶加雪菲'),
        _bag(opened: '2026-12-01'),
      );
      final bagB = (await bagRepo.listValidByBean(beanB.id)).single;
      await beanRepo.addBagToBean(beanA.id, _bag(status: BagStatus.unopened));
      await beanRepo.addBagToBean(beanA.id, _bag(opened: '2026-12-02'));
      final unopenedA = (await bagRepo.listValidByBean(beanA.id))
          .firstWhere((b) => b.status == BagStatus.unopened);

      await expectValidation(
        () => logRepo.addLog(
          beanId: beanA.id,
          bagId: null,
          drunkDate: '2026-12-10',
          grams: 15,
        ),
        '该购买袋不可用，请重新选择',
      );
      await expectValidation(
        () => logRepo.addLog(
          beanId: beanA.id,
          bagId: 'missing',
          drunkDate: '2026-12-10',
          grams: 15,
        ),
        '该购买袋不可用，请重新选择',
      );
      await expectValidation(
        () => logRepo.addLog(
          beanId: beanA.id,
          bagId: bagB.id,
          drunkDate: '2026-12-10',
          grams: 15,
        ),
        '该购买袋不可用，请重新选择',
      );
      await expectValidation(
        () => logRepo.addLog(
          beanId: beanA.id,
          bagId: unopenedA.id,
          drunkDate: '2026-12-10',
          grams: 15,
        ),
        '该购买袋不可用，请重新选择',
      );

      // 有效袋写入成功并保存 bag_id
      final log = await logRepo.addLog(
        beanId: beanA.id,
        bagId: bagA.id,
        drunkDate: '2026-12-10',
        grams: 15,
      );
      expect(log.bagId, bagA.id);

      // 删除袋后同袋再记被拒绝
      await bagRepo.deleteBag(bagA.id);
      await expectValidation(
        () => logRepo.addLog(
          beanId: beanA.id,
          bagId: bagA.id,
          drunkDate: '2026-12-10',
          grams: 15,
        ),
        '该购买袋不可用，请重新选择',
      );
    });

    test('updateLog 规则：同袋改克数不校验袋状态；改袋须为在喝有效袋', () async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(opened: '2026-12-01'),
      );
      final bag1 = (await bagRepo.listValidByBean(bean.id)).single;
      await beanRepo.addBagToBean(bean.id, _bag(opened: '2026-12-02'));
      final bag2 = (await bagRepo.listValidByBean(bean.id))
          .firstWhere((b) => b.id != bag1.id);
      final other = await beanRepo.createBeanWithFirstBag(
        _beanDraft('耶加雪菲'),
        _bag(opened: '2026-12-01'),
      );
      final otherBag = (await bagRepo.listValidByBean(other.id)).single;
      final unopened = await beanRepo.addBagToBean(bean.id, _bag(status: BagStatus.unopened));

      final log = await logRepo.addLog(
        beanId: bean.id,
        bagId: bag1.id,
        drunkDate: '2026-12-10',
        grams: 15,
      );

      // 同豆同袋改克数 / 日期：允许，保留 bagId
      final kept = await logRepo.updateLog(
        log.id,
        beanId: bean.id,
        bagId: bag1.id,
        drunkDate: '2026-12-11',
        grams: 20,
      );
      expect(kept.grams, 20);
      expect(kept.bagId, bag1.id);

      // 改为同豆另一在喝袋：成功
      final switched = await logRepo.updateLog(
        log.id,
        beanId: bean.id,
        bagId: bag2.id,
        drunkDate: '2026-12-11',
        grams: 20,
      );
      expect(switched.bagId, bag2.id);

      // 改为未开封袋 / 跨豆款袋：拒绝且不影响原记录
      await expectValidation(
        () => logRepo.updateLog(
          log.id,
          beanId: bean.id,
          bagId: unopened.id,
          drunkDate: '2026-12-11',
          grams: 20,
        ),
        '该购买袋不可用，请重新选择',
      );
      await expectValidation(
        () => logRepo.updateLog(
          log.id,
          beanId: bean.id,
          bagId: otherBag.id,
          drunkDate: '2026-12-11',
          grams: 20,
        ),
        '该购买袋不可用，请重新选择',
      );
      // 改豆款但袋为空：拒绝
      await expectValidation(
        () => logRepo.updateLog(
          log.id,
          beanId: other.id,
          bagId: null,
          drunkDate: '2026-12-11',
          grams: 20,
        ),
        '该购买袋不可用，请重新选择',
      );
      expect((await logRepo.findValidById(log.id))!.bagId, bag2.id);

      // 改豆款并选新豆款在喝袋：成功
      final moved = await logRepo.updateLog(
        log.id,
        beanId: other.id,
        bagId: otherBag.id,
        drunkDate: '2026-12-11',
        grams: 20,
      );
      expect(moved.beanId, other.id);
      expect(moved.bagId, otherBag.id);

      // 同豆同袋即使袋后续已删除 / 已喝完，仍允许修改克数日期
      await bagRepo.deleteBag(otherBag.id);
      final still = await logRepo.updateLog(
        log.id,
        beanId: other.id,
        bagId: otherBag.id,
        drunkDate: '2026-12-12',
        grams: 18,
      );
      expect(still.grams, 18);
      expect(still.bagId, otherBag.id);
    });

    test('历史记录 bag_id 为空：同豆同袋保持 null 允许修改；不可改袋为空以外的清空操作', () async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(opened: '2026-12-01'),
      );
      final bag = (await bagRepo.listValidByBean(bean.id)).single;
      final id = 'legacy-log';
      await db.db.insert('drink_logs', {
        'id': id,
        'bean_id': bean.id,
        'bag_id': null,
        'drunk_date': '2026-12-10',
        'grams': 15,
        'created_at': '2026-12-10T00:00:00.000Z',
        'updated_at': '2026-12-10T00:00:00.000Z',
      });

      final kept = await logRepo.updateLog(
        id,
        beanId: bean.id,
        bagId: null,
        drunkDate: '2026-12-11',
        grams: 20,
      );
      expect(kept.bagId, isNull);
      expect(kept.grams, 20);

      // 绑定到有效在喝袋：允许
      final bound = await logRepo.updateLog(
        id,
        beanId: bean.id,
        bagId: bag.id,
        drunkDate: '2026-12-11',
        grams: 20,
      );
      expect(bound.bagId, bag.id);

      // 已绑定后不允许清空 bagId
      await expectValidation(
        () => logRepo.updateLog(
          id,
          beanId: bean.id,
          bagId: null,
          drunkDate: '2026-12-11',
          grams: 20,
        ),
        '该购买袋不可用，请重新选择',
      );
    });
  });

  group('reminderDataProvider 暂缓状态流', () {
    test('命中时可见；暂缓后隐藏且保留原因；到期自动恢复；无原因时清除暂缓', () async {
      final db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        singleInstance: false,
      );
      addTearDown(db.close);
      final beanRepo = BeanRepository(db);
      final bagRepo = BagRepository(db);
      final logRepo = DrinkLogRepository(db);
      final settingsRepo = SettingsRepository(db);

      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(weight: 100, opened: '2026-12-01'),
      );
      final bag = (await bagRepo.listValidByBean(bean.id)).single;
      final log = await logRepo.addLog(
        beanId: bean.id,
        bagId: bag.id,
        drunkDate: '2026-12-10',
        grams: 70,
      );
      await settingsRepo.saveReminderSettings(
        const ReminderSettings(beanEnabled: true, beanThreshold: 45),
      );

      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      Future<ReminderData> read() async {
        container.invalidate(reminderDataProvider);
        return container.read(reminderDataProvider.future);
      }

      // 初始命中：剩余 30g < 45g，可见
      var data = await read();
      expect(data.banner.hasReasons, isTrue);
      expect(data.banner.beanAlerts.single.remaining, 30);
      expect(data.visible, isTrue);
      expect(data.snoozeUntil, isNull);

      // 写入暂缓 + 触发重算 → 不可见但原因保留
      final until = DateTime.now().toUtc().add(const Duration(hours: 72));
      await settingsRepo.setSnoozeUntil(until);
      container.read(reminderRevisionProvider.notifier).state++;
      data = await container.read(reminderDataProvider.future);
      expect(data.visible, isFalse);
      expect(data.banner.hasReasons, isTrue);
      expect(data.banner.beanAlertBeanIds, {bean.id});
      expect(data.snoozeUntil, isNotNull);

      // 暂缓到期：过期时间点 + 重算 → 自动恢复可见
      final past = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
      await settingsRepo.setSnoozeUntil(past);
      container.read(reminderRevisionProvider.notifier).state++;
      data = await container.read(reminderDataProvider.future);
      expect(data.visible, isTrue);
      expect(data.banner.hasReasons, isTrue);
      expect(
        data.snoozeUntil!.millisecondsSinceEpoch,
        past.millisecondsSinceEpoch,
      );

      // 再次暂缓后使原因全部消失（删除记录 → 剩余 100g 不低于阈值）
      await settingsRepo.setSnoozeUntil(until);
      container.read(reminderRevisionProvider.notifier).state++;
      data = await container.read(reminderDataProvider.future);
      expect(data.visible, isFalse);

      await logRepo.softDelete(log.id);
      container.read(dataVersionProvider.notifier).state++;
      data = await container.read(reminderDataProvider.future);
      expect(data.banner.hasReasons, isFalse);
      expect(data.visible, isFalse);
      expect(data.snoozeUntil, isNull);
      expect(await settingsRepo.getSnoozeUntil(), isNull);
    });

    test('保存任一提醒设置后重算：命中立即恢复可见（暂缓已清除）', () async {
      final db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
        singleInstance: false,
      );
      addTearDown(db.close);
      final beanRepo = BeanRepository(db);
      final settingsRepo = SettingsRepository(db);
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft('花魁'),
        _bag(weight: 100, status: BagStatus.unopened),
      );
      expect(bean.id, isNotEmpty);

      await settingsRepo.saveReminderSettings(
        const ReminderSettings(totalEnabled: true, totalThreshold: 300),
      );
      await settingsRepo.setSnoozeUntil(
        DateTime.now().toUtc().add(const Duration(hours: 72)),
      );
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      var data = await container.read(reminderDataProvider.future);
      expect(data.banner.totalAlert, isTrue);
      expect(data.visible, isFalse);

      // 保存提醒设置（仓库内清除暂缓）+ 版本递增 → 立即可见
      await settingsRepo.saveReminderSettings(
        const ReminderSettings(totalEnabled: true, totalThreshold: 250),
      );
      container.read(reminderRevisionProvider.notifier).state++;
      data = await container.read(reminderDataProvider.future);
      expect(data.visible, isTrue);
      expect(data.banner.totalLine, '豆仓共剩 100g，低于阈值 250g');
      expect(data.snoozeUntil, isNull);
      expect((await BagRepository(db).listValidByBean(bean.id)).length, 1);
    });
  });

  group('nextReminderRefreshAt', () {
    test('三项全关且未暂缓 → null', () {
      final now = DateTime(2026, 12, 30, 9);
      expect(
        nextReminderRefreshAt(now: now, settings: const ReminderSettings(), snoozeUntil: null),
        isNull,
      );
    });

    test('开启任一提醒 → 下一个本地零点（含跨年）', () {
      final now = DateTime(2026, 12, 30, 9, 15);
      expect(
        nextReminderRefreshAt(
          now: now,
          settings: const ReminderSettings(openedEnabled: true),
          snoozeUntil: null,
        ),
        DateTime(2026, 12, 31),
      );
      final newYearEve = DateTime(2026, 12, 31, 23, 59);
      expect(
        nextReminderRefreshAt(
          now: newYearEve,
          settings: const ReminderSettings(beanEnabled: true),
          snoozeUntil: null,
        ),
        DateTime(2027, 1, 1),
      );
    });

    test('暂缓中取暂缓到期与零点的较早者；到期后仅看零点', () {
      final now = DateTime(2026, 12, 30, 9);
      final longSnooze = now.add(const Duration(hours: 72));
      expect(
        nextReminderRefreshAt(
          now: now,
          settings: const ReminderSettings(totalEnabled: true),
          snoozeUntil: longSnooze,
        ),
        DateTime(2026, 12, 31),
      );

      final shortSnoozeUtc = now.toUtc().add(const Duration(hours: 2));
      final early = nextReminderRefreshAt(
        now: now,
        settings: const ReminderSettings(totalEnabled: true),
        snoozeUntil: shortSnoozeUtc,
      );
      expect(early!.millisecondsSinceEpoch, shortSnoozeUtc.millisecondsSinceEpoch);

      // 已过期的暂缓不参与
      final past = now.toUtc().subtract(const Duration(minutes: 1));
      expect(
        nextReminderRefreshAt(
          now: now,
          settings: const ReminderSettings(totalEnabled: true),
          snoozeUntil: past,
        ),
        DateTime(2026, 12, 31),
      );

      // 全项关闭但仍在暂缓中 → 暂缓到期时重算以清除暂缓
      final snoozeOnly = nextReminderRefreshAt(
        now: now,
        settings: const ReminderSettings(),
        snoozeUntil: longSnooze,
      );
      expect(snoozeOnly!.millisecondsSinceEpoch, longSnooze.millisecondsSinceEpoch);
    });
  });
}
