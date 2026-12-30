import '../../core/derived.dart';
import '../../core/formatters.dart';

/// 饮用记录（drink_logs）。
class DrinkLog {
  const DrinkLog({
    required this.id,
    required this.beanId,
    this.bagId,
    required this.drunkDate,
    required this.grams,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String beanId;

  /// 扣减的购买袋 id（drink_logs.bag_id）；历史记录（v1.2.0 及以前）为 null。
  final String? bagId;

  /// 饮用日期 `YYYY-MM-DD`（本地日期，不做时区换算）。
  final String drunkDate;
  final int grams;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  DrinkLog copyWith({
    String? beanId,
    String? bagId,
    bool clearBagId = false,
    String? drunkDate,
    int? grams,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return DrinkLog(
      id: id,
      beanId: beanId ?? this.beanId,
      bagId: clearBagId ? null : (bagId ?? this.bagId),
      drunkDate: drunkDate ?? this.drunkDate,
      grams: grams ?? this.grams,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'bean_id': beanId,
        'bag_id': bagId,
        'drunk_date': drunkDate,
        'grams': grams,
        'created_at': utcIso(createdAt),
        'updated_at': utcIso(updatedAt),
        'deleted_at': deletedAt == null ? null : utcIso(deletedAt!),
      };

  factory DrinkLog.fromMap(Map<String, Object?> m) => DrinkLog(
        id: m['id'] as String,
        beanId: m['bean_id'] as String,
        bagId: m['bag_id'] as String?,
        drunkDate: m['drunk_date'] as String,
        grams: (m['grams'] as num).toInt(),
        createdAt: parseUtcIso(m['created_at'] as String),
        updatedAt: parseUtcIso(m['updated_at'] as String),
        deletedAt: m['deleted_at'] == null ? null : parseUtcIso(m['deleted_at'] as String),
      );
}

/// 记录 + 豆款展示信息（按月/按日查询结果）。
class DrinkLogView {
  const DrinkLogView({
    required this.log,
    required this.beanName,
    required this.roaster,
    required this.origin,
    required this.beanRemoved,
  });

  final DrinkLog log;
  final String beanName;
  final String roaster;
  final String? origin;

  /// 豆款已软删除（或豆款行异常缺失）。
  final bool beanRemoved;

  /// 副标题：烘焙商，产地非空时追加 ` · 产地`。
  String get subtitle {
    final o = origin?.trim() ?? '';
    if (o.isEmpty) return roaster;
    if (roaster.trim().isEmpty) return o;
    return '$roaster · $o';
  }
}

/// 自然月饮用记录聚合（按月查询一次返回）。
class MonthDrinkLogs {
  const MonthDrinkLogs({
    required this.month,
    required this.byDate,
    required this.recordCount,
    required this.dayCount,
    required this.totalGrams,
    required this.beanCount,
  });

  /// 当月 1 日。
  final DateTime month;

  /// `YYYY-MM-DD` → 当日有效记录（`created_at ASC, id ASC`）。
  final Map<String, List<DrinkLogView>> byDate;
  final int recordCount;
  final int dayCount;
  final int totalGrams;
  final int beanCount;

  bool get isEmpty => recordCount == 0;

  List<DrinkLogView> logsOf(String ymd) => byDate[ymd] ?? const [];

  /// 该月最后一个有记录的日号；无记录时为 1。
  int get lastRecordedDay {
    var maxDay = 1;
    for (final key in byDate.keys) {
      final d = parseYmd(key);
      if (d != null && d.day > maxDay) maxDay = d.day;
    }
    return maxDay;
  }
}

/// 可选择（在喝）的咖啡豆行数据（P18）。
class DrinkingBeanOption {
  const DrinkingBeanOption({
    required this.beanId,
    required this.name,
    required this.roaster,
    required this.drinkingBagCount,
    this.currentDoseTenths,
    this.currentPlanName,
  });

  final String beanId;
  final String name;
  final String roaster;
  final int drinkingBagCount;

  /// 当前常用方案粉量（0.1g 整数）。
  final int? currentDoseTenths;
  final String? currentPlanName;

  /// 按当前常用方案粉量带出的整数克数；无粉量或越界为 null。
  int? get suggestedGrams => suggestedDrinkGrams(currentDoseTenths);
}
