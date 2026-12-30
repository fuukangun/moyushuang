import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/result.dart';
import '../db/app_database.dart';
import '../models/bag.dart';
import '../models/bag_card.dart';
import '../models/bean.dart';
import '../models/drafts.dart';

class WarehouseOverview {
  const WarehouseOverview({
    required this.bagCount,
    required this.beanCount,
    required this.drinkingCount,
    required this.unopenedCount,
    required this.finishedCount,
  });

  final int bagCount;
  final int beanCount;
  final int drinkingCount;
  final int unopenedCount;
  final int finishedCount;

  static const empty = WarehouseOverview(
    bagCount: 0,
    beanCount: 0,
    drinkingCount: 0,
    unopenedCount: 0,
    finishedCount: 0,
  );
}

class FilterOption {
  const FilterOption({required this.value, required this.count});
  final String value;
  final int count;
}

class FilterOptions {
  const FilterOptions({
    required this.processes,
    required this.origins,
    required this.roasters,
  });

  final List<FilterOption> processes;
  final List<FilterOption> origins;
  final List<FilterOption> roasters;

  static const empty = FilterOptions(processes: [], origins: [], roasters: []);
}

class DeleteBagResult {
  const DeleteBagResult({required this.beanDeleted, required this.deletedPlans});
  final bool beanDeleted;
  final int deletedPlans;
}

class BagRepository {
  BagRepository(this._db);
  final AppDatabase _db;

  static const _uuid = Uuid();

  static const String _selectBagCard = '''
SELECT
  b.id AS id, b.bean_id, b.weight_grams, b.price_cents, b.roast_date,
  b.purchase_date, b.purchase_channel, b.status, b.opened_date, b.notes,
  b.created_at, b.updated_at, b.deleted_at,
  bn.id AS bn_id, bn.name AS bn_name, bn.roaster AS bn_roaster, bn.variety AS bn_variety,
  bn.origin AS bn_origin, bn.altitude AS bn_altitude, bn.process AS bn_process,
  bn.roast_level AS bn_roast_level,
  bn.flavor_notes AS bn_flavor_notes, bn.repurchase AS bn_repurchase,
  bn.is_favorite AS bn_is_favorite,
  bn.created_at AS bn_created_at, bn.updated_at AS bn_updated_at,
  p.id AS plan_id, p.name AS plan_name, p.grind_setting,
  p.dose_tenths, p.water_ml, p.water_temp_c, p.total_time_seconds,
  fe.name AS filter_name, fe.filter_type,
  ge.name AS grinder_name,
  (SELECT COUNT(*) FROM bags b2
    WHERE b2.bean_id = b.bean_id AND b2.deleted_at IS NULL) AS same_bean_bag_count
FROM bags b
JOIN beans bn ON bn.id = b.bean_id AND bn.deleted_at IS NULL
LEFT JOIN brew_plans p ON p.bean_id = bn.id AND p.is_current = 1 AND p.deleted_at IS NULL
LEFT JOIN equipment fe ON fe.id = p.filter_equipment_id
LEFT JOIN equipment ge ON ge.id = p.grinder_equipment_id
''';

  static const String _orderBagCard = '''
ORDER BY
  CASE b.status WHEN 'drinking' THEN 0 WHEN 'unopened' THEN 1 ELSE 2 END,
  CASE WHEN b.purchase_date IS NULL THEN 1 ELSE 0 END,
  b.purchase_date DESC,
  b.created_at DESC
''';

