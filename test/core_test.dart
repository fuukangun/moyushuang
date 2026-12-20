import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/derived.dart';
import 'package:moyushuang/core/formatters.dart';
import 'package:moyushuang/core/normalize.dart';
import 'package:moyushuang/core/validators.dart';
import 'package:moyushuang/data/backup/canonical_json.dart';
import 'package:moyushuang/data/backup/checksum.dart';

void main() {
  group('normalize', () {
    test('去首尾空白、折叠连续空白、英文小写', () {
      expect(normalize('  Hello   World  '), 'hello world');
      expect(normalize('花魁\t8.0'), '花魁 8.0');
    });

    test('beanKey 对空白与大小写等价', () {
      expect(
        beanKey(' 花魁  8.0 ', ' 某某  烘焙 '),
        beanKey('花魁 8.0', '某某 烘焙'),
      );
      expect(beanKey('Geisha', 'Roaster'), beanKey('geisha', 'roaster'));
      expect(beanKey('花魁', 'A'), isNot(beanKey('花魁', 'B')));
    });

    test('equipmentKey 区分装备类型', () {
      expect(
        equipmentKey('filter', ' Hario  V60 '),
        equipmentKey('filter', 'hario v60'),
      );
      expect(
        equipmentKey('filter', 'C40'),
        isNot(equipmentKey('grinder', 'C40')),
      );
    });

    test('planKey 按豆款隔离', () {
      expect(planKey('b1', ' 日常 手冲 '), planKey('b1', '日常 手冲'));
      expect(planKey('b1', '日常手冲'), isNot(planKey('b2', '日常手冲')));
    });
  });

  group('派生计算', () {
    test('克价', () {
      expect(pricePerGramLabel(12800, 200), '¥0.64/g');
      expect(pricePerGramLabel(9900, 227), '¥0.44/g');
      expect(pricePerGramLabel(null, 200), '—');
      expect(pricePerGramLabel(0, 200), '—');
      expect(pricePerGramCents(11800, 200), 59);
    });

    test('平均克价', () {
      expect(averagePricePerGramLabel(34500, 627), '¥0.55/g');
      expect(averagePricePerGramLabel(0, 0), '—');
    });

    test('粉水比', () {
      expect(ratioLabel(150, 240), '1:16');
      expect(ratioLabel(150, 230), '1:15.3');
      expect(ratioLabel(150, 225), '1:15');
      expect(ratioLabel(null, 240), isNull);
      expect(ratioLabel(150, 0), isNull);
    });

    test('最大余数法合计恒为 100', () {
      expect(largestRemainder([2, 1]), [67, 33]);
      expect(largestRemainder([1, 1, 1, 1, 1, 1]), [17, 17, 17, 17, 16, 16]);
      expect(largestRemainder([3]), [100]);
      expect(largestRemainder([0, 0]), [0, 0]);
    });

    test('粉量展示', () {
      expect(doseTenthsLabel(150), '15');
      expect(doseTenthsLabel(155), '15.5');
      expect(doseTenthsLabel(null), '—');
      expect(gramsToTenths(15.5), 155);
    });

    test('日历方块克数展示', () {
      expect(drinkGramsBlockLabel(30), '30g');
      expect(drinkGramsBlockLabel(999), '999g');
      expect(drinkGramsBlockLabel(1000), '1.0kg');
      expect(drinkGramsBlockLabel(1049), '1.0kg');
      expect(drinkGramsBlockLabel(1050), '1.1kg');
      expect(drinkGramsBlockLabel(1234), '1.2kg');
      expect(drinkGramsBlockLabel(1250), '1.3kg');
      expect(drinkGramsBlockLabel(5000), '5.0kg');
    });

    test('建议带出克数', () {
      expect(suggestedDrinkGrams(null), isNull);
      expect(suggestedDrinkGrams(150), 15);
      expect(suggestedDrinkGrams(155), 16);
      expect(suggestedDrinkGrams(154), 15);
      expect(suggestedDrinkGrams(10), 1);
      expect(suggestedDrinkGrams(0), isNull);
      expect(suggestedDrinkGrams(4), isNull);
      expect(suggestedDrinkGrams(5), 1);
      expect(suggestedDrinkGrams(5001), isNull);
      expect(suggestedDrinkGrams(5000), 500);
    });

    test('星期、日标题与同月判断', () {
      expect(weekdayCn(DateTime(2026, 12, 20)), '周日');
      expect(weekdayCn(DateTime(2026, 12, 21)), '周一');
      expect(weekdayCn(DateTime(2026, 12, 26)), '周六');
      expect(dayTitleLabel(DateTime(2026, 12, 20)), '12月20日 周日');
      expect(dayTitleLabel(DateTime(2026, 1, 5)), '1月5日 周一');
      expect(sameMonth(DateTime(2026, 12, 1), DateTime(2026, 12, 31)), isTrue);
      expect(sameMonth(DateTime(2026, 12, 1), DateTime(2027, 1, 1)), isFalse);
      expect(sameMonth(DateTime(2025, 12, 1), DateTime(2026, 12, 1)), isFalse);
    });
  });

  group('格式化', () {
    test('金额', () {
      expect(formatMoney(12800), '¥128.00');
      expect(formatMoneyPlain(5), '0.05');
      expect(formatMoneyInput(128000), '1,280.00');
      expect(parseMoneyToCents('1,280.50'), 128050);
      expect(parseMoneyToCents('128'), 12800);
      expect(parseMoneyToCents('128.5'), 12850);
      expect(parseMoneyToCents('12.345'), isNull);
      expect(parseMoneyToCents('abc'), isNull);
    });

    test('金额输入清洗', () {
      expect(sanitizeMoneyInput('12.345'), '12.34');
      expect(sanitizeMoneyInput('1.2.3'), '1.23');
      expect(sanitizeMoneyInput('¥ 9 9'), '99');
    });

    test('时长与日期', () {
      expect(formatDuration(150), '2:30');
      expect(formatDuration(0), '0:00');
      expect(ymd(DateTime(2026, 1, 5)), '2026-01-05');
      expect(parseYmd('2026-02-30'), isNull);
      expect(parseYmd('2026-02-28'), DateTime(2026, 2, 28));
      expect(formatMonthCn(DateTime(2026, 12, 1)), '2026年12月');
      expect(nextMonth(DateTime(2026, 12, 1)), DateTime(2027, 1, 1));
      expect(prevMonth(DateTime(2026, 1, 1)), DateTime(2025, 12, 1));
      expect(monthRange(DateTime(2026, 12, 1)), ('2026-12-01', '2027-01-01'));
      expect(backupTimestamp(DateTime(2026, 12, 19, 9, 5, 3)), '20261219-090503');
      expect(localIsoWithOffset(DateTime.utc(2026, 12, 19, 1, 2, 3)).startsWith('2026-12-19T'), isTrue);
    });

    test('粉量与整数解析', () {
      expect(parseDoseTenths('15'), 150);
      expect(parseDoseTenths('15.5'), 155);
      expect(parseDoseTenths('15.55'), isNull);
      expect(parseIntStrict('200'), 200);
      expect(parseIntStrict('2.0'), isNull);
    });
  });

  group('校验器', () {
    test('豆款字段', () {
      expect(validateBeanName(''), '请填写品名');
      expect(validateBeanName('a' * 31), '品名不能超过 30 字');
      expect(validateBeanName('花魁 8.0'), isNull);
      expect(validateRoaster(''), '请填写烘焙商');
      expect(validateVariety(''), '请填写豆种');
      expect(validateOrigin(''), isNull);
      expect(validateOrigin('a' * 41), isNotNull);
      expect(validateEstate(''), isNull);
      expect(validateEstate('a' * 30), isNull);
      expect(validateEstate('a' * 31), '庄园不能超过 30 字');
      expect(validateAltitude(''), isNull);
      expect(validateAltitude('1900–2100m'), isNull);
      expect(validateAltitude('a' * 21), '海拔不能超过 20 字');
      expect(validateStation(''), isNull);
      expect(validateStation('a' * 30), isNull);
      expect(validateStation('a' * 31), '处理站不能超过 30 字');
      expect(validateProcess(''), '请填写处理法');
      expect(validateFlavorNotes(''), '请填写风味描述');
      expect(validateBagNotes('a' * 301), '备注不能超过 300 字');
    });

    test('购买袋字段', () {
      expect(validateWeight(''), '请填写规格');
      expect(validateWeight('0'), isNotNull);
      expect(validateWeight('100000'), isNotNull);
      expect(validateWeight('200'), isNull);
      expect(validatePrice(''), '请填写价格');
      expect(validatePrice('0'), isNotNull);
      expect(validatePrice('128.00'), isNull);
      expect(validateRoastDate(null), '请选择烘焙日期');
      expect(validateRoastDate('2999-01-01'), '烘焙日期不能晚于今天');
      expect(validateOptionalDate(null, '购买日期'), isNull);
    });

    test('方案字段', () {
      expect(validatePlanName(''), '请填写方案名');
      expect(validateGrindSetting(''), '请填写研磨度');
      expect(parseDoseField(''), (null, null));
      expect(parseDoseField('15.5'), (155, null));
      expect(parseDoseField('500.1').$2, isNotNull);
      expect(parseWaterField('240'), (240, null));
      expect(parseWaterField('0').$2, isNotNull);
      expect(parseTempField('92'), (92, null));
      expect(parseTempField('101').$2, isNotNull);
      expect(parseTimeField('2', '30'), (150, null));
      expect(parseTimeField('0', '0').$2, isNotNull);
      expect(parseTimeField('', '30'), (30, null));
      expect(parseTimeField('1', '60').$2, isNotNull);
    });

    test('装备字段', () {
      expect(validateEquipmentName(''), '请填写装备名称');
      expect(validateEquipmentName('a' * 31), '装备名称不能超过 30 字');
      expect(validateEquipmentName('Hario V60 02'), isNull);
      expect(validateEquipmentNotes('a' * 101), '备注不能超过 100 字');
    });

    test('饮用日期与克数', () {
      final now = DateTime.now();
      final today = ymd(now);
      final tomorrow = ymd(now.add(const Duration(days: 1)));
      expect(validateDrinkDate(null), '请选择日期');
      expect(validateDrinkDate(''), '请选择日期');
      expect(validateDrinkDate('2026-02-30'), '请选择日期');
      expect(validateDrinkDate('2026/12/20'), '请选择日期');
      expect(validateDrinkDate(tomorrow), '日期不能晚于今天');
      expect(validateDrinkDate(today), isNull);
      expect(validateDrinkDate('2026-01-01'), isNull);

      expect(validateDrinkGrams(''), '请填写克数');
      expect(validateDrinkGrams('   '), '请填写克数');
      expect(validateDrinkGrams('0'), '克数需为 1–500 的整数');
      expect(validateDrinkGrams('501'), '克数需为 1–500 的整数');
      expect(validateDrinkGrams('15.5'), '克数需为 1–500 的整数');
      expect(validateDrinkGrams('abc'), '克数需为 1–500 的整数');
      expect(validateDrinkGrams('-1'), '克数需为 1–500 的整数');
      expect(validateDrinkGrams('1'), isNull);
      expect(validateDrinkGrams('15'), isNull);
      expect(validateDrinkGrams('500'), isNull);
    });
  });

  group('Canonical JSON 与校验和', () {
    test('键序、无空白、数字与特殊值', () {
      final json = canonicalJson({
        'b': 1,
        'a': [true, null, '中文', DoseGrams(155), 15.0, 0.5],
      });
      expect(json, '{"a":[true,null,"中文",15.5,15,0.5],"b":1}');
      expect(canonicalJson({'z': '引号"与\\反斜杠\n'}), '{"z":"引号\\"与\\\\反斜杠\\n"}');
    });

    test('键序不影响校验和', () {
      final a = checksumOf({'b': 2, 'a': [1, 2, 3]});
      final b = checksumOf({'a': [1, 2, 3], 'b': 2});
      expect(a, b);
      expect(a, matches(RegExp(r'^sha256:[0-9a-f]{64}$')));
    });

    test('不同内容产生不同校验和', () {
      expect(checksumOf({'a': 1}), isNot(checksumOf({'a': 2})));
    });
  });
}
