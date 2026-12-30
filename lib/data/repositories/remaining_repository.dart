import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/remaining.dart';
import '../db/app_database.dart';
import '../models/bag.dart';

/// 剩余豆量核算（PRD 5.3）：按购买袋逐袋计算，再汇总为豆款剩余与总剩余。
///
/// - 已喝完袋剩余恒 0；未开封袋剩余 = 袋重且不参与扣减；
/// - 在喝袋剩余 = max(0, 袋重 − 绑定该袋的记录克数 − 旧记录分摊)，单袋不为负、不跨袋溢出；
/// - 旧记录（bag_id IS NULL）先由已喝完袋按整袋重量抵扣，余额按在喝袋开封先后（FIFO）依次扣减，
///   扣满后溢出丢弃；
/// - bag_id 指向已删除袋或非本豆款袋的记录不参与任何扣减。
class RemainingRepository {
  RemainingRepository(this._db);
  final AppDatabase _db;

  /// 一次刷新：读取有效豆款、有效购买袋、有效记录并在内存按豆款分组计算。
  /// 不落库、不缓存，余量在每次 [dataVersionProvider] 变化后即时重算。
  /// 三次查询放在同一事务（同一连接快照）内，避免并发写入造成跨表数据不一致。
  Future<RemainingSummary> remainingSummary() {
    return _db.transaction((txn) async {
      final beanRows = await txn.rawQuery(
        'SELECT id, name FROM beans WHERE deleted_at IS NULL ORDER BY created_at ASC, id ASC',
      );
      final bagRows = await txn.rawQuery('''
SELECT b.*
FROM bags b
JOIN beans bn ON bn.id = b.bean_id AND bn.deleted_at IS NULL
WHERE b.deleted_at IS NULL
''');
      final logRows = await txn.rawQuery('''
SELECT d.bean_id, d.bag_id, d.grams
FROM drink_logs d
JOIN beans bn ON bn.id = d.bean_id AND bn.deleted_at IS NULL
WHERE d.deleted_at IS NULL
''');

      final beanOrder = <String>[];
      final beanNames = <String, String>{};
      for (final row in beanRows) {
        final id = row['id'] as String;
        beanOrder.add(id);
        beanNames[id] = (row['name'] as String?) ?? '';
      }

      final bagsByBean = <String, List<Bag>>{};
      for (final row in bagRows) {
        final bag = Bag.fromMap(row);
        if (!beanNames.containsKey(bag.beanId)) continue;
        bagsByBean.putIfAbsent(bag.beanId, () => []).add(bag);
      }

      // 绑定记录（bag_id 非空）与未绑定旧记录（bag_id IS NULL）按豆款汇总。
      final boundByBean = <String, Map<String, int>>{};
      final unboundByBean = <String, int>{};
      for (final row in logRows) {
        final beanId = row['bean_id'] as String;
        if (!beanNames.containsKey(beanId)) continue;
        final bagId = row['bag_id'] as String?;
        final grams = (row['grams'] as num).toInt();
        if (bagId == null || bagId.isEmpty) {
          unboundByBean[beanId] = (unboundByBean[beanId] ?? 0) + grams;
        } else {
          final bound = boundByBean.putIfAbsent(beanId, () => <String, int>{});
          bound[bagId] = (bound[bagId] ?? 0) + grams;
        }
      }

      final beanRemaining = <String, int>{};
      final bagRemaining = <String, int>{};
      final beans = <RemainingBean>[];
      final allBags = <RemainingBag>[];
      final drinkingBags = <RemainingBag>[];
      var totalRemaining = 0;

      for (final beanId in beanOrder) {
        final beanName = beanNames[beanId] ?? '';
        final bags = bagsByBean[beanId] ?? const <Bag>[];
        final bound = boundByBean[beanId] ?? const <String, int>{};
        final unbound = unboundByBean[beanId] ?? 0;

        // 已喝完袋先按整袋重量抵扣未绑定旧记录。
        var finishedWeight = 0;
        for (final b in bags) {
          if (b.status == BagStatus.finished) finishedWeight += b.weightGrams;
        }
        var overflow = unbound - finishedWeight;
        if (overflow < 0) overflow = 0;

        // 在喝袋：绑定扣减 → 容量 → 按 FIFO 分摊 overflow；单袋截断不为负。
        final drinking = bags.where((b) => b.status == BagStatus.drinking).toList()
          ..sort(_compareFifo);
        for (final b in drinking) {
          final boundGrams = bound[b.id] ?? 0;
          var capacity = b.weightGrams - boundGrams;
          if (capacity < 0) capacity = 0;
          final take = overflow < capacity ? overflow : capacity;
          bagRemaining[b.id] = capacity - take;
          overflow -= take;
        }
        for (final b in bags) {
          if (b.status == BagStatus.finished) {
            bagRemaining[b.id] = 0;
          } else if (b.status == BagStatus.unopened) {
            bagRemaining[b.id] = b.weightGrams;
          }
        }

        var beanTotal = 0;
        var drinkingCount = 0;
        var unopenedCount = 0;
        final ordered = [...bags]..sort(_compareFifo);
        for (final b in ordered) {
          final remaining = bagRemaining[b.id] ?? 0;
          final item = RemainingBag(
            id: b.id,
            beanId: beanId,
            beanName: beanName,
            weightGrams: b.weightGrams,
            openedDate: b.openedDate,
            createdAt: b.createdAt,
            status: b.status,
            remaining: remaining,
          );
          allBags.add(item);
          if (b.status == BagStatus.drinking) {
            drinkingBags.add(item);
            drinkingCount++;
            beanTotal += remaining;
          } else if (b.status == BagStatus.unopened) {
            unopenedCount++;
            beanTotal += b.weightGrams;
          }
        }

        beanRemaining[beanId] = beanTotal;
        totalRemaining += beanTotal;
        beans.add(
          RemainingBean(
            id: beanId,
            name: beanName,
            remaining: beanTotal,
            drinkingCount: drinkingCount,
            unopenedCount: unopenedCount,
          ),
        );
      }

      return RemainingSummary(
        beanRemaining: beanRemaining,
        bagRemaining: bagRemaining,
        beans: beans,
        bags: allBags,
        drinkingBags: drinkingBags,
        totalRemaining: totalRemaining,
      );
    });
  }

  /// FIFO 排序键：opened_date（为空或非法时取 created_at 的 UTC 日期）→ created_at → id。
  static int _compareFifo(Bag a, Bag b) {
    final k = _fifoDateKey(a).compareTo(_fifoDateKey(b));
    if (k != 0) return k;
    final c = a.createdAt.compareTo(b.createdAt);
    if (c != 0) return c;
    return a.id.compareTo(b.id);
  }

  static String _fifoDateKey(Bag b) {
    final opened = b.openedDate?.trim() ?? '';
    if (opened.isNotEmpty && parseYmd(opened) != null) return opened;
    return ymd(b.createdAt.toUtc());
  }
}