  Future<List<BagCard>> listBagCards({
    String keyword = '',
    BagStatus? status,
    Set<String> processes = const {},
    Set<String> roastLevels = const {},
    Set<String> repurchases = const {},
    Set<String> origins = const {},
    Set<String> roasters = const {},
  }) async {
    final where = <String>['b.deleted_at IS NULL'];
    final args = <Object?>[];

    final kw = keyword.trim().toLowerCase();
    if (kw.isNotEmpty) {
      final fields = <String>[
        'bn.name',
        'bn.roaster',
        'bn.variety',
        'bn.origin',
        'bn.process',
        'bn.flavor_notes',
        'b.purchase_channel',
        'b.notes',
      ];
      final conds = fields.map((f) => 'instr(lower(COALESCE($f, \'\')), ?) > 0').toList();
      conds.add(
        "instr(lower(CASE bn.roast_level WHEN 'light' THEN '浅烘' WHEN 'mediumLight' THEN '中浅烘' "
        "WHEN 'medium' THEN '中烘' WHEN 'mediumDark' THEN '中深烘' WHEN 'dark' THEN '深烘' ELSE '' END), ?) > 0",
      );
      where.add('(${conds.join(' OR ')})');
      for (var i = 0; i < conds.length; i++) {
        args.add(kw);
      }
    }
    if (status != null) {
      where.add('b.status = ?');
      args.add(status.code);
    }
    void addIn(String col, Set<String> values) {
      if (values.isEmpty) return;
      final list = values.toList();
      where.add('$col IN (${List.filled(list.length, '?').join(',')})');
      args.addAll(list);
    }

    addIn('bn.process', processes);
    addIn('bn.roast_level', roastLevels);
    if (repurchases.isNotEmpty) {
      // unmarked 仅存在于筛选态，命中 repurchase IS NULL；yes / no 走 IN，二者取 OR。
      final hasUnmarked = repurchases.contains(RepurchaseFilterOption.unmarked);
      final codes = repurchases
          .where((e) => e == RepurchaseFilterOption.yes || e == RepurchaseFilterOption.no)
          .toList();
      if (codes.isEmpty) {
        where.add('bn.repurchase IS NULL');
      } else {
        final inClause = 'bn.repurchase IN (${List.filled(codes.length, '?').join(',')})';
        where.add(hasUnmarked ? '($inClause OR bn.repurchase IS NULL)' : inClause);
        args.addAll(codes);
      }
    }
    addIn('bn.origin', origins);
    addIn('bn.roaster', roasters);

    final sql = '$_selectBagCard WHERE ${where.join(' AND ')} $_orderBagCard';
    final rows = await _db.db.rawQuery(sql, args);
    return rows.map(_mapBagCard).toList();
  }

  BagCard _mapBagCard(Map<String, Object?> r) {
    final bag = Bag(
      id: r['id'] as String,
      beanId: r['bean_id'] as String,
      weightGrams: r['weight_grams'] as int,
      priceCents: r['price_cents'] as int,
      roastDate: r['roast_date'] as String,
      purchaseDate: r['purchase_date'] as String?,
      purchaseChannel: r['purchase_channel'] as String?,
      status: BagStatus.fromCode(r['status'] as String?),
      openedDate: r['opened_date'] as String?,
      notes: r['notes'] as String?,
      createdAt: parseUtcIso(r['created_at'] as String),
      updatedAt: parseUtcIso(r['updated_at'] as String),
      deletedAt: r['deleted_at'] == null ? null : parseUtcIso(r['deleted_at'] as String),
    );
    final bean = Bean(
      id: r['bn_id'] as String,
      name: r['bn_name'] as String,
      roaster: r['bn_roaster'] as String,
      variety: r['bn_variety'] as String,
      origin: r['bn_origin'] as String?,
      altitude: r['bn_altitude'] as String?,
      process: r['bn_process'] as String,
      roastLevel: RoastLevel.tryFromCode(r['bn_roast_level'] as String?) ?? RoastLevel.medium,
      flavorNotes: r['bn_flavor_notes'] as String,
      repurchase: Repurchase.tryFromCode(r['bn_repurchase'] as String?),
      isFavorite: (r['bn_is_favorite'] as int? ?? 0) != 0,
      createdAt: parseUtcIso(r['bn_created_at'] as String),
      updatedAt: parseUtcIso(r['bn_updated_at'] as String),
    );
    return BagCard(
      bag: bag,
      bean: bean,
      sameBeanBagCount: (r['same_bean_bag_count'] as int?) ?? 0,
      planId: r['plan_id'] as String?,
      planName: r['plan_name'] as String?,
      grindSetting: r['grind_setting'] as String?,
      doseTenths: r['dose_tenths'] as int?,
      waterMl: r['water_ml'] as int?,
      waterTempC: r['water_temp_c'] as int?,
      filterType: r['filter_type'] as String?,
      filterName: r['filter_name'] as String?,
      grinderName: r['grinder_name'] as String?,
    );
  }

