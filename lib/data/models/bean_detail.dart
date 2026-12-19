import '../../core/constants.dart';
import 'bag.dart';
import 'bean.dart';
import 'brew_plan.dart';

/// 方案 + 关联装备的展示信息。
class PlanView {
  const PlanView({
    required this.plan,
    required this.filterName,
    required this.filterType,
    this.grinderName,
  });

  final BrewPlan plan;
  final String filterName;
  final FilterType filterType;
  final String? grinderName;

  String get filterLabel => '${filterType.label} · $filterName';

  String get grinderAndGrind =>
      grinderName == null || grinderName!.isEmpty ? plan.grindSetting : '$grinderName · ${plan.grindSetting}';
}

/// 豆款详情聚合视图。
class BeanDetail {
  const BeanDetail({
    required this.bean,
    required this.bags,
    required this.plans,
    required this.totalSpentCents,
    required this.totalGrams,
    required this.averagePricePerGramText,
    required this.latestPricePerGramText,
    required this.planCount,
  });

  final Bean bean;
  final List<Bag> bags;
  final List<PlanView> plans;
  final int totalSpentCents;
  final int totalGrams;

  /// 累计克价：累计花费 ÷ 累计克数；无有效克数时为 `—`。
  final String averagePricePerGramText;
  final String latestPricePerGramText;
  final int planCount;

  int get bagCount => bags.length;
}
