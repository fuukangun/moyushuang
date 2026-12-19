import '../../core/constants.dart';
import '../../core/derived.dart';
import 'bag.dart';
import 'bean.dart';

/// 豆仓列表视图模型（bags JOIN beans + 当前常用方案摘要）。
class BagCard {
  const BagCard({
    required this.bag,
    required this.bean,
    required this.sameBeanBagCount,
    this.planId,
    this.planName,
    this.grindSetting,
    this.doseTenths,
    this.waterMl,
    this.waterTempC,
    this.filterType,
    this.filterName,
    this.grinderName,
  });

  final Bag bag;
  final Bean bean;
  final int sameBeanBagCount;
  final String? planId;
  final String? planName;
  final String? grindSetting;
  final int? doseTenths;
  final int? waterMl;
  final int? waterTempC;
  final String? filterType;
  final String? filterName;
  final String? grinderName;

  bool get hasPlan => planId != null;

  /// 第五行：`[滤杯类型] · [研磨度] · [粉水比] · [水温]℃`。
  String get planSummary {
    if (!hasPlan) return '暂无冲煮方案';
    final parts = <String>[
      FilterType.labelOf(filterType),
      grindSetting ?? '',
    ].where((e) => e.isNotEmpty).toList();
    final ratio = ratioLabel(doseTenths, waterMl);
    if (ratio != null) parts.add(ratio);
    if (waterTempC != null) parts.add('$waterTempC℃');
    return parts.join(' · ');
  }
}
