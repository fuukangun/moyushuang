import '../../core/constants.dart';
import '../../core/derived.dart';
import '../../core/formatters.dart';
import '../db/app_database.dart';
import '../models/stats.dart';

class StatsRepository {
  StatsRepository(this._db);
  final AppDatabase _db;

  Future<MonthlyStats> monthly(DateTime month) async {
    final (start, end) = monthRange(month);
    final rows = await _db.db.rawQuery('''
SELECT
  b.id, b.price_cents, b.weight_grams,
  bn.roaster, bn.process, bn.roast_level
FROM bags b
JOIN beans bn ON bn.id = b.bean_id AND bn.deleted_at IS NULL
WHERE b.deleted_at IS NULL
  AND b.purchase_date IS NOT NULL
  AND b.purchase_date >= ? AND b.purchase_date < ?
''', [start, end]);

    var totalCents = 0;
    var totalGrams = 0;
    final roasterCents = <String, int>{};
    final roasterCounts = <String, int>{};
    final processCents = <String, int>{};
    final processCounts = <String, int>{};
    final roastCents = <RoastLevel, int>{};
    final roastCounts = <RoastLevel, int>{};

    for (final r in rows) {
      final price = (r['price_cents'] as int?) ?? 0;
      totalCents += price;
      totalGrams += (r['weight_grams'] as int?) ?? 0;
      final roaster = (r['roaster'] as String?) ?? '';
      roasterCents[roaster] = (roasterCents[roaster] ?? 0) + price;
      roasterCounts[roaster] = (roasterCounts[roaster] ?? 0) + 1;
      final process = (r['process'] as String?) ?? '';
      processCents[process] = (processCents[process] ?? 0) + price;
      processCounts[process] = (processCounts[process] ?? 0) + 1;
      final level = RoastLevel.tryFromCode(r['roast_level'] as String?);
      if (level != null) {
        roastCents[level] = (roastCents[level] ?? 0) + price;
        roastCounts[level] = (roastCounts[level] ?? 0) + 1;
      }
    }

    final bagCount = rows.length;
    // 与年报表一致：占比按花费计算；总花费为 0 时改用袋数计算。
    final useCounts = totalCents <= 0;

    List<DistRow> buildRows(
      List<({String name, int cents, int count})> items,
    ) {
      final basis = [for (final it in items) useCounts ? it.count : it.cents];
      final percents = largestRemainder(basis);
      return [
        for (var i = 0; i < items.length; i++)
          DistRow(
            name: items[i].name,
            cents: items[i].cents,
            count: items[i].count,
            percent: percents[i],
          ),
      ];
    }

    List<String> sortedKeys(Map<String, int> cents) {
      return cents.keys.toList()
        ..sort((a, b) {
          final c = (cents[b] ?? 0).compareTo(cents[a] ?? 0);
          return c != 0 ? c : a.compareTo(b);
        });
    }

    // 与年报表一致：展示全部烘焙商，不合并「其他」。
    final roasterRows = [
      for (final k in sortedKeys(roasterCents))
        (name: k, cents: roasterCents[k] ?? 0, count: roasterCounts[k] ?? 0),
    ];

    final processRows = [
      for (final k in sortedKeys(processCents))
        (name: k, cents: processCents[k] ?? 0, count: processCounts[k] ?? 0),
    ];

    final roastRows = <({String name, int cents, int count})>[];
    for (final level in RoastLevel.values) {
      final c = roastCounts[level] ?? 0;
      if (c > 0) {
        roastRows.add((
          name: level.label,
          cents: roastCents[level] ?? 0,
          count: c,
        ));
      }
    }

    return MonthlyStats(
      month: month,
      bagCount: bagCount,
      totalCents: totalCents,
      totalGrams: totalGrams,
      roasters: buildRows(roasterRows),
      processes: buildRows(processRows),
      roastLevels: buildRows(roastRows),
    );
  }

