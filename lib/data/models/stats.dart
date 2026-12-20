/// 购买统计视图模型（P08）。
/// 月报占比行（按花费统计，金额单位为分；总花费为 0 时按袋数兜底）。
class DistRow {
  const DistRow({
    required this.name,
    required this.cents,
    required this.count,
    required this.percent,
  });

  final String name;
  final int cents;
  final int count;
  final int percent;
}

class MonthlyStats {
  const MonthlyStats({
    required this.month,
    required this.bagCount,
    required this.totalCents,
    required this.totalGrams,
    required this.roasters,
    required this.processes,
    required this.roastLevels,
  });

  final DateTime month;
  final int bagCount;
  final int totalCents;
  final int totalGrams;
  final List<DistRow> roasters;
  final List<DistRow> processes;
  final List<DistRow> roastLevels;

  bool get isEmpty => bagCount == 0;
}

/// 年报表占比行（按花费统计，金额单位为分）。
class AnnualDistRow {
  const AnnualDistRow({
    required this.name,
    required this.cents,
    required this.count,
    required this.percent,
  });

  final String name;
  final int cents;
  final int count;
  final int percent;
}

/// 年报表视图模型（P08）。
class AnnualStats {
  const AnnualStats({
    required this.year,
    required this.bagCount,
    required this.totalCents,
    required this.totalGrams,
    required this.monthlyCents,
    required this.roasters,
    required this.processes,
    required this.roastLevels,
  });

  final int year;
  final int bagCount;
  final int totalCents;
  final int totalGrams;

  /// 1–12 月每月购买花费（分），固定长度 12。
  final List<int> monthlyCents;
  final List<AnnualDistRow> roasters;
  final List<AnnualDistRow> processes;
  final List<AnnualDistRow> roastLevels;

  bool get isEmpty => bagCount == 0;

  /// 全年花费最高的月份下标（0–11，多个相同取靠前者）；无数据返回 -1。
  int get peakMonthIndex {
    if (isEmpty) return -1;
    var best = 0;
    for (var i = 1; i < monthlyCents.length; i++) {
      if (monthlyCents[i] > monthlyCents[best]) best = i;
    }
    return best;
  }
}

class ExportSummary {
  const ExportSummary({
    required this.equipmentCount,
    required this.beanCount,
    required this.bagCount,
    required this.planCount,
    this.drinkLogCount = 0,
  });

  final int equipmentCount;
  final int beanCount;
  final int bagCount;
  final int planCount;
  final int drinkLogCount;
}