  Future<WarehouseOverview> overview() async {
    final rows = await _db.db.rawQuery('''
SELECT
  COUNT(*) AS bag_count,
  SUM(CASE WHEN b.status = 'drinking' THEN 1 ELSE 0 END) AS drinking_count,
  SUM(CASE WHEN b.status = 'unopened' THEN 1 ELSE 0 END) AS unopened_count,
  SUM(CASE WHEN b.status = 'finished' THEN 1 ELSE 0 END) AS finished_count,
  COUNT(DISTINCT b.bean_id) AS bean_count
FROM bags b
JOIN beans bn ON bn.id = b.bean_id AND bn.deleted_at IS NULL
WHERE b.deleted_at IS NULL
''');
    final r = rows.first;
    return WarehouseOverview(
      bagCount: (r['bag_count'] as int?) ?? 0,
      beanCount: (r['bean_count'] as int?) ?? 0,
      drinkingCount: (r['drinking_count'] as int?) ?? 0,
      unopenedCount: (r['unopened_count'] as int?) ?? 0,
      finishedCount: (r['finished_count'] as int?) ?? 0,
    );
  }

  Future<FilterOptions> filterOptions() async {
    Future<List<FilterOption>> groupBy(String col) async {
      final rows = await _db.db.rawQuery('''
SELECT bn.$col AS v, COUNT(*) AS c
FROM bags b
JOIN beans bn ON bn.id = b.bean_id AND bn.deleted_at IS NULL
WHERE b.deleted_at IS NULL AND bn.$col IS NOT NULL AND TRIM(bn.$col) <> ''
GROUP BY bn.$col
ORDER BY c DESC, v ASC
''');
      return rows
          .map((r) => FilterOption(value: r['v'] as String, count: (r['c'] as int?) ?? 0))
          .toList();
    }

    return FilterOptions(
      processes: await groupBy('process'),
      origins: await groupBy('origin'),
      roasters: await groupBy('roaster'),
    );
  }

