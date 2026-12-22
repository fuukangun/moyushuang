import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/data/backup/backup_dto.dart';
import 'package:moyushuang/data/backup/merge_engine.dart';
import 'package:moyushuang/data/models/bag.dart';
import 'package:moyushuang/data/models/bean.dart';
import 'package:moyushuang/data/models/brew_plan.dart';
import 'package:moyushuang/data/models/drink_log.dart';
import 'package:moyushuang/data/models/equipment.dart';

final _t0 = DateTime.utc(2026, 12, 1, 8);
DateTime _t(int minutes) => _t0.add(Duration(minutes: minutes));

Equipment _filter(String id, {int updated = 0, int? deleted}) => Equipment(
      id: id,
      type: EquipmentType.filter,
      name: '滤杯 $id',
      filterType: FilterType.v60,
      createdAt: _t0,
      updatedAt: _t(updated),
      deletedAt: deleted == null ? null : _t(deleted),
    );

Equipment _grinder(String id, {int updated = 0, int? deleted}) => Equipment(
      id: id,
      type: EquipmentType.grinder,
      name: '磨豆机 $id',
      createdAt: _t0,
      updatedAt: _t(updated),
      deletedAt: deleted == null ? null : _t(deleted),
    );

Bean _bean(
  String id, {
  String name = '花魁 8.0',
  int updated = 0,
  int? deleted,
  String? estate,
  String? altitude,
  String? station,
  bool isFavorite = false,
}) =>
    Bean(
      id: id,
      name: name,
      roaster: '某某烘焙',
      variety: '原生种',
      origin: '埃塞俄比亚 · 古吉',
      estate: estate,
      altitude: altitude,
      station: station,
      process: '日晒',
      roastLevel: RoastLevel.light,
      flavorNotes: '柑橘、白桃',
      repurchase: Repurchase.yes,
      isFavorite: isFavorite,
      createdAt: _t0,
      updatedAt: _t(updated),
      deletedAt: deleted == null ? null : _t(deleted),
    );

Bag _bag(String id, String beanId, {int updated = 0, int? deleted}) => Bag(
      id: id,
      beanId: beanId,
      weightGrams: 200,
      priceCents: 12800,
      roastDate: '2026-12-01',
      purchaseDate: '2026-12-05',
      purchaseChannel: '淘宝',
      status: BagStatus.drinking,
      openedDate: '2026-12-06',
      createdAt: _t0,
      updatedAt: _t(updated),
      deletedAt: deleted == null ? null : _t(deleted),
    );

BrewPlan _plan(
  String id,
  String beanId, {
  String filterId = 'f1',
  String? grinderId,
  bool current = false,
  int updated = 0,
  int? deleted,
}) =>
    BrewPlan(
      id: id,
      beanId: beanId,
      name: '方案 $id',
      method: 'pourOver',
      filterEquipmentId: filterId,
      grinderEquipmentId: grinderId,
      grindSetting: '22 格',
      doseTenths: 150,
      waterMl: 240,
      waterTempC: 92,
      totalTimeSeconds: 150,
      steps: '闷蒸 30g / 30s',
      isCurrent: current,
      createdAt: _t0,
      updatedAt: _t(updated),
      deletedAt: deleted == null ? null : _t(deleted),
    );

DrinkLog _log(
  String id,
  String beanId, {
  String drunkDate = '2026-12-20',
  int grams = 15,
  int updated = 0,
  int? deleted,
  DateTime? createdAt,
}) =>
    DrinkLog(
      id: id,
      beanId: beanId,
      drunkDate: drunkDate,
      grams: grams,
      createdAt: createdAt ?? _t0,
      updatedAt: _t(updated),
      deletedAt: deleted == null ? null : _t(deleted),
    );

LocalSnapshot _snapshot({
  List<Equipment> equipment = const [],
  List<Bean> beans = const [],
  List<Bag> bags = const [],
  List<BrewPlan> plans = const [],
  List<DrinkLog> logs = const [],
}) {
  return LocalSnapshot(
    equipment: {for (final e in equipment) e.id: e},
    beans: {for (final e in beans) e.id: e},
    bags: {for (final e in bags) e.id: e},
    brewPlans: {for (final e in plans) e.id: e},
    drinkLogs: {for (final e in logs) e.id: e},
  );
}

BackupData _backup({
  List<Equipment> equipment = const [],
  List<Bean> beans = const [],
  List<Bag> bags = const [],
  List<BrewPlan> plans = const [],
  List<DrinkLog> logs = const [],
  int invalidBeans = 0,
  int invalidDrinkLogs = 0,
}) {
  return BackupData(
    equipment: equipment,
    beans: beans,
    bags: bags,
    brewPlans: plans,
    drinkLogs: logs,
    invalidBeans: invalidBeans,
    invalidDrinkLogs: invalidDrinkLogs,
  );
}

