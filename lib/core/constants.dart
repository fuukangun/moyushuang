/// 全局常量、枚举与文案。
library;

const String appName = '磨遇爽';
const String appSlogan = '每次研磨，只为遇见更好的风味';
const String appVersion = '1.3.0';
const String backupFormat = 'moyushuang-backup';
const int backupSchemaVersion = 5;
const int backupMinSchemaVersion = 2;
const int maxImportFileBytes = 20 * 1024 * 1024;

const List<String> purchaseChannels = [
  '淘宝',
  '抖音',
  '京东',
  '小红书',
  '拼多多',
  '快团团',
  '线下店',
  '微店',
  '小程序',
  '其它',
];

/// 处理法固定选项（新建/编辑豆款与筛选页共用）。
const List<String> processOptions = [
  '水洗',
  '日晒',
  '蜜处理',
  '厌氧发酵',
  '酒桶发酵',
  '湿泡',
  '其它',
];

/// 兼容旧版本自定义/旧预设值，编辑时归入当前固定选项。
String normalizeProcessOption(String value) {
  if (processOptions.contains(value)) return value;
  if (value == '厌氧') return '厌氧发酵';
  if (value == '湿刨') return '湿泡';
  return '其它';
}

enum EquipmentType {
  filter('filter', '滤杯'),
  grinder('grinder', '磨豆机');

  const EquipmentType(this.code, this.label);
  final String code;
  final String label;

  static EquipmentType fromCode(String? code) =>
      EquipmentType.values.firstWhere((e) => e.code == code, orElse: () => filter);

  static EquipmentType? tryFromCode(String? code) {
    for (final e in EquipmentType.values) {
      if (e.code == code) return e;
    }
    return null;
  }
}

enum FilterType {
  v60('v60', 'V60'),
  flat('flat', '平底滤杯'),
  trapezoid('trapezoid', '梯形滤杯'),
  clever('clever', '聪明杯'),
  other('other', '其他');

  const FilterType(this.code, this.label);
  final String code;
  final String label;

  static FilterType? tryFromCode(String? code) {
    for (final e in FilterType.values) {
      if (e.code == code) return e;
    }
    return null;
  }

  static String labelOf(String? code) =>
      tryFromCode(code)?.label ?? '其他';
}

enum RoastLevel {
  extraLight('extraLight', '极浅烘'),
  light('light', '浅烘'),
  mediumLight('mediumLight', '中浅烘'),
  medium('medium', '中烘'),
  mediumDark('mediumDark', '中深烘'),
  dark('dark', '深烘');

  const RoastLevel(this.code, this.label);
  final String code;
  final String label;

  static RoastLevel? tryFromCode(String? code) {
    for (final e in RoastLevel.values) {
      if (e.code == code) return e;
    }
    return null;
  }

  static String labelOf(String? code) => tryFromCode(code)?.label ?? '—';
}

enum BagStatus {
  drinking('drinking', '在喝'),
  unopened('unopened', '未开封'),
  finished('finished', '已喝完');

  const BagStatus(this.code, this.label);
  final String code;
  final String label;

  /// 列表排序优先级：在喝 → 未开封 → 已喝完。
  int get sortOrder => switch (this) {
        BagStatus.drinking => 0,
        BagStatus.unopened => 1,
        BagStatus.finished => 2,
      };

  static BagStatus fromCode(String? code) =>
      BagStatus.values.firstWhere((e) => e.code == code, orElse: () => unopened);

  static BagStatus? tryFromCode(String? code) {
    for (final e in BagStatus.values) {
      if (e.code == code) return e;
    }
    return null;
  }
}

enum Repurchase {
  yes('yes', '会回购'),
  no('no', '不会回购');

  const Repurchase(this.code, this.label);
  final String code;
  final String label;

  static Repurchase? tryFromCode(String? code) {
    for (final e in Repurchase.values) {
      if (e.code == code) return e;
    }
    return null;
  }
}

/// 「是否回购」筛选固定选项。
///
/// `unmarked` 仅用于筛选态（命中 `repurchase IS NULL`），不会写入数据库或备份。
class RepurchaseFilterOption {
  static const String yes = 'yes';
  static const String no = 'no';
  static const String unmarked = 'unmarked';

  static const List<String> values = [yes, no, unmarked];

  static const Map<String, String> labels = {
    yes: '会回购',
    no: '不会回购',
    unmarked: '未标记',
  };

  static String labelOf(String value) => labels[value] ?? value;
}

/// 字段长度限制。
class Limits {
  static const int beanName = 30;
  static const int roaster = 30;
  static const int variety = 20;
  static const int origin = 40;
  static const int estate = 30;
  static const int altitude = 20;
  static const int station = 30;
  static const int process = 20;
  static const int flavorNotes = 100;
  static const int bagNotes = 300;
  static const int planName = 20;
  static const int grindSetting = 30;
  static const int planText = 1000;
  static const int equipmentName = 30;
  static const int equipmentNotes = 100;
  static const int weightMin = 1;
  static const int weightMax = 99999;
  static const int priceCentsMin = 1;
  static const int priceCentsMax = 99999999;
  static const int doseTenthsMin = 1;
  static const int doseTenthsMax = 5000;
  static const int waterMin = 1;
  static const int waterMax = 9999;
  static const int tempMin = 0;
  static const int tempMax = 100;
  static const int timeMin = 1;
  static const int timeMax = 5999;
  static const int drinkGramsMin = 1;
  static const int drinkGramsMax = 500;
}

const String flatFilterHint = 'Kalita Wave、蛋糕杯等';
