import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../../core/derived.dart';
import '../../core/formatters.dart';
import '../../core/normalize.dart';
import '../../core/result.dart';
import '../db/app_database.dart';
import '../models/bag.dart';
import '../models/bean.dart';
import '../models/bean_detail.dart';
import '../models/brew_plan.dart';
import '../models/drafts.dart';

class BeanPickItem {
  const BeanPickItem({required this.bean, required this.bagCount, required this.planCount});
  final Bean bean;
  final int bagCount;
  final int planCount;
}

class BeanRepository {
  BeanRepository(this._db);
  final AppDatabase _db;

  static const _uuid = Uuid();

  Future<Bean?> findValidById(String id) async {
    final rows = await _db.db.query(
      'beans',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Bean.fromMap(rows.first);
  }

  Future<List<Bean>> listValid() async {
    final rows = await _db.db.query(
      'beans',
      where: 'deleted_at IS NULL',
      orderBy: 'name COLLATE NOCASE ASC, created_at ASC',
    );
    return rows.map(Bean.fromMap).toList();
  }

  Future<List<BeanPickItem>> listValidWithCounts({String keyword = ''}) async {
    final rows = await _db.db.rawQuery('''
SELECT bn.*,
  (SELECT COUNT(*) FROM bags b WHERE b.bean_id = bn.id AND b.deleted_at IS NULL) AS bag_count,
  (SELECT COUNT(*) FROM brew_plans p WHERE p.bean_id = bn.id AND p.deleted_at IS NULL) AS plan_count
FROM beans bn
WHERE bn.deleted_at IS NULL
ORDER BY bn.name COLLATE NOCASE ASC, bn.created_at ASC
''');
    final items = rows.map((r) {
      return BeanPickItem(
        bean: Bean.fromMap(r),
        bagCount: (r['bag_count'] as int?) ?? 0,
        planCount: (r['plan_count'] as int?) ?? 0,
      );
    }).toList();
    final kw = keyword.trim().toLowerCase();
    if (kw.isEmpty) return items;
    return items.where((it) {
      final b = it.bean;
      final fields = [b.name, b.roaster, b.variety, b.origin ?? '', b.process, b.flavorNotes];
      return fields.any((f) => f.toLowerCase().contains(kw));
    }).toList();
  }

  Future<int> countValidPlans(String beanId) async {
    final rows = await _db.db.rawQuery(
      'SELECT COUNT(*) AS c FROM brew_plans WHERE bean_id = ? AND deleted_at IS NULL',
      [beanId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<Bean> createBeanWithFirstBag(BeanDraft beanDraft, BagDraft bagDraft) async {
    return _db.transaction((txn) async {
      final validRows = await txn.query('beans', where: 'deleted_at IS NULL');
      final key = beanKey(beanDraft.name, beanDraft.roaster);
      for (final row in validRows) {
        final existing = Bean.fromMap(row);
        if (beanKey(existing.name, existing.roaster) == key) {
          throw DuplicateBeanException(existing);
        }
      }
      final now = DateTime.now().toUtc();
      final bean = Bean(
        id: _uuid.v4(),
        name: beanDraft.name.trim(),
        roaster: beanDraft.roaster.trim(),
        variety: beanDraft.variety.trim(),
        origin: _blankToNull(beanDraft.origin),
        estate: _blankToNull(beanDraft.estate),
        altitude: _blankToNull(beanDraft.altitude),
        station: _blankToNull(beanDraft.station),
        process: beanDraft.process.trim(),
        roastLevel: beanDraft.roastLevel,
        flavorNotes: beanDraft.flavorNotes.trim(),
        repurchase: beanDraft.repurchase,
        isFavorite: false,
        createdAt: now,
        updatedAt: now,
      );
      final bag = Bag(
        id: _uuid.v4(),
        beanId: bean.id,
        weightGrams: bagDraft.weightGrams,
        priceCents: bagDraft.priceCents,
        roastDate: bagDraft.roastDate,
        purchaseDate: bagDraft.purchaseDate,
        purchaseChannel: bagDraft.purchaseChannel,
        status: bagDraft.status,
        openedDate: bagDraft.openedDate,
        notes: _blankToNull(bagDraft.notes),
        createdAt: now,
        updatedAt: now,
      );
      await txn.insert('beans', bean.toMap());
      await txn.insert('bags', bag.toMap());
      return bean;
    });
  }

  Future<Bag> addBagToBean(String beanId, BagDraft draft) async {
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

  Future<Bean> updateBean(String id, BeanDraft draft) async {
    return _db.transaction((txn) async {
      final rows = await txn.query(
        'beans',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw ValidationException('豆款不存在');
      final current = Bean.fromMap(rows.first);
      final validRows = await txn.query('beans', where: 'deleted_at IS NULL');
      final key = beanKey(draft.name, draft.roaster);
      for (final row in validRows) {
        final e = Bean.fromMap(row);
        if (e.id != id && beanKey(e.name, e.roaster) == key) {
          throw ValidationException(
            '已存在同款豆子「${e.name} · ${e.roaster}」，请修改品名或烘焙商',
          );
        }
      }
      final updated = Bean(
        id: current.id,
        name: draft.name.trim(),
        roaster: draft.roaster.trim(),
        variety: draft.variety.trim(),
        origin: _blankToNull(draft.origin),
        estate: _blankToNull(draft.estate),
        altitude: _blankToNull(draft.altitude),
        station: _blankToNull(draft.station),
        process: draft.process.trim(),
        roastLevel: draft.roastLevel,
        flavorNotes: draft.flavorNotes.trim(),
        repurchase: draft.repurchase,
        isFavorite: current.isFavorite,
        createdAt: current.createdAt,
        updatedAt: DateTime.now().toUtc(),
        deletedAt: current.deletedAt,
      );
      await txn.update('beans', updated.toMap(), where: 'id = ?', whereArgs: [id]);
      return updated;
    });
  }

  /// 切换豆款喜爱标记：仅更新有效豆款的 `is_favorite` 与 `updated_at`，
  /// 不触碰其他字段、购买袋与方案。找不到有效豆款时抛出 [ValidationException]。
  Future<void> setFavorite(String beanId, bool value) async {
    final nowIso = utcIso(DateTime.now().toUtc());
    final count = await _db.db.update(
      'beans',
      {'is_favorite': value ? 1 : 0, 'updated_at': nowIso},
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [beanId],
    );
    if (count == 0) throw ValidationException('豆款不存在');
  }

  /// 删除豆款：同一事务内软删除豆款、全部有效购买袋与有效方案。
  Future<void> deleteBean(String id) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'beans',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final nowIso = utcIso(DateTime.now().toUtc());
      await txn.update(
        'beans',
        {'deleted_at': nowIso, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.update(
        'bags',
        {'deleted_at': nowIso, 'updated_at': nowIso},
        where: 'bean_id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'brew_plans',
        {'deleted_at': nowIso, 'updated_at': nowIso},
        where: 'bean_id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
    });
  }

  Future<BeanDetail?> detail(String beanId) async {
    final bean = await findValidById(beanId);
    if (bean == null) return null;

    final bagRows = await _db.db.query(
      'bags',
      where: 'bean_id = ? AND deleted_at IS NULL',
      whereArgs: [beanId],
      orderBy:
          'CASE WHEN purchase_date IS NULL THEN 1 ELSE 0 END, purchase_date DESC, created_at DESC',
    );
    final bags = bagRows.map(Bag.fromMap).toList();

    final planRows = await _db.db.rawQuery('''
SELECT p.*, fe.name AS filter_name, fe.filter_type AS filter_type, ge.name AS grinder_name
FROM brew_plans p
LEFT JOIN equipment fe ON fe.id = p.filter_equipment_id
LEFT JOIN equipment ge ON ge.id = p.grinder_equipment_id
WHERE p.bean_id = ? AND p.deleted_at IS NULL
ORDER BY p.is_current DESC, p.updated_at DESC
''', [beanId]);
    final plans = planRows.map((r) {
      final plan = BrewPlan.fromMap(r);
      return PlanView(
        plan: plan,
        filterName: (r['filter_name'] as String?) ?? '',
        filterType: FilterType.tryFromCode(r['filter_type'] as String?) ?? FilterType.other,
        grinderName: r['grinder_name'] as String?,
      );
    }).toList();

    final totalSpent = bags.fold<int>(0, (sum, b) => sum + b.priceCents);
    final totalGrams = bags.fold<int>(0, (sum, b) => sum + b.weightGrams);
    final latestLabel = bags.isEmpty
        ? '—'
        : pricePerGramLabel(bags.first.priceCents, bags.first.weightGrams);

    return BeanDetail(
      bean: bean,
      bags: bags,
      plans: plans,
      totalSpentCents: totalSpent,
      totalGrams: totalGrams,
      averagePricePerGramText: averagePricePerGramLabel(totalSpent, totalGrams),
      latestPricePerGramText: latestLabel,
      planCount: plans.length,
    );
  }

  String? _blankToNull(String? v) {
    if (v == null) return null;
    final s = v.trim();
    return s.isEmpty ? null : s;
  }
}
