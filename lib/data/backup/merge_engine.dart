import '../../core/constants.dart';
import '../models/bag.dart';
import '../models/bean.dart';
import '../models/brew_plan.dart';
import '../models/drink_log.dart';
import '../models/equipment.dart';
import 'backup_dto.dart';

/// 本机全量快照（含软删除，按 id 索引）。
class LocalSnapshot {
  const LocalSnapshot({
    required this.equipment,
    required this.beans,
    required this.bags,
    required this.brewPlans,
    required this.drinkLogs,
  });

  final Map<String, Equipment> equipment;
  final Map<String, Bean> beans;
  final Map<String, Bag> bags;
  final Map<String, BrewPlan> brewPlans;
  final Map<String, DrinkLog> drinkLogs;
}

class MergeCounters {
  int added = 0;
  int updated = 0;
  int deleted = 0;
  int skipped = 0;

  int get total => added + updated + deleted + skipped;

  Map<String, int> toMap() => {
        'added': added,
        'updated': updated,
        'deleted': deleted,
        'skipped': skipped,
      };
}

enum _Origin { added, updated, deleted, skipped, unchanged }

class MergeResult {
  MergeResult({
    required this.equipment,
    required this.beans,
    required this.bags,
    required this.brewPlans,
    required this.drinkLogs,
    required this.equipmentCounters,
    required this.beanCounters,
    required this.bagCounters,
    required this.planCounters,
    required this.drinkLogCounters,
    required this.invalidTotal,
  });

  final Map<String, Equipment> equipment;
  final Map<String, Bean> beans;
  final Map<String, Bag> bags;
  final Map<String, BrewPlan> brewPlans;
  final Map<String, DrinkLog> drinkLogs;
  final MergeCounters equipmentCounters;
  final MergeCounters beanCounters;
  final MergeCounters bagCounters;
  final MergeCounters planCounters;
  final MergeCounters drinkLogCounters;
  final int invalidTotal;

  int get added =>
      equipmentCounters.added +
      beanCounters.added +
      bagCounters.added +
      planCounters.added +
      drinkLogCounters.added;
  int get updated =>
      equipmentCounters.updated +
      beanCounters.updated +
      bagCounters.updated +
      planCounters.updated +
      drinkLogCounters.updated;
  int get deleted =>
      equipmentCounters.deleted +
      beanCounters.deleted +
      bagCounters.deleted +
      planCounters.deleted +
      drinkLogCounters.deleted;
  int get skipped =>
      equipmentCounters.skipped +
      beanCounters.skipped +
      bagCounters.skipped +
      planCounters.skipped +
      drinkLogCounters.skipped;

  /// 预览页「备份与本机数据一致，无需导入」判定。
  bool get noChanges => added == 0 && updated == 0 && deleted == 0 && skipped == 0 && invalidTotal == 0;

  bool get hasWrites {
    if (equipmentCounters.total > 0 || beanCounters.total > 0) return true;
    if (bagCounters.total > 0 || planCounters.total > 0) return true;
    if (drinkLogCounters.total > 0) return true;
    return false;
  }

  /// 合并后预计（本机）有效记录数（P11 摘要，仅统计未删除记录）。
  int get finalEquipmentCount => equipment.values.where((e) => e.deletedAt == null).length;
  int get finalBeanCount => beans.values.where((e) => e.deletedAt == null).length;
  int get finalBagCount => bags.values.where((e) => e.deletedAt == null).length;
  int get finalPlanCount => brewPlans.values.where((e) => e.deletedAt == null).length;
  int get finalDrinkLogCount => drinkLogs.values.where((e) => e.deletedAt == null).length;
}