void main() {
  final engine = MergeEngine();

  test('导入到空本机：全部新增', () {
    final backup = _backup(
      equipment: [_filter('f1'), _grinder('g1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1')],
      plans: [_plan('p1', 'b1', grinderId: 'g1', current: true)],
    );
    final result = engine.compute(_snapshot(), backup, importTime: _t(0));
    expect(result.equipmentCounters.added, 2);
    expect(result.beanCounters.added, 1);
    expect(result.bagCounters.added, 1);
    expect(result.planCounters.added, 1);
    expect(result.added, 5);
    expect(result.deleted, 0);
    expect(result.skipped, 0);
    expect(result.noChanges, isFalse);
    expect(result.brewPlans['p1']!.isCurrent, isTrue);
  });

  test('重复导入幂等：无变化', () {
    final backup = _backup(
      equipment: [_filter('f1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1')],
      plans: [_plan('p1', 'b1', current: true)],
    );
    final first = engine.compute(_snapshot(), backup, importTime: _t(0));
    final local = LocalSnapshot(
      equipment: first.equipment,
      beans: first.beans,
      bags: first.bags,
      brewPlans: first.brewPlans,
      drinkLogs: first.drinkLogs,
    );
    final second = engine.compute(local, backup, importTime: _t(1));
    expect(second.noChanges, isTrue);
    expect(second.added, 0);
    expect(second.updated, 0);
    expect(second.deleted, 0);
    expect(second.skipped, 0);
  });

  test('本机更新：保留本机并计入跳过', () {
    final local = _snapshot(
      beans: [_bean('b1', name: '本机名', updated: 10)],
      bags: [_bag('bag1', 'b1')],
    );
    final backup = _backup(
      beans: [_bean('b1', name: '备份名', updated: 5)],
      bags: [_bag('bag1', 'b1')],
    );
    final result = engine.compute(local, backup, importTime: _t(0));
    expect(result.beans['b1']!.name, '本机名');
    expect(result.beanCounters.skipped, 1);
    expect(result.beanCounters.updated, 0);
    expect(result.noChanges, isFalse);
  });

  test('备份更新：庄园/海拔/处理站变化随豆款一并覆盖', () {
    final local = _snapshot(
      beans: [_bean('b1', updated: 5, estate: '旧庄园', altitude: '1800m', station: '旧处理站')],
      bags: [_bag('bag1', 'b1')],
    );
    final backup = _backup(
      beans: [_bean('b1', updated: 10, estate: '新庄园', altitude: '2100m', station: '新处理站')],
      bags: [_bag('bag1', 'b1')],
    );
    final result = engine.compute(local, backup, importTime: _t(0));
    final merged = result.beans['b1']!;
    expect(merged.estate, '新庄园');
    expect(merged.altitude, '2100m');
    expect(merged.station, '新处理站');
    expect(result.beanCounters.updated, 1);
    expect(result.beanCounters.skipped, 0);
  });

  test('备份更新：覆盖本机并计入更新', () {
    final local = _snapshot(
      beans: [_bean('b1', name: '旧名', updated: 5)],
      bags: [_bag('bag1', 'b1')],
    );
    final backup = _backup(
      beans: [_bean('b1', name: '新名', updated: 10)],
      bags: [_bag('bag1', 'b1')],
    );
    final result = engine.compute(local, backup, importTime: _t(0));
    expect(result.beans['b1']!.name, '新名');
    expect(result.beanCounters.updated, 1);
    expect(result.beanCounters.skipped, 0);
  });

  test('墓碑不复活：本机已删除、备份较旧有效记录被跳过', () {
    final local = _snapshot(beans: [_bean('b1', updated: 10, deleted: 10)]);
    final backup = _backup(beans: [_bean('b1', updated: 5)]);
    final result = engine.compute(local, backup, importTime: _t(0));
    expect(result.beans['b1']!.deletedAt, isNotNull);
    expect(result.beanCounters.skipped, 1);
    expect(result.beanCounters.added, 0);
  });

  test('非最后一袋删除：只删该袋，豆款保留', () {
    final local = _snapshot(
      equipment: [_filter('f1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1'), _bag('bag2', 'b1')],
      plans: [_plan('p1', 'b1', current: true)],
    );
    final backup = _backup(
      equipment: [_filter('f1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1'), _bag('bag2', 'b1', updated: 10, deleted: 10)],
      plans: [_plan('p1', 'b1', current: true)],
    );
    final result = engine.compute(local, backup, importTime: _t(20));
    expect(result.bags['bag2']!.deletedAt, isNotNull);
    expect(result.bags['bag1']!.deletedAt, isNull);
    expect(result.beans['b1']!.deletedAt, isNull);
    expect(result.bagCounters.deleted, 1);
    expect(result.beanCounters.deleted, 0);
    expect(result.planCounters.deleted, 0);
  });

  test('最后一袋删除：级联软删除豆款与方案', () {
    final local = _snapshot(
      equipment: [_filter('f1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1')],
      plans: [_plan('p1', 'b1', current: true)],
    );
    final backup = _backup(
      equipment: [_filter('f1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1', updated: 10, deleted: 10)],
      plans: [_plan('p1', 'b1', current: true)],
    );
    final result = engine.compute(local, backup, importTime: _t(20));
    expect(result.bags['bag1']!.deletedAt, _t(10));
    expect(result.beans['b1']!.deletedAt, _t(10));
    expect(result.brewPlans['p1']!.deletedAt, _t(10));
    expect(result.bagCounters.deleted, 1);
    expect(result.beanCounters.deleted, 1);
    expect(result.planCounters.deleted, 1);
    expect(result.equipmentCounters.total, 0);
  });

  test('装备删除标记传播：引用它的有效方案一并软删除', () {
    final local = _snapshot(
      equipment: [_filter('f1'), _grinder('g1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1')],
      plans: [_plan('p1', 'b1', grinderId: 'g1', current: true)],
    );
    final backup = _backup(
      equipment: [_filter('f1', updated: 10, deleted: 10), _grinder('g1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1')],
      plans: [_plan('p1', 'b1', grinderId: 'g1', current: true)],
    );
    final result = engine.compute(local, backup, importTime: _t(20));
    expect(result.equipment['f1']!.deletedAt, _t(10));
    expect(result.equipment['g1']!.deletedAt, isNull);
    expect(result.brewPlans['p1']!.deletedAt, _t(10));
    expect(result.equipmentCounters.deleted, 1);
    expect(result.planCounters.deleted, 1);
    expect(result.beanCounters.deleted, 0);
  });

  test('当前常用规范化：只改 isCurrent，不计入计数', () {
    final local = _snapshot(
      equipment: [_filter('f1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1')],
      plans: [
        _plan('p1', 'b1', current: true, updated: 5),
        _plan('p2', 'b1', current: false, updated: 10),
      ],
    );
    final backup = _backup(
      equipment: [_filter('f1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1')],
      plans: [
        _plan('p1', 'b1', current: true, updated: 5),
        _plan('p2', 'b1', current: false, updated: 10),
      ],
    );
    final result = engine.compute(local, backup, importTime: _t(20));
    expect(result.brewPlans['p1']!.isCurrent, isFalse);
    expect(result.brewPlans['p2']!.isCurrent, isTrue);
    expect(result.planCounters.total, 0);
    expect(result.noChanges, isTrue);
  });

  test('引用缺失或类型不匹配：购买袋与方案计入跳过', () {
    final backup = _backup(
      equipment: [_filter('f1')],
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1'), _bag('bag2', 'missing-bean')],
      plans: [
        _plan('p1', 'b1', filterId: 'missing-filter'),
        _plan('p2', 'b1', filterId: 'f1', grinderId: 'f1'),
        _plan('p3', 'missing-bean', filterId: 'f1'),
      ],
    );
    final result = engine.compute(_snapshot(), backup, importTime: _t(0));
    expect(result.bags.keys, ['bag1']);
    expect(result.brewPlans, isEmpty);
    expect(result.bagCounters.added, 1);
    expect(result.bagCounters.skipped, 1);
    expect(result.planCounters.skipped, 3);
    expect(result.beanCounters.added, 1);
    expect(result.equipmentCounters.added, 1);
  });

  test('非法记录计入跳过且使 noChanges 为假', () {
    final backup = _backup(
      beans: [_bean('b1')],
      bags: [_bag('bag1', 'b1')],
      invalidBeans: 1,
    );
    final result = engine.compute(_snapshot(), backup, importTime: _t(0));
    expect(result.invalidTotal, 1);
    expect(result.beanCounters.skipped, 1);
    expect(result.beanCounters.added, 1);
    expect(result.noChanges, isFalse);
  });

  test('本机独有记录保留', () {
    final local = _snapshot(
      equipment: [_filter('f1')],
      beans: [_bean('local-only', updated: 0)],
      bags: [_bag('local-bag', 'local-only')],
    );
    final backup = _backup(
      equipment: [_filter('f1')],
      beans: [_bean('backup-only')],
      bags: [_bag('backup-bag', 'backup-only')],
    );
    final result = engine.compute(local, backup, importTime: _t(0));
    expect(result.beans.keys, containsAll(['local-only', 'backup-only']));
    expect(result.bags.keys, containsAll(['local-bag', 'backup-bag']));
    expect(result.beanCounters.added, 1);
    expect(result.beanCounters.deleted, 0);
    expect(result.bagCounters.added, 1);
  });

  group('饮用记录合并', () {
    test('导入到空本机：新增记录并计入饮用记录计数与合并后预计', () {
      final backup = _backup(
        equipment: [_filter('f1')],
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        plans: [_plan('p1', 'b1', current: true)],
        logs: [_log('l1', 'b1'), _log('l2', 'b1', grams: 18, createdAt: _t(1))],
      );
      final result = engine.compute(_snapshot(), backup, importTime: _t(0));
      expect(result.drinkLogs.keys, containsAll(['l1', 'l2']));
      expect(result.drinkLogCounters.added, 2);
      expect(result.added, 6);
      expect(result.finalDrinkLogCount, 2);
      expect(result.finalEquipmentCount, 1);
      expect(result.finalBeanCount, 1);
      expect(result.finalBagCount, 1);
      expect(result.finalPlanCount, 1);
      expect(result.hasWrites, isTrue);
    });

    test('重复导入幂等：饮用记录无变化', () {
      final backup = _backup(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1')],
      );
      final first = engine.compute(_snapshot(), backup, importTime: _t(0));
      final local = LocalSnapshot(
        equipment: first.equipment,
        beans: first.beans,
        bags: first.bags,
        brewPlans: first.brewPlans,
        drinkLogs: first.drinkLogs,
      );
      final second = engine.compute(local, backup, importTime: _t(1));
      expect(second.noChanges, isTrue);
      expect(second.drinkLogCounters.total, 0);
    });

    test('本机无该 id 的墓碑只写入删除标记并计入跳过', () {
      final backup = _backup(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', updated: 10, deleted: 10)],
      );
      final result = engine.compute(_snapshot(), backup, importTime: _t(0));
      expect(result.drinkLogs['l1']!.isDeleted, isTrue);
      expect(result.drinkLogCounters.skipped, 1);
      expect(result.drinkLogCounters.added, 0);
      expect(result.finalDrinkLogCount, 0);
    });

    test('备份较新未删除：更新', () {
      final local = _snapshot(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', grams: 15, updated: 0)],
      );
      final backup = _backup(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', grams: 20, updated: 5)],
      );
      final result = engine.compute(local, backup, importTime: _t(0));
      expect(result.drinkLogs['l1']!.grams, 20);
      expect(result.drinkLogCounters.updated, 1);
    });

    test('备份较新且带删除标记：删除本机有效记录', () {
      final local = _snapshot(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', updated: 0)],
      );
      final backup = _backup(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', updated: 10, deleted: 10)],
      );
      final result = engine.compute(local, backup, importTime: _t(0));
      expect(result.drinkLogs['l1']!.isDeleted, isTrue);
      expect(result.drinkLogCounters.deleted, 1);
      expect(result.finalDrinkLogCount, 0);
    });

    test('本机较新或较旧的未删除备份不会复活已删除记录', () {
      final local = _snapshot(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', updated: 10, deleted: 10)],
      );
      final backup = _backup(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', updated: 0)],
      );
      final result = engine.compute(local, backup, importTime: _t(0));
      expect(result.drinkLogs['l1']!.isDeleted, isTrue);
      expect(result.drinkLogCounters.skipped, 1);
    });

    test('本机较新：保留本机并计入跳过', () {
      final local = _snapshot(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', grams: 18, updated: 10)],
      );
      final backup = _backup(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1', grams: 15, updated: 0)],
      );
      final result = engine.compute(local, backup, importTime: _t(0));
      expect(result.drinkLogs['l1']!.grams, 18);
      expect(result.drinkLogCounters.skipped, 1);
      expect(result.drinkLogCounters.updated, 0);
    });

    test('beanId 不存在于合并后豆款集合：跳过；指向软删除豆款墓碑：正常合并', () {
      final backup = _backup(
        beans: [_bean('b-del', updated: 10, deleted: 10)],
        bags: [_bag('bag1', 'b-del', deleted: 10)],
        logs: [
          _log('l-ok', 'b-del'),
          _log('l-orphan', 'missing-bean'),
        ],
      );
      final result = engine.compute(_snapshot(), backup, importTime: _t(0));
      expect(result.drinkLogs.containsKey('l-ok'), isTrue);
      expect(result.drinkLogs.containsKey('l-orphan'), isFalse);
      expect(result.drinkLogCounters.added, 1);
      expect(result.drinkLogCounters.skipped, 1);
    });

    test('非法饮用记录计入跳过，不阻断其余记录', () {
      final backup = _backup(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1')],
        invalidDrinkLogs: 2,
      );
      final result = engine.compute(_snapshot(), backup, importTime: _t(0));
      expect(result.drinkLogCounters.skipped, 2);
      expect(result.drinkLogCounters.added, 1);
      expect(result.invalidTotal, 2);
      expect(result.noChanges, isFalse);
    });

    test('无袋豆款修复不修改、不软删除饮用记录', () {
      final local = _snapshot(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1')],
      );
      final backup = _backup(
        beans: [_bean('b1', updated: 5)],
        bags: [_bag('bag1', 'b1', updated: 10, deleted: 10)],
      );
      final result = engine.compute(local, backup, importTime: _t(0));
      expect(result.beans['b1']!.isDeleted, isTrue);
      expect(result.drinkLogs['l1']!.isDeleted, isFalse);
      expect(result.drinkLogCounters.deleted, 0);
      expect(result.finalDrinkLogCount, 1);
    });

    test('仅饮用记录有变化时 hasWrites 为真', () {
      final local = _snapshot(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
      );
      final backup = _backup(
        beans: [_bean('b1')],
        bags: [_bag('bag1', 'b1')],
        logs: [_log('l1', 'b1')],
      );
      final result = engine.compute(local, backup, importTime: _t(0));
      expect(result.hasWrites, isTrue);
      expect(result.equipmentCounters.total, 0);
      expect(result.drinkLogCounters.added, 1);
    });
  });

  group('喜爱标记合并', () {
    test('备份较新且仅 isFavorite 不同：更新并覆盖喜爱', () {
      final local = _snapshot(
        beans: [_bean('b1', updated: 5, isFavorite: false)],
        bags: [_bag('bag1', 'b1')],
      );
      final backup = _backup(
        beans: [_bean('b1', updated: 10, isFavorite: true)],
        bags: [_bag('bag1', 'b1')],
      );
      final result = engine.compute(local, backup, importTime: _t(20));
      expect(result.beans['b1']!.isFavorite, isTrue);
      expect(result.beanCounters.updated, 1);
      expect(result.beanCounters.skipped, 0);
    });

    test('本机较新（本机已收藏、旧备份未收藏）：保留本机并计入跳过', () {
      final local = _snapshot(
        beans: [_bean('b1', updated: 10, isFavorite: true)],
        bags: [_bag('bag1', 'b1')],
      );
      final backup = _backup(
        beans: [_bean('b1', updated: 5, isFavorite: false)],
        bags: [_bag('bag1', 'b1')],
      );
      final result = engine.compute(local, backup, importTime: _t(20));
      expect(result.beans['b1']!.isFavorite, isTrue);
      expect(result.beanCounters.skipped, 1);
      expect(result.beanCounters.updated, 0);
    });

    test('内容与时间相同：unchanged，无变化', () {
      final local = _snapshot(
        beans: [_bean('b1', isFavorite: true)],
        bags: [_bag('bag1', 'b1')],
      );
      final backup = _backup(
        beans: [_bean('b1', isFavorite: true)],
        bags: [_bag('bag1', 'b1')],
      );
      final result = engine.compute(local, backup, importTime: _t(0));
      expect(result.noChanges, isTrue);
      expect(result.beans['b1']!.isFavorite, isTrue);
    });

    test('新增豆款带 isFavorite: true 合并后保留', () {
      final backup = _backup(
        beans: [_bean('b1', isFavorite: true)],
        bags: [_bag('bag1', 'b1')],
      );
      final result = engine.compute(_snapshot(), backup, importTime: _t(0));
      expect(result.beans['b1']!.isFavorite, isTrue);
      expect(result.beanCounters.added, 1);
    });

    test('无袋豆款修复软删除时保留 isFavorite', () {
      final local = _snapshot(
        beans: [_bean('b1', isFavorite: true)],
        bags: [_bag('bag1', 'b1')],
      );
      final backup = _backup(
        beans: [_bean('b1', isFavorite: true)],
        bags: [_bag('bag1', 'b1', updated: 10, deleted: 10)],
      );
      final result = engine.compute(local, backup, importTime: _t(20));
      expect(result.beans['b1']!.isDeleted, isTrue);
      expect(result.beans['b1']!.isFavorite, isTrue);
      expect(result.beanCounters.deleted, 1);
    });
  });
}
