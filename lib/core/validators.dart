/// 表单字段校验（PRD FR-01/FR-02/FR-06/FR-12）。
library;

import 'constants.dart';
import 'formatters.dart';

String? _len(String value, String label, int min, int max, {String? emptyMsg}) {
  final v = value.trim();
  if (v.isEmpty) return emptyMsg ?? '请填写$label';
  if (v.length > max) return '$label不能超过 $max 字';
  if (v.length < min) return '$label至少 $min 字';
  return null;
}

String? validateBeanName(String v) => _len(v, '品名', 1, Limits.beanName);
String? validateRoaster(String v) => _len(v, '烘焙商', 1, Limits.roaster);
String? validateVariety(String v) => _len(v, '豆种', 1, Limits.variety);
String? _optLen(String value, String label, int max) {
  final s = value.trim();
  if (s.isEmpty) return null;
  if (s.length > max) return '$label不能超过 $max 字';
  return null;
}

String? validateOrigin(String v) => _optLen(v, '产地/产区', Limits.origin);
String? validateEstate(String v) => _optLen(v, '庄园', Limits.estate);
String? validateAltitude(String v) => _optLen(v, '海拔', Limits.altitude);
String? validateStation(String v) => _optLen(v, '处理站', Limits.station);

String? validateProcess(String v) => _len(v, '处理法', 1, Limits.process);
String? validateFlavorNotes(String v) => _len(v, '风味描述', 1, Limits.flavorNotes);

String? validateBagNotes(String v) {
  if (v.trim().length > Limits.bagNotes) return '备注不能超过 ${Limits.bagNotes} 字';
  return null;
}

String? validateWeight(String v) {
  if (v.trim().isEmpty) return '请填写规格';
  final n = parseIntStrict(v);
  if (n == null || n < Limits.weightMin || n > Limits.weightMax) {
    return '规格需为 ${Limits.weightMin}–${Limits.weightMax} g 的整数';
  }
  return null;
}

String? validatePrice(String v) {
  if (v.trim().isEmpty) return '请填写价格';
  final cents = parseMoneyToCents(v);
  if (cents == null) return '价格格式不正确，最多两位小数';
  if (cents < Limits.priceCentsMin || cents > Limits.priceCentsMax) {
    return '价格需在 0.01–999999.99 元之间';
  }
  return null;
}

String? validateRoastDate(String? v) {
  if (v == null || v.trim().isEmpty) return '请选择烘焙日期';
  if (parseYmd(v) == null) return '烘焙日期格式不正确';
  if (!isValidYmd(v)) return '烘焙日期不能晚于今天';
  return null;
}

String? validateOptionalDate(String? v, String label) {
  if (v == null || v.trim().isEmpty) return null;
  if (parseYmd(v) == null) return '$label格式不正确';
  if (!isValidYmd(v)) return '$label不能晚于今天';
  return null;
}

String? validatePlanName(String v) => _len(v, '方案名', 1, Limits.planName);
String? validateGrindSetting(String v) => _len(v, '研磨度', 1, Limits.grindSetting);

String? validatePlanSteps(String v) {
  if (v.trim().length > Limits.planText) return '步骤要点不能超过 ${Limits.planText} 字';
  return null;
}

String? validatePlanNotes(String v) {
  if (v.trim().length > Limits.planText) return '风味与调整备注不能超过 ${Limits.planText} 字';
  return null;
}

/// 粉量：可空；非空需为 0.1–500.0g 且最多一位小数。返回 (tenths, error)。
(int?, String?) parseDoseField(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return (null, null);
  final tenths = parseDoseTenths(s);
  if (tenths == null || tenths < Limits.doseTenthsMin || tenths > Limits.doseTenthsMax) {
    return (null, '粉量需为 0.1–500.0g，最多一位小数');
  }
  return (tenths, null);
}

/// 水量：可空；非空需为 1–9999ml 整数。
(int?, String?) parseWaterField(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return (null, null);
  final n = parseIntStrict(s);
  if (n == null || n < Limits.waterMin || n > Limits.waterMax) {
    return (null, '水量需为 1–9999ml 的整数');
  }
  return (n, null);
}

/// 水温：可空；非空需为 0–100℃ 整数。
(int?, String?) parseTempField(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return (null, null);
  final n = parseIntStrict(s);
  if (n == null || n < Limits.tempMin || n > Limits.tempMax) {
    return (null, '水温需为 0–100℃ 的整数');
  }
  return (n, null);
}

/// 总时间：分、秒两个输入框；返回 (总秒数, error)。
(int?, String?) parseTimeField(String minRaw, String secRaw) {
  final minS = minRaw.trim();
  final secS = secRaw.trim();
  if (minS.isEmpty && secS.isEmpty) return (null, null);
  final m = minS.isEmpty ? 0 : parseIntStrict(minS);
  final s = secS.isEmpty ? 0 : parseIntStrict(secS);
  if (m == null || s == null) return (null, '总时间需为整数');
  if (s < 0 || s > 59) return (null, '秒数需为 0–59');
  if (m < 0 || m > 99) return (null, '分钟需为 0–99');
  final total = m * 60 + s;
  if (total == 0) return (null, '总时间需大于 0');
  if (total > Limits.timeMax) return (null, '总时间不能超过 99:59');
  return (total, null);
}

String? validateEquipmentName(String v) => _len(v, '装备名称', 1, Limits.equipmentName,
    emptyMsg: '请填写装备名称');

String? validateEquipmentNotes(String v) {
  if (v.trim().length > Limits.equipmentNotes) return '备注不能超过 ${Limits.equipmentNotes} 字';
  return null;
}

/// 饮用日期：必填、合法日期且不晚于今天。
String? validateDrinkDate(String? v) {
  if (v == null || v.trim().isEmpty) return '请选择日期';
  if (parseYmd(v) == null) return '请选择日期';
  if (!isValidYmd(v)) return '日期不能晚于今天';
  return null;
}

/// 饮用克数：必填，1–500 的整数。
String? validateDrinkGrams(String v) {
  if (v.trim().isEmpty) return '请填写克数';
  final n = parseIntStrict(v);
  if (n == null || n < Limits.drinkGramsMin || n > Limits.drinkGramsMax) {
    return '克数需为 ${Limits.drinkGramsMin}–${Limits.drinkGramsMax} 的整数';
  }
  return null;
}