/// 内存合并引擎（PRD 6.9 / 技术方案 5.5）。
class MergeEngine {
  MergeResult compute(
    LocalSnapshot local,
    BackupData backup, {
    DateTime? importTime,
  }) {
    final now = (importTime ?? DateTime.now()).toUtc();
    final equipment = Map<String, Equipment>.from(local.equipment);
    final beans = Map<String, Bean>.from(local.beans);
    final bags = Map<String, Bag>.from(local.bags);
    final plans = Map<String, BrewPlan>.from(local.brewPlans);
    final logs = Map<String, DrinkLog>.from(local.drinkLogs);

    final eqOrigins = <String, _Origin>{};
    final beanOrigins = <String, _Origin>{};
    final bagOrigins = <String, _Origin>{};
    final planOrigins = <String, _Origin>{};
    final logOrigins = <String, _Origin>{};

    // 1. 合并装备
    for (final b in backup.equipment) {
      _mergeOne<Equipment>(
        localMap: local.equipment,
        state: equipment,
        backup: b,
        idOf: (e) => e.id,
        updatedAtOf: (e) => e.updatedAt,
        deletedAtOf: (e) => e.deletedAt,
        sameContent: (a, b) => _sameMap(a.toMap(), b.toMap()),
        origins: eqOrigins,
      );
    }

    // 2. 合并豆款
    for (final b in backup.beans) {
      _mergeOne<Bean>(
        localMap: local.beans,
        state: beans,
        backup: b,
        idOf: (e) => e.id,
        updatedAtOf: (e) => e.updatedAt,
        deletedAtOf: (e) => e.deletedAt,
        sameContent: (a, b) => _sameMap(a.toMap(), b.toMap()),
        origins: beanOrigins,
      );
    }

    // 3. 合并购买袋（beanId 必须存在于合并后的豆款记录，含墓碑）
    var bagOrphans = 0;
    for (final b in backup.bags) {
      if (!beans.containsKey(b.beanId)) {
        bagOrphans++;
        continue;
      }
      _mergeOne<Bag>(
        localMap: local.bags,
        state: bags,
        backup: b,
        idOf: (e) => e.id,
        updatedAtOf: (e) => e.updatedAt,
        deletedAtOf: (e) => e.deletedAt,
        sameContent: (a, b) => _sameMap(a.toMap(), b.toMap()),
        origins: bagOrigins,
      );
    }

    // 4. 合并冲煮方案（beanId / 装备引用必须存在且类型匹配，含墓碑）
    var planOrphans = 0;
    for (final p in backup.brewPlans) {
      if (!beans.containsKey(p.beanId)) {
        planOrphans++;
        continue;
      }
      final filterEq = equipment[p.filterEquipmentId];
      if (filterEq == null || filterEq.type != EquipmentType.filter) {
        planOrphans++;
        continue;
      }
      if (p.grinderEquipmentId != null) {
        final grinderEq = equipment[p.grinderEquipmentId];
        if (grinderEq == null || grinderEq.type != EquipmentType.grinder) {
          planOrphans++;
          continue;
        }
      }
      _mergeOne<BrewPlan>(
        localMap: local.brewPlans,
        state: plans,
        backup: p,
        idOf: (e) => e.id,
        updatedAtOf: (e) => e.updatedAt,
        deletedAtOf: (e) => e.deletedAt,
        sameContent: _samePlanContent,
        origins: planOrigins,
      );
    }

    // 5. 合并饮用记录（beanId 必须存在于合并后的豆款记录，含墓碑）
    // bagId 归一化：指向不存在（含墓碑）或跨豆款的购买袋 → 置 null 后参与合并与比较。
    var logOrphans = 0;
    for (final raw in backup.drinkLogs) {
      if (!beans.containsKey(raw.beanId)) {
        logOrphans++;
        continue;
      }
      var l = raw;
      if (l.bagId != null) {
        final bag = bags[l.bagId];
        if (bag == null || bag.beanId != l.beanId) {
          l = l.copyWith(clearBagId: true);
        }
      }
      _mergeOne<DrinkLog>(
        localMap: local.drinkLogs,
        state: logs,
        backup: l,
        idOf: (e) => e.id,
        updatedAtOf: (e) => e.updatedAt,
        deletedAtOf: (e) => e.deletedAt,
        sameContent: (a, b) => _sameMap(a.toMap(), b.toMap()),
        origins: logOrigins,
      );
    }

    // 6. 装备引用修复：有效方案引用已软删除装备 → 方案一并软删除
    for (final entry in plans.entries.toList()) {
      final p = entry.value;
      if (p.deletedAt != null) continue;
      final deletedTimes = <DateTime>[];
      final filterEq = equipment[p.filterEquipmentId];
      if (filterEq != null && filterEq.deletedAt != null) {
        deletedTimes.add(filterEq.deletedAt!);
      }
      if (p.grinderEquipmentId != null) {
        final grinderEq = equipment[p.grinderEquipmentId];
        if (grinderEq != null && grinderEq.deletedAt != null) {
          deletedTimes.add(grinderEq.deletedAt!);
        }
      }
      if (deletedTimes.isEmpty) continue;
      deletedTimes.sort();
      final t = deletedTimes.last;
      plans[entry.key] = p.copyWith(deletedAt: t, updatedAt: t);
    }

    // 7. 当前常用规范化：每个豆款的有效方案中保留唯一当前常用，不改 updatedAt
    final plansByBean = <String, List<BrewPlan>>{};
    for (final p in plans.values) {
      if (p.deletedAt != null) continue;
      plansByBean.putIfAbsent(p.beanId, () => []).add(p);
    }
    for (final group in plansByBean.values) {
      if (group.isEmpty) continue;
      group.sort((a, b) {
        final c = b.updatedAt.compareTo(a.updatedAt);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
      final latestId = group.first.id;
      for (final p in group) {
        final shouldBeCurrent = p.id == latestId;
        if (p.isCurrent != shouldBeCurrent) {
          plans[p.id] = p.copyWith(isCurrent: shouldBeCurrent);
        }
      }
    }

    // 8. 无袋豆款修复：有效豆款名下没有任何有效购买袋 → 豆款与其有效方案一并软删除
    //    不修改、不软删除引用这些豆款的饮用记录。
    for (final entry in beans.entries.toList()) {
      final bean = entry.value;
      if (bean.deletedAt != null) continue;
      final hasValidBag = bags.values.any((b) => b.beanId == bean.id && b.deletedAt == null);
      if (hasValidBag) continue;
      final beanBags = bags.values.where((b) => b.beanId == bean.id).toList();
      DateTime t;
      if (beanBags.isEmpty) {
        t = now;
      } else {
        beanBags.sort((a, b) => a.deletedAt!.compareTo(b.deletedAt!));
        t = beanBags.last.deletedAt!;
      }
      beans[entry.key] = bean.copyWith(deletedAt: t, updatedAt: t);
      for (final pe in plans.entries.toList()) {
        final p = pe.value;
        if (p.beanId != bean.id || p.deletedAt != null) continue;
        plans[pe.key] = p.copyWith(deletedAt: t, updatedAt: t);
      }
    }

    // 9. 计数
    final eqCounters = _count<Equipment>(
      localMap: local.equipment,
      state: equipment,
      origins: eqOrigins,
      deletedAtOf: (e) => e.deletedAt,
      invalid: backup.invalidEquipment,
    );
    final beanCounters = _count<Bean>(
      localMap: local.beans,
      state: beans,
      origins: beanOrigins,
      deletedAtOf: (e) => e.deletedAt,
      invalid: backup.invalidBeans,
    );
    final bagCounters = _count<Bag>(
      localMap: local.bags,
      state: bags,
      origins: bagOrigins,
      deletedAtOf: (e) => e.deletedAt,
      invalid: backup.invalidBags,
    )..skipped += bagOrphans;
    final planCounters = _count<BrewPlan>(
      localMap: local.brewPlans,
      state: plans,
      origins: planOrigins,
      deletedAtOf: (e) => e.deletedAt,
      invalid: backup.invalidPlans,
    )..skipped += planOrphans;
    final logCounters = _count<DrinkLog>(
      localMap: local.drinkLogs,
      state: logs,
      origins: logOrigins,
      deletedAtOf: (e) => e.deletedAt,
      invalid: backup.invalidDrinkLogs,
    )..skipped += logOrphans;

    return MergeResult(
      equipment: equipment,
      beans: beans,
      bags: bags,
      brewPlans: plans,
      drinkLogs: logs,
      equipmentCounters: eqCounters,
      beanCounters: beanCounters,
      bagCounters: bagCounters,
      planCounters: planCounters,
      drinkLogCounters: logCounters,
      invalidTotal: backup.invalidTotal,
    );
  }

  void _mergeOne<T>({
    required Map<String, T> localMap,
    required Map<String, T> state,
    required T backup,
    required String Function(T) idOf,
    required DateTime Function(T) updatedAtOf,
    required DateTime? Function(T) deletedAtOf,
    required bool Function(T a, T b) sameContent,
    required Map<String, _Origin> origins,
  }) {
    final id = idOf(backup);
    final local = localMap[id];
    if (local == null) {
      state[id] = backup;
      origins[id] = deletedAtOf(backup) == null ? _Origin.added : _Origin.skipped;
      return;
    }
    final backupTime = updatedAtOf(backup);
    final localTime = updatedAtOf(local);
    if (backupTime.isAfter(localTime)) {
      state[id] = backup;
      if (deletedAtOf(backup) != null && deletedAtOf(local) == null) {
        origins[id] = _Origin.deleted;
      } else {
        origins[id] = _Origin.updated;
      }
      return;
    }
    // 本机更新或时间相同：保留本机。
    if (backupTime.isAtSameMomentAs(localTime) && sameContent(local, backup)) {
      origins[id] = _Origin.unchanged;
    } else {
      origins[id] = _Origin.skipped;
    }
  }

  MergeCounters _count<T>({
    required Map<String, T> localMap,
    required Map<String, T> state,
    required Map<String, _Origin> origins,
    required DateTime? Function(T) deletedAtOf,
    required int invalid,
  }) {
    final c = MergeCounters()..skipped = invalid;
    for (final entry in origins.entries) {
      final id = entry.key;
      final origin = entry.value;
      final local = localMap[id];
      final finalRec = state[id];
      if (finalRec == null) continue;
      final localDeleted = local != null && deletedAtOf(local) != null;
      final finalDeleted = deletedAtOf(finalRec) != null;
      final localValid = local != null && deletedAtOf(local) == null;

      switch (origin) {
        case _Origin.unchanged:
          // 规范化仅改 isCurrent 不计入；被修复步骤删除的本机有效记录计入删除。
          if (localValid && finalDeleted) c.deleted++;
          break;
        case _Origin.added:
          if (finalDeleted) {
            c.skipped++;
          } else {
            c.added++;
          }
          break;
        case _Origin.deleted:
          c.deleted++;
          break;
        case _Origin.updated:
          if (finalDeleted) {
            if (localDeleted) {
              c.updated++;
            } else {
              c.deleted++;
            }
          } else {
            c.updated++;
          }
          break;
        case _Origin.skipped:
          if (localValid && finalDeleted) {
            c.deleted++;
          } else {
            c.skipped++;
          }
          break;
      }
    }
    return c;
  }

  bool _sameMap(Map<String, Object?> a, Map<String, Object?> b) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || a[k] != b[k]) return false;
    }
    return true;
  }

  bool _samePlanContent(BrewPlan a, BrewPlan b) {
    final ma = Map<String, Object?>.from(a.toMap())..remove('is_current');
    final mb = Map<String, Object?>.from(b.toMap())..remove('is_current');
    return _sameMap(ma, mb);
  }
}
