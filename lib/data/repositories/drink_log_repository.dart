import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/result.dart';
import '../../core/validators.dart';
import '../db/app_database.dart';
import '../models/drink_log.dart';

/// 饮用记录与「在喝咖啡豆」查询、写入、软删除（技术方案 4.5）。
class DrinkLogRepository {
  DrinkLogRepository(this._db);
  final AppDatabase _db;

  static const _uuid = Uuid();

  static const String _selectMonthLogs = '''
SELECT
  d.id, d.bean_id, d.drunk_date, d.grams, d.created_at, d.updated_at, d.deleted_at,
  bn.id         AS bean_row_id,
  bn.name       AS bean_name,
  bn.roaster    AS bean_roaster,
  bn.origin     AS bean_origin,
  bn.deleted_at AS bean_deleted_at
FROM drink_logs d
LEFT JOIN beans bn ON bn.id = d.bean_id
WHERE d.deleted_at IS NULL
  AND d.drunk_date >= ? AND d.drunk_date < ?
ORDER BY d.drunk_date ASC, d.created_at ASC, d.id ASC
''';

  static const String _selectDrinkingBeans = '''
SELECT * FROM (
  SELECT
    bn.id AS bean_id,
    bn.name AS name,
    bn.roaster AS roaster,
    bn.created_at AS created_at,
    (SELECT COUNT(*) FROM bags b
       WHERE b.bean_id = bn.id AND b.deleted_at IS NULL AND b.status = 'drinking') AS drinking_count,
    (SELECT MAX(b.opened_date) FROM bags b
       WHERE b.bean_id = bn.id AND b.deleted_at IS NULL AND b.status = 'drinking') AS latest_opened,
    (SELECT p.dose_tenths FROM brew_plans p
       WHERE p.bean_id = bn.id AND p.is_current = 1 AND p.deleted_at IS NULL
       ORDER BY p.updated_at DESC, p.id ASC LIMIT 1) AS dose_tenths,
    (SELECT p.name FROM brew_plans p
       WHERE p.bean_id = bn.id AND p.is_current = 1 AND p.deleted_at IS NULL
       ORDER BY p.updated_at DESC, p.id ASC LIMIT 1) AS plan_name
  FROM beans bn
  WHERE bn.deleted_at IS NULL
    AND EXISTS (
      SELECT 1 FROM bags b
      WHERE b.bean_id = bn.id AND b.deleted_at IS NULL AND b.status = 'drinking'
    )
)
ORDER BY
  CASE WHEN latest_opened IS NULL THEN 1 ELSE 0 END,
  latest_opened DESC,
  name COLLATE NOCASE ASC,
  created_at ASC
''';

  /// 按月读取有效记录（`LEFT JOIN beans`）并聚合小计。
  Future<MonthDrinkLogs> monthLogs(DateTime month) async {
    final (start, end) = monthRange(month);
    final rows = await _db.db.rawQuery(_selectMonthLogs, [start, end]);
    final byDate = <String, List<DrinkLogView>>{};
    final beanIds = <String>{};
    var totalGrams = 0;
    for (final r in rows) {
      final log = DrinkLog.fromMap(r);
      final beanRowId = r['bean_row_id'] as String?;
      final beanDeletedAt = r['bean_deleted_at'] as String?;
      final view = DrinkLogView(
        log: log,
        beanName: (r['bean_name'] as String?) ?? '未知豆款',
        roaster: (r['bean_roaster'] as String?) ?? '',
        origin: r['bean_origin'] as String?,
        beanRemoved: beanRowId == null || beanDeletedAt != null,
      );
      byDate.putIfAbsent(log.drunkDate, () => []).add(view);
      totalGrams += log.grams;
      beanIds.add(log.beanId);
    }
    return MonthDrinkLogs(
      month: DateTime(month.year, month.month, 1),
      byDate: byDate,
      recordCount: rows.length,
      dayCount: byDate.length,
      totalGrams: totalGrams,
      beanCount: beanIds.length,
    );
  }