  Future<AnnualStats> annual(int year) async {
    final start = '${year.toString().padLeft(4, '0')}-01-01';
    final end = '${(year + 1).toString().padLeft(4, '0')}-01-01';
    final rows = await _db.db.rawQuery('''
SELECT
  b.price_cents, b.weight_grams, b.purchase_date,
  bn.roaster, bn.process, bn.roast_level
FROM bags b
JOIN beans bn ON bn.id = b.bean_id AND bn.deleted_at IS NULL
WHERE b.deleted_at IS NULL
  AND b.purchase_date IS NOT NULL
  AND b.purchase_date >= ? AND b.purchase_date < ?
''', [start, end]);

    var totalCents = 0;
    var totalGrams = 0;
    final monthly = List<int>.filled(12, 0);
    final roasterCents = <String, int>{};
    final roasterCounts = <String, int>{};
    final processCents = <String, int>{};
    final processCounts = <String, int>{};
    final roastCents = <RoastLevel, int>{};
    final roastCounts = <RoastLevel, int>{};

    for (final r in rows) {
      final price = (r['price_cents'] as int?) ?? 0;
      totalCents += price;
      totalGrams += (r['weight_grams'] as int?) ?? 0;
      final date = parseYmd(r['purchase_date'] as String?);
      if (date != null && date.year == year) {
        monthly[date.month - 1] += price;
      }
      final roaster = (r['roaster'] as String?) ?? '';
      roasterCents[roaster] = (roasterCents[roaster] ?? 0) + price;
      roasterCounts[roaster] = (roasterCounts[roaster] ?? 0) + 1;
      final process = (r['process'] as String?) ?? '';
      processCents[process] = (processCents[process] ?? 0) + price;
      processCounts[process] = (processCounts[process] ?? 0) + 1;
      final level = RoastLevel.tryFromCode(r['roast_level'] as String?);
      if (level != null) {
        roastCents[level] = (roastCents[level] ?? 0) + price;
        roastCounts[level] = (roastCounts[level] ?? 0) + 1;
      }
    }

    // 总花费为 0 时，占比改按袋数计算。
    final useCounts = totalCents <= 0;

    List<AnnualDistRow> buildAnnualRows(
      List<({String name, int cents, int count})> items,
    ) {
      final basis = [for (final it in items) useCounts ? it.count : it.cents];
      final percents = largestRemainder(basis);
      return [
        for (var i = 0; i < items.length; i++)
          AnnualDistRow(
            name: items[i].name,
            cents: items[i].cents,
            count: items[i].count,
            percent: percents[i],
          ),
      ];
    }

    List<String> sortedKeys(Map<String, int> cents) {
      return cents.keys.toList()
        ..sort((a, b) {
          final c = (cents[b] ?? 0).compareTo(cents[a] ?? 0);
          return c != 0 ? c : a.compareTo(b);
        });
    }

    return AnnualStats(
      year: year,
      bagCount: rows.length,
      totalCents: totalCents,
      totalGrams: totalGrams,
      monthlyCents: monthly,
      roasters: buildAnnualRows([
        for (final k in sortedKeys(roasterCents))
          (name: k, cents: roasterCents[k] ?? 0, count: roasterCounts[k] ?? 0),
      ]),
      processes: buildAnnualRows([
        for (final k in sortedKeys(processCents))
          (name: k, cents: processCents[k] ?? 0, count: processCounts[k] ?? 0),
      ]),
      roastLevels: buildAnnualRows([
        for (final level in RoastLevel.values)
          if ((roastCounts[level] ?? 0) > 0)
            (name: level.label, cents: roastCents[level] ?? 0, count: roastCounts[level] ?? 0),
      ]),
    );
  }

  /// 最早有购买记录的年份；无有效购买记录返回 null。
  Future<int?> earliestPurchaseYear() async {
    final rows = await _db.db.rawQuery('''
SELECT MIN(b.purchase_date) AS min_date
FROM bags b
JOIN beans bn ON bn.id = b.bean_id AND bn.deleted_at IS NULL
WHERE b.deleted_at IS NULL
  AND b.purchase_date IS NOT NULL
''');
    if (rows.isEmpty) return null;
    return parseYmd(rows.first['min_date'] as String?)?.year;
  }
}
