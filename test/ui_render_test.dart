import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/models/bean_detail.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/data/models/stats.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/equipment_repository.dart';
import 'package:moyushuang/data/repositories/plan_repository.dart';
import 'package:moyushuang/data/repositories/stats_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:moyushuang/ui/pages/bean_detail_page.dart';
import 'package:moyushuang/ui/pages/stats_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase db;
  late BeanRepository beanRepo;
  late PlanRepository planRepo;
  late EquipmentRepository equipmentRepo;
  late StatsRepository statsRepo;
  late String beanId;
  late BeanDetail beanDetail;
  late String plainBeanId;
  late BeanDetail plainBeanDetail;
  late AnnualStats annual2026;
  late MonthlyStats monthlyDec;
  late int earliestYear;

  Future<String> seedPrdExample() async {
    final filter = await equipmentRepo.create(
      type: EquipmentType.filter,
      name: 'Hario V60 02',
      filterType: FilterType.v60,
    );
    final grinder = await equipmentRepo.create(
      type: EquipmentType.grinder,
      name: 'Comandante C40',
    );

    BagDraft bag(int price, int weight, String purchaseDate, {String? notes}) => BagDraft(
          weightGrams: weight,
          priceCents: price,
          roastDate: '2026-01-01',
          purchaseDate: purchaseDate,
          purchaseChannel: '淘宝',
          status: BagStatus.drinking,
          openedDate: '2026-01-02',
          notes: notes,
        );

    final beanA = await beanRepo.createBeanWithFirstBag(
      const BeanDraft(
        name: '花魁 8.0',
        roaster: '某某烘焙',
        variety: '原生种',
        origin: '埃塞俄比亚 · 古吉 · 罕贝拉',
        estate: '罕贝拉合作社',
        altitude: '2000–2300m',
        station: '罕贝拉处理站',
        process: '日晒',
        roastLevel: RoastLevel.light,
        flavorNotes: '柑橘、白桃、茉莉',
        repurchase: Repurchase.yes,
      ),
      bag(9900, 227, '2026-01-15', notes: '香气很足，白桃感明显。'),
    );
    await beanRepo.addBagToBean(beanA.id, bag(11800, 200, '2026-12-10'));
    await beanRepo.addBagToBean(beanA.id, bag(12800, 200, '2026-12-12'));

    await planRepo.savePlan(
      beanId: beanA.id,
      draft: PlanDraft(
        name: '日常手冲',
        filterEquipmentId: filter.id,
        grinderEquipmentId: grinder.id,
        grindSetting: '22 格',
        doseTenths: 150,
        waterMl: 240,
        waterTempC: 92,
        totalTimeSeconds: 150,
        steps: '闷蒸 30g / 30s，两段注水至 240g。',
      ),
    );

    await beanRepo.createBeanWithFirstBag(
      const BeanDraft(
        name: '耶加雪菲',
        roaster: '某某烘焙',
        variety: '原生种',
        origin: '埃塞俄比亚 · 耶加雪菲',
        process: '水洗',
        roastLevel: RoastLevel.medium,
        flavorNotes: '柠檬、茉莉',
        repurchase: Repurchase.yes,
      ),
      bag(10800, 200, '2026-03-05'),
    );
    await beanRepo.createBeanWithFirstBag(
      const BeanDraft(
        name: '肯尼亚',
        roaster: '山野咖啡',
        variety: 'SL28',
        origin: '肯尼亚 · 涅里',
        process: '水洗',
        roastLevel: RoastLevel.light,
        flavorNotes: '乌梅、番茄、红糖',
        repurchase: Repurchase.no,
      ),
      bag(8800, 200, '2026-07-08'),
    );
    return beanA.id;
  }

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
      singleInstance: false,
    );
    beanRepo = BeanRepository(db);
    planRepo = PlanRepository(db);
    equipmentRepo = EquipmentRepository(db);
    statsRepo = StatsRepository(db);
    beanId = await seedPrdExample();
    beanDetail = (await beanRepo.detail(beanId))!;
    final plain = (await beanRepo.listValid()).firstWhere((b) => b.name == '耶加雪菲');
    plainBeanId = plain.id;
    plainBeanDetail = (await beanRepo.detail(plain.id))!;
    annual2026 = await statsRepo.annual(2026);
    monthlyDec = await statsRepo.monthly(DateTime(2026, 12, 1));
    earliestYear = (await statsRepo.earliestPurchaseYear()) ?? 2026;
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('豆款详情页按效果图渲染完整内容', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          beanDetailProvider.overrideWith((ref, id) async {
            return id == beanId ? beanDetail : null;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: BeanDetailPage(beanId: beanId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('花魁 8.0'), findsOneWidget);
    expect(find.text('编辑豆款'), findsOneWidget);
    expect(find.text('累计购买'), findsOneWidget);
    expect(find.text('累计花费'), findsOneWidget);
    expect(find.text('累计克价'), findsOneWidget);
    expect(find.text('最近一袋克价'), findsOneWidget);
    // 汇总卡数值：3 袋 / ¥345.00 / 累计克价 34500÷627≈¥0.55/g / 最近一袋 12800÷200=¥0.64/g
    expect(find.text('3 袋'), findsOneWidget);
    expect(find.text('¥345.00'), findsOneWidget);
    expect(find.text('¥0.55/g'), findsOneWidget);
    expect(find.text('¥0.64/g'), findsOneWidget);
    // 两行两列布局：累计购买与累计花费同一行，累计克价与最近一袋克价同一行
    final row1Y = tester.getCenter(find.text('累计购买')).dy;
    expect(tester.getCenter(find.text('累计花费')).dy, row1Y);
    final row2Y = tester.getCenter(find.text('累计克价')).dy;
    expect(tester.getCenter(find.text('最近一袋克价')).dy, row2Y);
    expect(row2Y, greaterThan(row1Y));
    expect(find.text('产地/产区'), findsOneWidget);
    // 庄园/海拔/处理站：位于产地/产区之后、豆种/处理法之前；庄园与海拔同一行，处理站单独一行
    expect(find.text('庄园'), findsOneWidget);
    expect(find.text('罕贝拉合作社'), findsOneWidget);
    expect(find.text('海拔'), findsOneWidget);
    expect(find.text('2000–2300m'), findsOneWidget);
    expect(find.text('处理站'), findsOneWidget);
    expect(find.text('罕贝拉处理站'), findsOneWidget);
    final originY = tester.getCenter(find.text('产地/产区')).dy;
    final estateY = tester.getCenter(find.text('庄园')).dy;
    final stationY = tester.getCenter(find.text('处理站')).dy;
    final processY = tester.getCenter(find.text('处理法')).dy;
    expect(estateY, greaterThan(originY));
    expect(tester.getCenter(find.text('海拔')).dy, estateY);
    expect((tester.getCenter(find.text('罕贝拉处理站')).dy - stationY).abs(), lessThan(2));
    expect(stationY, greaterThan(estateY));
    expect(processY, greaterThan(stationY));
    expect(find.text('是否回购'), findsOneWidget);
    expect(find.text('风味描述'), findsOneWidget);
    expect(find.text('冲煮方案'), findsOneWidget);
    expect(find.text('添加方案'), findsOneWidget);
    expect(find.text('日常手冲'), findsOneWidget);
    expect(find.text('当前常用'), findsOneWidget);
    expect(find.text('步骤要点'), findsOneWidget);
    // 冲煮方案已去掉总时间
    expect(find.text('总时间'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('— 已显示全部购买记录 —'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('购买记录'), findsOneWidget);
    expect(find.text('添加一袋'), findsOneWidget);
    expect(find.text('— 已显示全部购买记录 —'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('豆款详情未填写的庄园/海拔/处理站不展示', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          beanDetailProvider.overrideWith((ref, id) async {
            return id == plainBeanId ? plainBeanDetail : null;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: BeanDetailPage(beanId: plainBeanId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('产地/产区'), findsOneWidget);
    expect(find.text('豆种'), findsOneWidget);
    expect(find.text('处理法'), findsOneWidget);
    expect(find.text('庄园'), findsNothing);
    expect(find.text('海拔'), findsNothing);
    expect(find.text('处理站'), findsNothing);
  });

  testWidgets('统计页年报表与月报表渲染及年份切换', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          statsReportTypeProvider.overrideWith((ref) => StatsReportType.annual),
          statsYearProvider.overrideWith((ref) => 2026),
          statsEarliestYearProvider.overrideWith((ref) async => earliestYear),
          annualStatsProvider.overrideWith((ref, year) async {
            if (year == 2026) return annual2026;
            return AnnualStats(
              year: year,
              bagCount: 0,
              totalCents: 0,
              totalGrams: 0,
              monthlyCents: List<int>.filled(12, 0),
              roasters: const [],
              processes: const [],
              roastLevels: const [],
            );
          }),
          statsProvider.overrideWith((ref, month) async => monthlyDec),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: StatsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('购买统计'), findsOneWidget);
    expect(find.text('按年或按月回看'), findsOneWidget);
    expect(find.text('年报表'), findsOneWidget);
    expect(find.text('月报表'), findsOneWidget);
    expect(find.text('2026年'), findsOneWidget);
    expect(find.text('年度总花费'), findsOneWidget);
    expect(find.text('¥541.00'), findsOneWidget);
    expect(find.text('每月购买花费'), findsOneWidget);
    expect(find.text('12月 · ¥246.00'), findsOneWidget);

    // 点击折线图最左侧（1 月位置）：高亮切换并更新读数
    final chart = find.bySemanticsLabel(RegExp('每月购买花费折线图'));
    final chartRect = tester.getRect(chart);
    await tester.tapAt(Offset(chartRect.left + 2, chartRect.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('1月 · ¥99.00'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.text('统计口径：按购买日期所在年份；未填写购买日期的购买袋不计入。'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    // 三张占比卡合并为单个「占比统计」分区，默认按烘焙商展示
    expect(find.text('占比统计'), findsOneWidget);
    expect(find.text('按花费'), findsOneWidget);
    expect(find.text('烘焙商花费占比'), findsNothing);
    expect(find.text('处理法花费占比'), findsNothing);
    expect(find.text('烘焙程度花费占比'), findsNothing);
    expect(find.text('烘焙商'), findsOneWidget);
    expect(find.text('¥453.00 · 84%'), findsOneWidget);
    expect(find.text('¥88.00 · 16%'), findsOneWidget);
    expect(find.text('¥345.00 · 64%'), findsNothing);

    // 下拉切换到处理法
    await tester.tap(find.text('烘焙商'));
    await tester.pumpAndSettle();
    expect(find.text('选择统计维度'), findsOneWidget);
    expect(find.text('烘焙商').hitTestable(), findsWidgets);
    await tester.tap(find.text('处理法').last);
    await tester.pumpAndSettle();
    expect(find.text('处理法'), findsOneWidget);
    expect(find.text('¥345.00 · 64%'), findsOneWidget);
    expect(find.text('¥196.00 · 36%'), findsOneWidget);
    expect(find.text('¥453.00 · 84%'), findsNothing);

    // 再切换到烘焙程度
    await tester.tap(find.text('处理法'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('烘焙程度').last);
    await tester.pumpAndSettle();
    expect(find.text('烘焙程度'), findsOneWidget);
    expect(find.text('¥433.00 · 80%'), findsOneWidget);
    expect(find.text('¥108.00 · 20%'), findsOneWidget);
    expect(find.text('¥345.00 · 64%'), findsNothing);
    expect(tester.takeException(), isNull);

    // 回到顶部并切换到上一年：空状态
    await tester.scrollUntilVisible(
      find.byTooltip('上一年'),
      -240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byTooltip('上一年'));
    await tester.pumpAndSettle();
    expect(find.text('2025年'), findsOneWidget);
    expect(find.text('2025年还没有购买记录'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 切回月报表：占比分区共用同一选择（此时为烘焙程度），也按花费统计，可下拉切回烘焙商
    await tester.tap(find.text('月报表'));
    await tester.pumpAndSettle();
    expect(find.text('购买袋数'), findsOneWidget);
    expect(find.text('占比统计'), findsOneWidget);
    expect(find.text('按花费'), findsOneWidget);
    expect(find.text('烘焙程度'), findsOneWidget);
    expect(find.text('浅烘'), findsOneWidget);
    expect(find.text('¥246.00 · 100%'), findsOneWidget);
    await tester.tap(find.text('烘焙程度'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('烘焙商').last);
    await tester.pumpAndSettle();
    expect(find.text('烘焙商'), findsOneWidget);
    expect(find.text('某某烘焙'), findsOneWidget);
    expect(find.text('¥246.00 · 100%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
