import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/normalize.dart';
import '../../core/result.dart';
import '../db/app_database.dart';
import '../models/bean_detail.dart';
import '../models/brew_plan.dart';
import '../models/drafts.dart';

class PlanRepository {
  PlanRepository(this._db);
  final AppDatabase _db;

  static const _uuid = Uuid();

  Future<List<PlanView>> listPlansForBean(String beanId) async {
    final rows = await _db.db.rawQuery('''
SELECT p.*, fe.name AS filter_name, fe.filter_type AS filter_type, ge.name AS grinder_name
FROM brew_plans p
LEFT JOIN equipment fe ON fe.id = p.filter_equipment_id
LEFT JOIN equipment ge ON ge.id = p.grinder_equipment_id
WHERE p.bean_id = ? AND p.deleted_at IS NULL
ORDER BY p.is_current DESC, p.updated_at DESC
''', [beanId]);
    return rows.map(_mapPlanView).toList();
  }

  Future<PlanView?> getPlanView(String planId) async {
    final rows = await _db.db.rawQuery('''
SELECT p.*, fe.name AS filter_name, fe.filter_type AS filter_type, ge.name AS grinder_name
FROM brew_plans p
LEFT JOIN equipment fe ON fe.id = p.filter_equipment_id
LEFT JOIN equipment ge ON ge.id = p.grinder_equipment_id
WHERE p.id = ?
LIMIT 1
''', [planId]);
    if (rows.isEmpty) return null;
    return _mapPlanView(rows.first);
  }

  PlanView _mapPlanView(Map<String, Object?> r) => PlanView(
        plan: BrewPlan.fromMap(r),
        filterName: (r['filter_name'] as String?) ?? '',
        filterType: FilterType.tryFromCode(r['filter_type'] as String?) ?? FilterType.other,
        grinderName: r['grinder_name'] as String?,
      );

  Future<BrewPlan?> getPlan(String planId) async {
    final rows = await _db.db.query(
      'brew_plans',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [planId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return BrewPlan.fromMap(rows.first);
  }

  Future<int> countValidForBean(String beanId) async {
    final rows = await _db.db.rawQuery(
      'SELECT COUNT(*) AS c FROM brew_plans WHERE bean_id = ? AND deleted_at IS NULL',
      [beanId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 新增或编辑方案；新增时若豆款此前无有效方案则设为当前常用。
  Future<BrewPlan> savePlan({
    String? planId,
    required String beanId,
    required PlanDraft draft,
  }) async {
    return _db.transaction((txn) async {
      final now = DateTime.now().toUtc();
      final key = planKey(beanId, draft.name);
      final validRows = await txn.query(
        'brew_plans',
        where: 'bean_id = ? AND deleted_at IS NULL',
        whereArgs: [beanId],
      );
      for (final row in validRows) {
        final e = BrewPlan.fromMap(row);
        if (e.id != planId && planKey(e.beanId, e.name) == key) {
          throw ValidationException('该豆款下已有同名方案');
        }
      }

      final filterRows = await txn.query(
        'equipment',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [draft.filterEquipmentId],
        limit: 1,
      );
      if (filterRows.isEmpty) throw ValidationException('请选择滤杯');
      if (draft.grinderEquipmentId != null) {
        final grinderRows = await txn.query(
          'equipment',
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: [draft.grinderEquipmentId],
          limit: 1,
        );
        if (grinderRows.isEmpty) throw ValidationException('所选磨豆机不存在');
      }

      if (planId == null) {
        final plan = BrewPlan(
          id: _uuid.v4(),
          beanId: beanId,
          name: draft.name.trim(),
          method: 'pourOver',
          filterEquipmentId: draft.filterEquipmentId,
          grinderEquipmentId: draft.grinderEquipmentId,
          grindSetting: draft.grindSetting.trim(),
          doseTenths: draft.doseTenths,
          waterMl: draft.waterMl,
          waterTempC: draft.waterTempC,
          totalTimeSeconds: draft.totalTimeSeconds,
          steps: _blankToNull(draft.steps),
          notes: _blankToNull(draft.notes),
          isCurrent: validRows.isEmpty,
          createdAt: now,
          updatedAt: now,
        );
        await txn.insert('brew_plans', plan.toMap());
        return plan;
      }

      final existingRows = await txn.query(
        'brew_plans',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [planId],
        limit: 1,
      );
      if (existingRows.isEmpty) throw ValidationException('方案不存在');
      final current = BrewPlan.fromMap(existingRows.first);
      final updated = BrewPlan(
        id: current.id,
        beanId: current.beanId,
        name: draft.name.trim(),
        method: 'pourOver',
        filterEquipmentId: draft.filterEquipmentId,
        grinderEquipmentId: draft.grinderEquipmentId,
        grindSetting: draft.grindSetting.trim(),
        doseTenths: draft.doseTenths,
        waterMl: draft.waterMl,
        waterTempC: draft.waterTempC,
        totalTimeSeconds: draft.totalTimeSeconds,
        steps: _blankToNull(draft.steps),
        notes: _blankToNull(draft.notes),
        isCurrent: current.isCurrent,
        createdAt: current.createdAt,
        updatedAt: now,
      );
      await txn.update('brew_plans', updated.toMap(), where: 'id = ?', whereArgs: [planId]);
      return updated;
    });
  }

  /// 设为当前常用：原当前方案取消并同步更新时间。
  Future<void> setCurrent(String planId) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'brew_plans',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [planId],
        limit: 1,
      );
      if (rows.isEmpty) throw ValidationException('方案不存在');
      final target = BrewPlan.fromMap(rows.first);
      if (target.isCurrent) return;
      final nowIso = utcIso(DateTime.now().toUtc());
      await txn.update(
        'brew_plans',
        {'is_current': 0, 'updated_at': nowIso},
        where: 'bean_id = ? AND deleted_at IS NULL AND is_current = 1 AND id <> ?',
        whereArgs: [target.beanId, planId],
      );
      await txn.update(
        'brew_plans',
        {'is_current': 1, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [planId],
      );
    });
  }

  /// 删除方案；若删除当前常用且有剩余方案，由最近调整的一套接替。
  Future<void> deletePlan(String planId) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'brew_plans',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [planId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final target = BrewPlan.fromMap(rows.first);
      final now = DateTime.now().toUtc();
      final nowIso = utcIso(now);
      await txn.update(
        'brew_plans',
        {'deleted_at': nowIso, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [planId],
      );
      if (!target.isCurrent) return;
      final rest = await txn.query(
        'brew_plans',
        where: 'bean_id = ? AND deleted_at IS NULL',
        whereArgs: [target.beanId],
        orderBy: 'updated_at DESC, id ASC',
        limit: 1,
      );
      if (rest.isEmpty) return;
      final successor = BrewPlan.fromMap(rest.first);
      await txn.update(
        'brew_plans',
        {'is_current': 1, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [successor.id],
      );
    });
  }

  String? _blankToNull(String? v) {
    if (v == null) return null;
    final s = v.trim();
    return s.isEmpty ? null : s;
  }
}