  /// 按 id 读取单条有效记录。
  Future<DrinkLog?> findValidById(String id) async {
    final rows = await _db.db.query(
      'drink_logs',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DrinkLog.fromMap(rows.first);
  }

  /// 新增记录：校验克数、日期与豆款在喝状态。
  Future<DrinkLog> addLog({
    required String beanId,
    required String drunkDate,
    required int grams,
  }) async {
    _validateGrams(grams);
    _validateDate(drunkDate);
    return _db.transaction((txn) async {
      final drinking = await _isDrinkingBean(txn, beanId);
      if (!drinking) throw ValidationException('该豆款已不在喝，请重新选择');
      final now = DateTime.now().toUtc();
      final log = DrinkLog(
        id: _uuid.v4(),
        beanId: beanId,
        drunkDate: drunkDate,
        grams: grams,
        createdAt: now,
        updatedAt: now,
      );
      await txn.insert('drink_logs', log.toMap());
      return log;
    });
  }

  /// 编辑记录：豆款未改时不校验在喝状态；改选豆款须为新在喝豆款。
  Future<DrinkLog> updateLog(
    String id, {
    required String beanId,
    required String drunkDate,
    required int grams,
  }) async {
    _validateGrams(grams);
    _validateDate(drunkDate);
    return _db.transaction((txn) async {
      final rows = await txn.query(
        'drink_logs',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw ValidationException('记录不存在');
      final current = DrinkLog.fromMap(rows.first);
      if (beanId != current.beanId) {
        final drinking = await _isDrinkingBean(txn, beanId);
        if (!drinking) throw ValidationException('该豆款已不在喝，请重新选择');
      }
      final updated = current.copyWith(
        beanId: beanId,
        drunkDate: drunkDate,
        grams: grams,
        updatedAt: DateTime.now().toUtc(),
      );
      await txn.update('drink_logs', updated.toMap(), where: 'id = ?', whereArgs: [id]);
      return updated;
    });
  }

  /// 软删除记录；记录不存在或已删除抛 `ValidationException('记录不存在')`。
  Future<void> softDelete(String id) async {
    await _db.transaction((txn) async {
      final now = utcIso(DateTime.now().toUtc());
      final count = await txn.update(
        'drink_logs',
        {'deleted_at': now, 'updated_at': now},
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      if (count == 0) throw ValidationException('记录不存在');
    });
  }

  /// 在喝豆款列表（有效豆款且至少有一袋有效「在喝」购买袋）。
  Future<List<DrinkingBeanOption>> listDrinkingBeans() async {
    final rows = await _db.db.rawQuery(_selectDrinkingBeans);
    return [
      for (final r in rows)
        DrinkingBeanOption(
          beanId: r['bean_id'] as String,
          name: r['name'] as String,
          roaster: r['roaster'] as String,
          drinkingBagCount: ((r['drinking_count'] as num?) ?? 0).toInt(),
          currentDoseTenths: (r['dose_tenths'] as num?)?.toInt(),
          currentPlanName: r['plan_name'] as String?,
        ),
    ];
  }

  /// 豆款是否有效且存在有效「在喝」购买袋。
  Future<bool> isDrinkingBean(String beanId) => _isDrinkingBean(_db.db, beanId);

  /// 最早有效饮用记录所在年份；无记录返回 null。
  Future<int?> earliestDrinkYear() async {
    final rows = await _db.db.rawQuery(
      'SELECT MIN(drunk_date) AS m FROM drink_logs WHERE deleted_at IS NULL',
    );
    final m = rows.first['m'] as String?;
    if (m == null || m.length < 4) return null;
    return int.tryParse(m.substring(0, 4));
  }

  Future<bool> _isDrinkingBean(DatabaseExecutor db, String beanId) async {
    final rows = await db.rawQuery(
      '''
SELECT 1 FROM beans bn
WHERE bn.id = ? AND bn.deleted_at IS NULL
  AND EXISTS (
    SELECT 1 FROM bags b
    WHERE b.bean_id = bn.id AND b.deleted_at IS NULL AND b.status = 'drinking'
  )
LIMIT 1
''',
      [beanId],
    );
    return rows.isNotEmpty;
  }

  void _validateGrams(int grams) {
    if (grams < Limits.drinkGramsMin || grams > Limits.drinkGramsMax) {
      throw ValidationException('克数需为 ${Limits.drinkGramsMin}–${Limits.drinkGramsMax} 的整数');
    }
  }

  void _validateDate(String drunkDate) {
    final err = validateDrinkDate(drunkDate);
    if (err != null) throw ValidationException(err);
  }
}
