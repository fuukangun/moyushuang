import 'constants.dart';

/// 有效豆款余量汇总（豆款维度）。
///
/// 口径见 PRD 5.3：豆款剩余 = Σ在喝袋剩余 + Σ未开封袋袋重；已喝完袋恒 0。
class RemainingBean {
  const RemainingBean({
    required this.id,
    required this.name,
    required this.remaining,
    required this.drinkingCount,
    required this.unopenedCount,
  });

  final String id;
  final String name;
  final int remaining;
  final int drinkingCount;
  final int unopenedCount;
}

/// 有效购买袋的余量条目（用于 P17 字段、P20 选项与超期提醒）。
class RemainingBag {
  const RemainingBag({
    required this.id,
    required this.beanId,
    required this.beanName,
    required this.weightGrams,
    required this.openedDate,
    required this.createdAt,
    required this.status,
    required this.remaining,
  });

  final String id;
  final String beanId;
  final String beanName;
  final int weightGrams;
  final String? openedDate;
  final DateTime createdAt;
  final BagStatus status;

  /// 该袋当前剩余（在喝袋已含历史未绑定记录分摊；已喝完恒 0；未开封为袋重）。
  final int remaining;
}

/// 一次数据刷新内的余量核算结果（有效豆款 × 有效袋 × 有效记录）。
class RemainingSummary {
  const RemainingSummary({
    required this.beanRemaining,
    required this.bagRemaining,
    required this.beans,
    required this.bags,
    required this.drinkingBags,
    required this.totalRemaining,
  });

  static const RemainingSummary empty = RemainingSummary(
    beanRemaining: {},
    bagRemaining: {},
    beans: [],
    bags: [],
    drinkingBags: [],
    totalRemaining: 0,
  );

  /// beanId → 豆款剩余。
  final Map<String, int> beanRemaining;

  /// bagId → 袋剩余（仅有效袋：未删除豆款下的未删除购买袋）。
  final Map<String, int> bagRemaining;

  /// 有效豆款（按创建时间、id 升序）。
  final List<RemainingBean> beans;

  /// 有效袋（按豆款分组、组内 FIFO 排序）。
  final List<RemainingBag> bags;

  /// 有效在喝袋（按豆款分组、组内 FIFO：开封日期升序 → 创建时间升序 → id 升序）。
  final List<RemainingBag> drinkingBags;

  /// 总剩余 = Σ 有效豆款剩余。
  final int totalRemaining;

  /// 指定豆款的在喝袋（保持 FIFO 顺序）。
  List<RemainingBag> drinkingBagsOf(String beanId) =>
      drinkingBags.where((b) => b.beanId == beanId).toList(growable: false);
}