  Future<Bag?> findValidById(String id) async {
    final rows = await _db.db.query(
      'bags',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Bag.fromMap(rows.first);
  }

  /// 含软删除记录查询（编辑记录时展示原扣减袋用）。
  Future<Bag?> findByIdIncludingDeleted(String id) async {
    final rows = await _db.db.query(
      'bags',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Bag.fromMap(rows.first);
  }

  Future<List<Bag>> listValidByBean(String beanId) async {
    final rows = await _db.db.query(
      'bags',
      where: 'bean_id = ? AND deleted_at IS NULL',
      whereArgs: [beanId],
      orderBy:
          'CASE WHEN purchase_date IS NULL THEN 1 ELSE 0 END, purchase_date DESC, created_at DESC',
    );
    return rows.map(Bag.fromMap).toList();
  }

  Future<int> countValidForBean(String beanId) async {
    final rows = await _db.db.rawQuery(
      'SELECT COUNT(*) AS c FROM bags WHERE bean_id = ? AND deleted_at IS NULL',
      [beanId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<Bag> addBag(String beanId, BagDraft draft) async {
    return _db.transaction((txn) async {
      final beanRows = await txn.query(
        'beans',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [beanId],
        limit: 1,
      );
      if (beanRows.isEmpty) throw ValidationException('豆款不存在');
      final now = DateTime.now().toUtc();
      final bag = Bag(
        id: _uuid.v4(),
        beanId: beanId,
        weightGrams: draft.weightGrams,
        priceCents: draft.priceCents,
        roastDate: draft.roastDate,
        purchaseDate: draft.purchaseDate,
        purchaseChannel: draft.purchaseChannel,
        status: draft.status,
        openedDate: draft.openedDate,
        notes: _blankToNull(draft.notes),
        createdAt: now,
        updatedAt: now,
      );
      await txn.insert('bags', bag.toMap());
      return bag;
    });
  }

  Future<Bag> updateBag(String id, BagDraft draft) async {
    return _db.transaction((txn) async {
      final rows = await txn.query(
        'bags',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw ValidationException('购买袋不存在');
      final current = Bag.fromMap(rows.first);
      final updated = Bag(
        id: current.id,
        beanId: current.beanId,
        weightGrams: draft.weightGrams,
        priceCents: draft.priceCents,
        roastDate: draft.roastDate,
        purchaseDate: draft.purchaseDate,
        purchaseChannel: draft.purchaseChannel,
        status: draft.status,
        openedDate: draft.openedDate,
        notes: _blankToNull(draft.notes),
        createdAt: current.createdAt,
        updatedAt: DateTime.now().toUtc(),
      );
      await txn.update('bags', updated.toMap(), where: 'id = ?', whereArgs: [id]);
      return updated;
    });
  }

  /// 状态切换：切到「在喝」且开袋日期为空时自动填当天。
  Future<Bag> updateStatus(String id, BagStatus status) async {
    return _db.transaction((txn) async {
      final rows = await txn.query(
        'bags',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw ValidationException('购买袋不存在');
      final current = Bag.fromMap(rows.first);
      var opened = current.openedDate;
      if (status == BagStatus.drinking && (opened == null || opened.isEmpty)) {
        opened = todayYmd();
      }
      final updated = current.copyWith(
        status: status,
        openedDate: opened,
        updatedAt: DateTime.now().toUtc(),
      );
      await txn.update('bags', updated.toMap(), where: 'id = ?', whereArgs: [id]);
      return updated;
    });
  }

  /// 删除购买袋；若是该豆款最后一袋，级联软删除豆款与全部方案。
  Future<DeleteBagResult> deleteBag(String id) async {
    return _db.transaction((txn) async {
      final rows = await txn.query(
        'bags',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return const DeleteBagResult(beanDeleted: false, deletedPlans: 0);
      final bag = Bag.fromMap(rows.first);
      final countRows = await txn.rawQuery(
        'SELECT COUNT(*) AS c FROM bags WHERE bean_id = ? AND deleted_at IS NULL',
        [bag.beanId],
      );
      final bagCount = (countRows.first['c'] as int?) ?? 0;
      final nowIso = utcIso(DateTime.now().toUtc());
      if (bagCount > 1) {
        await txn.update(
          'bags',
          {'deleted_at': nowIso, 'updated_at': nowIso},
          where: 'id = ?',
          whereArgs: [id],
        );
        return const DeleteBagResult(beanDeleted: false, deletedPlans: 0);
      }
      final planRows = await txn.rawQuery(
        'SELECT COUNT(*) AS c FROM brew_plans WHERE bean_id = ? AND deleted_at IS NULL',
        [bag.beanId],
      );
      final planCount = (planRows.first['c'] as int?) ?? 0;
      await txn.update(
        'bags',
        {'deleted_at': nowIso, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.update(
        'beans',
        {'deleted_at': nowIso, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [bag.beanId],
      );
      await txn.update(
        'brew_plans',
        {'deleted_at': nowIso, 'updated_at': nowIso},
        where: 'bean_id = ? AND deleted_at IS NULL',
        whereArgs: [bag.beanId],
      );
      return DeleteBagResult(beanDeleted: true, deletedPlans: planCount);
    });
  }

  String? _blankToNull(String? v) {
    if (v == null) return null;
    final s = v.trim();
    return s.isEmpty ? null : s;
  }
}
