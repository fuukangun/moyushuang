import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/derived.dart';
import 'package:moyushuang/core/formatters.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/data/repositories/bag_repository.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/drink_log_repository.dart';
import 'package:moyushuang/data/repositories/equipment_repository.dart';
import 'package:moyushuang/data/repositories/plan_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:moyushuang/ui/pages/calendar_page.dart';
import 'package:moyushuang/ui/widgets/app_shell.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final month = DateTime(now.year, now.month, 1);
  final prevMonth = DateTime(now.year, now.month - 1, 1);
  final daysInMonth = DateTime(now.year, now.month + 1, 0).day;

  late AppDatabase db;
  late String beanAId; // 花魁 8.0：在喝，当前常用方案 15.5g（带出 16g）
  late String beanABagId;

  Future<AppDatabase> openDb() => AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfiNoIsolate,
        singleInstance: false,
      );

  Future<void> seed(AppDatabase d, {bool withPrevLog = false}) async {
    final equipmentRepo = EquipmentRepository(d);
    final beanRepo = BeanRepository(d);
    final planRepo = PlanRepository(d);
    final logRepo = DrinkLogRepository(d);
    final filter = await equipmentRepo.create(
      type: EquipmentType.filter,
      name: 'Hario V60 02',
      filterType: FilterType.v60,
    );
    final a = await beanRepo.createBeanWithFirstBag(
      const BeanDraft(
        name: '花魁 8.0',
        roaster: '某某烘焙',
        variety: '原生种',
        origin: '埃塞俄比亚 · 古吉 · 罕贝拉',
        process: '日晒',
        roastLevel: RoastLevel.light,
        flavorNotes: '柑橘、白桃、茉莉',
        repurchase: Repurchase.yes,
      ),
      const BagDraft(
        weightGrams: 200,
        priceCents: 12800,
        roastDate: '2026-01-01',
        purchaseDate: '2026-12-10',
        purchaseChannel: '淘宝',
        status: BagStatus.drinking,
        openedDate: '2026-12-12',
      ),
    );
    beanAId = a.id;
    beanABagId = (await BagRepository(d).listValidByBean(a.id)).first.id;
    await planRepo.savePlan(
      beanId: a.id,
      draft: PlanDraft(
        name: '日常手冲',
        filterEquipmentId: filter.id,
        grindSetting: '22 格',
        doseTenths: 155,
        waterMl: 240,
        waterTempC: 92,
        totalTimeSeconds: 150,
        steps: '闷蒸 30g / 30s',
      ),
    );
    final b = await beanRepo.createBeanWithFirstBag(
      const BeanDraft(
        name: '耶加雪菲',
        roaster: '山野咖啡',
        variety: '原生种',
        origin: '埃塞俄比亚 · 耶加雪菲',
        process: '水洗',
        roastLevel: RoastLevel.medium,
        flavorNotes: '柠檬、茉莉',
        repurchase: Repurchase.yes,
      ),
      const BagDraft(
        weightGrams: 200,
        priceCents: 10800,
        roastDate: '2026-01-01',
        status: BagStatus.drinking,
        openedDate: '2026-12-13',
      ),
    );
    await beanRepo.createBeanWithFirstBag(
      const BeanDraft(
        name: '未开封豆',
        roaster: '某某烘焙',
        variety: '原生种',
        process: '水洗',
        roastLevel: RoastLevel.medium,
        flavorNotes: '坚果',
        repurchase: Repurchase.no,
      ),
      const BagDraft(
        weightGrams: 200,
        priceCents: 8800,
        roastDate: '2026-01-01',
        status: BagStatus.unopened,
      ),
    );
    final bBagId = (await BagRepository(d).listValidByBean(b.id)).first.id;
    await logRepo.addLog(beanId: a.id, bagId: beanABagId, drunkDate: ymd(today), grams: 15);
    await logRepo.addLog(beanId: b.id, bagId: bBagId, drunkDate: ymd(today), grams: 18);
    if (withPrevLog) {
      await logRepo.addLog(
        beanId: a.id,
        bagId: beanABagId,
        drunkDate: ymd(DateTime(prevMonth.year, prevMonth.month, 10)),
        grams: 12,
      );
    }
  }

  Future<void> setupDb(WidgetTester tester, {bool withPrevLog = false}) async {
    await tester.runAsync(() async {
      db = await openDb();
      await seed(db, withPrevLog: withPrevLog);
    });
    addTearDown(() async {
      await db.close();
    });
  }

  Future<void> pumpCalendar(
    WidgetTester tester, {
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/calendar',
      routes: [
        GoRoute(
          path: '/warehouse',
          builder: (_, __) => const Scaffold(body: Center(child: Text('WAREHOUSE_PAGE'))),
        ),
        GoRoute(
          path: '/calendar',
          builder: (_, __) => const Scaffold(body: CalendarPage()),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          ...overrides,
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder dayCell(String label) => find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == label,
      );

  Finder arrow(String tooltip) => find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == tooltip,
      );

  String currentDayTitle(WidgetTester tester) {
    final finder = find.byWidgetPredicate(
      (w) =>
          w is Text &&
          w.data != null &&
          RegExp(r'^\d+月\d+日 周[一二三四五六日]$').hasMatch(w.data!),
    );
    return tester.widget<Text>(finder).data!;
  }

  testWidgets('P16 渲染：标题、月份、小计、42 格方块与当日记录', (tester) async {
    await setupDb(tester);
    await pumpCalendar(tester);
    expect(tester.takeException(), isNull);

    expect(find.text('饮豆日历'), findsOneWidget);
    expect(find.text('每天喝了什么豆、多少克'), findsOneWidget);
    expect(find.text(formatMonthCn(month)), findsOneWidget);
    expect(find.text('本月小计'), findsOneWidget);
    expect(find.text('共 2 条记录'), findsOneWidget);
    expect(find.text('1 天'), findsOneWidget);
    expect(find.text('33 g'), findsOneWidget);
    expect(find.text('2 款'), findsOneWidget);

    // 星期表头
    for (final w in const ['一', '二', '三', '四', '五', '六', '日']) {
      expect(find.text(w), findsWidgets);
    }
    // 合法日期方块数量等于当月天数；占位格补齐到 42 格（6 行 × 7 列）
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label != null &&
            RegExp(r'^\d+月\d+日，').hasMatch(w.properties.label!),
      ),
      findsNWidgets(daysInMonth),
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is ExcludeSemantics &&
            w.child is SizedBox &&
            (w.child! as SizedBox).width == double.infinity &&
            (w.child! as SizedBox).height == double.infinity,
      ),
      findsNWidgets(42 - daysInMonth),
    );
    // 当月 1 日落在正确的星期列
    final firstLabel = '${month.month}月1日，';
    final day1Cell = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          (w.properties.label ?? '').startsWith(firstLabel),
    );
    expect(day1Cell, findsOneWidget);
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    final firstHeader = weekdays[DateTime(month.year, month.month, 1).weekday - 1];
    expect(
      tester.getCenter(day1Cell).dx,
      moreOrLessEquals(tester.getCenter(find.text(firstHeader).first).dx, epsilon: 1.0),
    );

    // 图例与今天方块合计
    expect(find.text('记录条数（最多 3 个）'), findsOneWidget);
    expect(find.text('30g'), findsOneWidget);
    expect(find.text('当日合计克数'), findsOneWidget);
    expect(find.text('33g'), findsOneWidget);
    expect(
      dayCell('${month.month}月${today.day}日，2 条记录，合计 33 克'),
      findsOneWidget,
    );

    // 当日区块
    expect(find.text(dayTitleLabel(today)), findsOneWidget);
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('记一杯'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsOneWidget);
    expect(find.text('某某烘焙 · 埃塞俄比亚 · 古吉 · 罕贝拉'), findsOneWidget);
    expect(find.text('耶加雪菲'), findsOneWidget);
    expect(find.text('山野咖啡 · 埃塞俄比亚 · 耶加雪菲'), findsOneWidget);
    expect(find.text(' g'), findsNWidgets(2));
    expect(find.byIcon(Icons.more_horiz_rounded), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('有记录方块显示当日合计克数，超过 1000g 显示 kg', (tester) async {
    await setupDb(tester);
    await tester.runAsync(() async {
      final logRepo = DrinkLogRepository(db);
      for (var i = 0; i < 3; i++) {
        await logRepo.addLog(
          beanId: beanAId,
          bagId: beanABagId,
          drunkDate: ymd(today),
          grams: 400,
        );
      }
    });
    await pumpCalendar(tester);
    expect(find.text('共 5 条记录'), findsOneWidget);
    expect(find.text('1233 g'), findsOneWidget);
    expect(find.text('1.2kg'), findsOneWidget);
    expect(
      dayCell('${month.month}月${today.day}日，5 条记录，合计 1233 克'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('方块点击切换选中日，未来日期不可点，无记录日显示空状态', (tester) async {
    await setupDb(tester);
    await pumpCalendar(tester);

    expect(currentDayTitle(tester), dayTitleLabel(today));
    final otherDay = today.day > 1 ? today.day - 1 : null;
    if (otherDay != null) {
      await tester.tap(dayCell('${month.month}月$otherDay日，无记录'));
      await tester.pumpAndSettle();
      expect(
        currentDayTitle(tester),
        dayTitleLabel(DateTime(today.year, today.month, otherDay)),
      );
      expect(find.text('今天'), findsNothing);
      expect(find.text('这一天还没有记录'), findsOneWidget);
      expect(find.text('点右上角「记一杯」，记下这天喝过的豆子。'), findsOneWidget);
      expect(find.text('花魁 8.0'), findsNothing);
    }

    if (today.day < daysInMonth) {
      final before = currentDayTitle(tester);
      await tester.tap(
        dayCell('${month.month}月${today.day + 1}日，未来日期'),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(currentDayTitle(tester), before);
    }

    await tester.tap(dayCell('${month.month}月${today.day}日，2 条记录，合计 33 克'));
    await tester.pumpAndSettle();
    expect(currentDayTitle(tester), dayTitleLabel(today));
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('记一杯：空保存校验、选豆带出粉量、快捷克数、保存成功并刷新', (tester) async {
    await setupDb(tester);
    await pumpCalendar(tester);

    await tester.tap(find.text('记一杯'));
    await tester.pumpAndSettle();
    expect(find.text('记一杯'), findsNWidgets(2)); // 页面胶囊 + 弹层标题
    expect(find.text('保存记录'), findsOneWidget);
    expect(find.text('请选择在喝咖啡豆'), findsOneWidget);
    expect(find.text('仅列出有购买袋处于「在喝」的豆款'), findsOneWidget);
    for (final chip in const ['15g', '18g', '20g']) {
      expect(find.text(chip), findsOneWidget);
    }
    // 快捷克数三个选项同一行且等宽平铺（参考是否回购）
    final quickY = tester.getCenter(find.text('15g')).dy;
    expect(tester.getCenter(find.text('18g')).dy, quickY);
    expect(tester.getCenter(find.text('20g')).dy, quickY);
    final qx1 = tester.getCenter(find.text('15g')).dx;
    final qx2 = tester.getCenter(find.text('18g')).dx;
    final qx3 = tester.getCenter(find.text('20g')).dx;
    expect(qx2 - qx1, moreOrLessEquals(qx3 - qx2, epsilon: 1.0));

    // 空保存显示两条校验错误
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(find.text('请填写克数'), findsOneWidget);
    expect(find.text('请选择在喝咖啡豆'), findsNWidgets(2)); // 占位 + 错误
    expect(find.text('保存记录'), findsOneWidget);

    // 打开 P18 选豆弹层
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();
    expect(find.text('选择在喝咖啡豆'), findsOneWidget);
    expect(find.text('只列出至少有一袋处于「在喝」的豆款。'), findsOneWidget);
    expect(find.text('在喝 1 袋'), findsNWidgets(2));
    expect(find.text('未开封豆'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsNothing);

    // 选带粉量的豆款：自动带出 16 与提示
    await tester.tap(find.text('花魁 8.0').last);
    await tester.pumpAndSettle();
    expect(find.text('选择在喝咖啡豆'), findsNothing);
    expect(find.text('请选择在喝咖啡豆'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '16');
    expect(find.text('已按当前常用方案粉量带出，可修改'), findsOneWidget);

    // 再次打开 P18：选中项显示对勾
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('在喝 1 袋'), findsOneWidget);
    await tester.tap(find.text('花魁 8.0').last);
    await tester.pumpAndSettle();
    expect(find.text('选择在喝咖啡豆'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '16');

    // 输入越界克数
    await tester.enterText(find.byType(TextField), '600');
    await tester.pump();
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(find.text('克数需为 1–500 的整数'), findsOneWidget);
    expect(find.text('保存记录'), findsOneWidget);

    // 快捷 Chip 18g：清除错误并更新数值
    await tester.tap(find.text('18g'));
    await tester.pumpAndSettle();
    expect(find.text('克数需为 1–500 的整数'), findsNothing);
    expect(find.text('已按当前常用方案粉量带出，可修改'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '18');

    // 保存成功
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(find.text('保存记录'), findsNothing);
    expect(find.text('已记录：花魁 8.0 · 18g'), findsOneWidget);
    expect(find.text('共 3 条记录'), findsOneWidget);
    expect(find.text('51 g'), findsOneWidget);
    expect(find.text('51g'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('记一杯：填写后点遮罩弹出放弃确认，继续编辑保留内容，放弃后关闭', (tester) async {
    await setupDb(tester);
    await pumpCalendar(tester);

    // 未修改直接点遮罩关闭，不弹确认
    await tester.tap(find.text('记一杯'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();
    expect(find.text('保存记录'), findsNothing);
    expect(find.text('放弃本次记录？'), findsNothing);

    // 重新打开并填写克数
    await tester.tap(find.text('记一杯'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '20');
    await tester.pump();
    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();
    expect(find.text('放弃本次记录？'), findsOneWidget);
    expect(find.text('已填写的内容不会保存。'), findsOneWidget);

    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('放弃本次记录？'), findsNothing);
    expect(find.text('保存记录'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '20');

    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    expect(find.text('保存记录'), findsNothing);
    expect(find.text('共 2 条记录'), findsOneWidget);
    expect(find.text('33 g'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('P17 编辑：预填日期豆款克数，原豆款已移除或不在喝时给出提示并可保存', (tester) async {
    await setupDb(tester);
    await tester.runAsync(() async {
      final beanRepo = BeanRepository(db);
      final bagRepo = BagRepository(db);
      final logRepo = DrinkLogRepository(db);

      final removed = await beanRepo.createBeanWithFirstBag(
        const BeanDraft(
          name: '已移除豆',
          roaster: '某某烘焙',
          variety: '原生种',
          process: '水洗',
          roastLevel: RoastLevel.light,
          flavorNotes: '柑橘',
          repurchase: Repurchase.yes,
        ),
        const BagDraft(
          weightGrams: 200,
          priceCents: 9900,
          roastDate: '2026-01-01',
          status: BagStatus.drinking,
          openedDate: '2026-12-12',
        ),
      );
      final removedBag = (await bagRepo.listValidByBean(removed.id)).first;
      await logRepo.addLog(
        beanId: removed.id,
        bagId: removedBag.id,
        drunkDate: ymd(today),
        grams: 12,
      );
      await beanRepo.deleteBean(removed.id);

      final noLonger = await beanRepo.createBeanWithFirstBag(
        const BeanDraft(
          name: '不在喝豆',
          roaster: '山野咖啡',
          variety: '原生种',
          process: '水洗',
          roastLevel: RoastLevel.medium,
          flavorNotes: '坚果',
          repurchase: Repurchase.no,
        ),
        const BagDraft(
          weightGrams: 200,
          priceCents: 9900,
          roastDate: '2026-01-01',
          status: BagStatus.drinking,
          openedDate: '2026-12-12',
        ),
      );
      final noLongerBag = (await bagRepo.listValidByBean(noLonger.id)).first;
      await logRepo.addLog(
        beanId: noLonger.id,
        bagId: noLongerBag.id,
        drunkDate: ymd(today),
        grams: 14,
      );
      // 保留未开封袋使豆款不被连带删除；删除在喝袋后豆款有效但不在喝
      await beanRepo.addBagToBean(
        noLonger.id,
        const BagDraft(
          weightGrams: 200,
          priceCents: 9900,
          roastDate: '2026-01-01',
          status: BagStatus.unopened,
        ),
      );
      final bag = (await bagRepo.listValidByBean(noLonger.id))
          .firstWhere((b) => b.status == BagStatus.drinking);
      await bagRepo.deleteBag(bag.id);
    });
    await pumpCalendar(tester);
    expect(find.text('共 4 条记录'), findsOneWidget);
    expect(find.text('59 g'), findsOneWidget);
    expect(find.text('已移除'), findsOneWidget); // 记录卡上的已移除标签

    // 记录卡在折叠区外时先滚动到可见
    await tester.ensureVisible(find.text('已移除豆'));
    await tester.pumpAndSettle();

    // 编辑「已移除豆」
    await tester.tap(find.text('已移除豆'));
    await tester.pumpAndSettle();
    expect(find.text('编辑记录'), findsOneWidget);
    expect(find.text('保存修改'), findsOneWidget);
    expect(find.text(ymd(today)), findsOneWidget);
    expect(find.text('已移除'), findsNWidgets(2)); // 记录卡 + 字段标签
    expect(find.text('原豆款已移除，仅可修改克数或日期，或删除该记录。'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '12');
    // 改克数为 20 并保存
    await tester.tap(find.text('20g'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();
    expect(find.text('保存修改'), findsNothing);
    expect(find.text('已更新记录'), findsOneWidget);
    expect(find.text('67 g'), findsOneWidget);

    // 编辑「不在喝豆」
    await tester.ensureVisible(find.text('不在喝豆'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('不在喝豆'));
    await tester.pumpAndSettle();
    expect(find.text('编辑记录'), findsOneWidget);
    expect(find.text('原豆款已不在喝，仍可保存克数与日期；如需更换请选择在喝的咖啡豆。'), findsOneWidget);
    expect(find.text('已移除'), findsOneWidget); // 仅记录卡标签，字段不显示
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '14');
    // 改选在喝豆款
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();
    expect(find.text('选择在喝咖啡豆'), findsOneWidget);
    expect(find.text('在喝 1 袋'), findsNWidgets(2));
    expect(find.text('不在喝豆'), findsNWidgets(2)); // 记录卡 + P17 字段，P18 不列出
    await tester.tap(find.text('花魁 8.0').last);
    await tester.pumpAndSettle();
    expect(find.text('选择在喝咖啡豆'), findsNothing);
    expect(find.text('原豆款已不在喝，仍可保存克数与日期；如需更换请选择在喝的咖啡豆。'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '14');
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();
    expect(find.text('保存修改'), findsNothing);
    expect(find.text('已更新记录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('编辑在喝豆款记录：P18 选中项显示对勾', (tester) async {
    await setupDb(tester);
    await pumpCalendar(tester);

    await tester.tap(find.text('花魁 8.0'));
    await tester.pumpAndSettle();
    expect(find.text('编辑记录'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '15');
    expect(find.text('仅列出有购买袋处于「在喝」的豆款'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();
    expect(find.text('选择在喝咖啡豆'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('在喝 1 袋'), findsOneWidget);
    await tester.tap(find.text('花魁 8.0').last);
    await tester.pumpAndSettle();
    expect(find.text('选择在喝咖啡豆'), findsNothing);
    // 无修改直接点遮罩关闭
    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();
    expect(find.text('保存修改'), findsNothing);
    expect(find.text('共 2 条记录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('删除记录：确认弹窗、取消无变化、确认后消失并轻提示', (tester) async {
    await setupDb(tester);
    await pumpCalendar(tester);

    final cardInk = find
        .ancestor(of: find.text('花魁 8.0'), matching: find.byType(InkWell))
        .first;
    await tester.tap(
      find.descendant(of: cardInk, matching: find.byIcon(Icons.more_horiz_rounded)),
    );
    await tester.pumpAndSettle();
    expect(find.text('编辑记录'), findsOneWidget);
    expect(find.text('删除记录'), findsOneWidget);

    await tester.tap(find.text('删除记录'));
    await tester.pumpAndSettle();
    expect(find.text('删除这条记录？'), findsOneWidget);
    expect(
      find.text('将删除 ${today.month}月${today.day}日 的「花魁 8.0 · 15g」记录。删除后无法恢复。'),
      findsOneWidget,
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('删除这条记录？'), findsNothing);
    expect(find.text('共 2 条记录'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsOneWidget);

    await tester.tap(
      find.descendant(of: cardInk, matching: find.byIcon(Icons.more_horiz_rounded)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除这条记录？'), findsNothing);
    expect(find.text('已删除记录'), findsOneWidget);
    expect(find.text('共 1 条记录'), findsOneWidget);
    expect(find.text('18 g'), findsOneWidget);
    expect(find.text('18g'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsNothing);
    expect(
      dayCell('${month.month}月${today.day}日，1 条记录，合计 18 克'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('无记录月份显示 0 值；P18 空状态可「去豆仓看看」跳转豆仓', (tester) async {
    await tester.runAsync(() async {
      db = await openDb();
      final beanRepo = BeanRepository(db);
      await beanRepo.createBeanWithFirstBag(
        const BeanDraft(
          name: '未开封豆',
          roaster: '某某烘焙',
          variety: '原生种',
          process: '水洗',
          roastLevel: RoastLevel.medium,
          flavorNotes: '坚果',
          repurchase: Repurchase.no,
        ),
        const BagDraft(
          weightGrams: 200,
          priceCents: 8800,
          roastDate: '2026-01-01',
          status: BagStatus.unopened,
        ),
      );
    });
    addTearDown(() async {
      await db.close();
    });
    await pumpCalendar(tester);

    expect(find.text('共 0 条记录'), findsOneWidget);
    expect(find.text('0 天'), findsOneWidget);
    expect(find.text('0 g'), findsOneWidget);
    expect(find.text('0 款'), findsOneWidget);
    expect(find.text('这一天还没有记录'), findsOneWidget);

    await tester.tap(find.text('记一杯'));
    await tester.pumpAndSettle();
    expect(find.text('保存记录'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();
    expect(find.text('选择在喝咖啡豆'), findsOneWidget);
    expect(find.text('还没有在喝的咖啡豆'), findsOneWidget);
    expect(find.text('把豆仓里一袋豆子的状态切到「在喝」，就能在这里选择并记录。'), findsOneWidget);
    expect(find.text('去豆仓看看'), findsOneWidget);

    await tester.tap(find.text('去豆仓看看'));
    await tester.pumpAndSettle();
    expect(find.text('WAREHOUSE_PAGE'), findsOneWidget);
    expect(find.text('保存记录'), findsNothing);
    expect(find.text('选择在喝咖啡豆'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('加载失败显示重试，重试后恢复内容', (tester) async {
    await setupDb(tester);
    var fail = true;
    await pumpCalendar(
      tester,
      overrides: [
        calendarLogsProvider.overrideWith((ref, m) async {
          ref.watch(dataVersionProvider);
          if (fail) throw StateError('boom');
          return ref.watch(drinkLogRepositoryProvider).monthLogs(m);
        }),
      ],
    );
    expect(find.text('加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('加载失败'), findsNothing);
    expect(find.text('共 2 条记录'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('切换月份：上月选中最后有记录日，下月回到当月并选中今天', (tester) async {
    await setupDb(tester, withPrevLog: true);
    await pumpCalendar(tester);

    expect(find.text(formatMonthCn(month)), findsOneWidget);
    await tester.tap(arrow('上个月'));
    await tester.pumpAndSettle();
    expect(find.text(formatMonthCn(prevMonth)), findsOneWidget);
    expect(
      currentDayTitle(tester),
      dayTitleLabel(DateTime(prevMonth.year, prevMonth.month, 10)),
    );
    expect(find.text('共 1 条记录'), findsOneWidget);
    expect(find.text('12 g'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsOneWidget);

    // 下个月可用，回到当月并选中今天
    await tester.tap(arrow('下个月'));
    await tester.pumpAndSettle();
    expect(find.text(formatMonthCn(month)), findsOneWidget);
    expect(currentDayTitle(tester), dayTitleLabel(today));
    expect(find.text('共 2 条记录'), findsOneWidget);
    expect(find.text('33 g'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('最早年份的一月左箭头禁用；月份选择器可切换月份', (tester) async {
    await setupDb(tester);
    await pumpCalendar(
      tester,
      overrides: [
        calendarMonthProvider.overrideWith((ref) => DateTime(2026, 1, 1)),
        calendarSelectedDayProvider.overrideWith((ref) => DateTime(2026, 1, 1)),
      ],
    );
    expect(find.text('2026年1月'), findsOneWidget);
    final prevInk = tester.widget<InkWell>(
      find.descendant(of: arrow('上个月'), matching: find.byType(InkWell)),
    );
    expect(prevInk.onTap, isNull);
    final nextInk = tester.widget<InkWell>(
      find.descendant(of: arrow('下个月'), matching: find.byType(InkWell)),
    );
    expect(nextInk.onTap, isNotNull);
    expect(find.text('共 0 条记录'), findsOneWidget);
    expect(find.text('这一天还没有记录'), findsOneWidget);

    // 切到 2 月后左箭头恢复可用
    await tester.tap(arrow('下个月'));
    await tester.pumpAndSettle();
    expect(find.text('2026年2月'), findsOneWidget);
    expect(
      tester
          .widget<InkWell>(
            find.descendant(of: arrow('上个月'), matching: find.byType(InkWell)),
          )
          .onTap,
      isNotNull,
    );

    // 打开月份选择器切到 12 月（当月）
    await tester.tap(find.text('2026年2月'));
    await tester.pumpAndSettle();
    expect(find.text('选择年月'), findsOneWidget);
    await tester.tap(find.text('12月'));
    await tester.pumpAndSettle();
    expect(find.text(formatMonthCn(month)), findsOneWidget);
    expect(currentDayTitle(tester), dayTitleLabel(today));
    expect(find.text('共 2 条记录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('底部导航显示豆仓/日历/统计/设置四个标签且日历位于第二位', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/warehouse',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => AppShell(navigationShell: shell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/warehouse',
                  builder: (_, __) => const Center(child: Text('BRANCH_WAREHOUSE')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/calendar',
                  builder: (_, __) => const Center(child: Text('BRANCH_CALENDAR')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/stats',
                  builder: (_, __) => const Center(child: Text('BRANCH_STATS')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/settings',
                  builder: (_, __) => const Center(child: Text('BRANCH_SETTINGS')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();

    for (final label in const ['豆仓', '日历', '统计', '设置']) {
      expect(find.text(label), findsOneWidget);
    }
    final x1 = tester.getCenter(find.text('豆仓')).dx;
    final x2 = tester.getCenter(find.text('日历')).dx;
    final x3 = tester.getCenter(find.text('统计')).dx;
    final x4 = tester.getCenter(find.text('设置')).dx;
    expect(x1 < x2 && x2 < x3 && x3 < x4, isTrue);
    expect(find.text('BRANCH_WAREHOUSE'), findsOneWidget);
    expect(find.byTooltip('新增购买'), findsOneWidget);

    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(find.text('BRANCH_CALENDAR'), findsOneWidget);
    expect(find.byTooltip('新增购买'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
