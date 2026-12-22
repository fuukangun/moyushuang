import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/equipment_repository.dart';
import 'package:moyushuang/data/repositories/plan_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:moyushuang/ui/pages/bean_detail_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const String _steps1 = '闷蒸 30g / 30s，两段注水至 240g。';
const String _notes1 = '前段偏酸可延长闷蒸 5 秒，尾段放慢注水，甜感更明显。';
const String _steps2 = '粉水比 1:10，冰块 100g，闷蒸后快速注水。';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
  await tester.pumpAndSettle();
}

Finder _planSem(String label) => find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == label,
    );

bool? _planExpanded(WidgetTester tester, String label) {
  final w = tester.widget<Semantics>(_planSem(label));
  return w.properties.expanded;
}

Future<String> _seed(AppDatabase db) async {
  final equipmentRepo = EquipmentRepository(db);
  final beanRepo = BeanRepository(db);
  final planRepo = PlanRepository(db);

  final filter = await equipmentRepo.create(
    type: EquipmentType.filter,
    name: 'Hario V60 02',
    filterType: FilterType.v60,
  );
  final grinder = await equipmentRepo.create(
    type: EquipmentType.grinder,
    name: 'Comandante C40',
  );
  final bean = await beanRepo.createBeanWithFirstBag(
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

  // 方案 1：当前常用，同时有步骤要点与备注
  await planRepo.savePlan(
    beanId: bean.id,
    draft: PlanDraft(
      name: '日常手冲',
      filterEquipmentId: filter.id,
      grinderEquipmentId: grinder.id,
      grindSetting: '22 格',
      doseTenths: 150,
      waterMl: 240,
      waterTempC: 92,
      totalTimeSeconds: 150,
      steps: _steps1,
      notes: _notes1,
    ),
  );
  // 方案 2：只有步骤要点
  await planRepo.savePlan(
    beanId: bean.id,
    draft: PlanDraft(
      name: '冰手冲',
      filterEquipmentId: filter.id,
      grindSetting: '26 格',
      doseTenths: 150,
      waterMl: 150,
      waterTempC: 90,
      totalTimeSeconds: 120,
      steps: _steps2,
    ),
  );
  // 方案 3：既无步骤要点也无备注
  await planRepo.savePlan(
    beanId: bean.id,
    draft: PlanDraft(
      name: '随手冲',
      filterEquipmentId: filter.id,
      grindSetting: '24 格',
      doseTenths: 150,
      waterMl: 225,
      waterTempC: 92,
    ),
  );
  return bean.id;
}

Future<void> _pumpDetail(WidgetTester tester, AppDatabase db, String beanId) async {
  // 高视口让三套方案全部处于可见范围，便于直接断言与点击
  tester.view.physicalSize = const Size(1170, 4800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: BeanDetailPage(beanId: beanId),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase db;
  late String beanId;

  Future<void> setupDb(WidgetTester tester) async {
    await tester.runAsync(() async {
      db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfiNoIsolate,
        singleInstance: false,
      );
      beanId = await _seed(db);
    });
    addTearDown(() async {
      await db.close();
    });
  }

  testWidgets('进入详情：方案卡默认展开，步骤要点与备注全文可见，语义为已展开', (tester) async {
    await setupDb(tester);
    await _pumpDetail(tester, db, beanId);
    expect(tester.takeException(), isNull);

    // 两套有内容的方案都展开：步骤要点 2 个（日常手冲、冰手冲），备注 1 个（仅日常手冲）
    expect(find.text('步骤要点'), findsNWidgets(2));
    expect(find.text('风味与调整备注'), findsOneWidget);
    expect(find.text(_notes1), findsOneWidget);
    expect(tester.widget<Text>(find.text(_notes1)).maxLines, isNull);
    expect(tester.widget<Text>(find.text(_steps1)).maxLines, isNull);
    expect(tester.widget<Text>(find.text(_steps2)).maxLines, isNull);
    expect(find.textContaining('甜感更明显'), findsOneWidget);

    expect(_planSem('方案 日常手冲，已展开'), findsOneWidget);
    expect(_planSem('方案 冰手冲，已展开'), findsOneWidget);
    // 无内容方案：不声明展开状态、不可作为按钮
    expect(_planExpanded(tester, '方案 随手冲'), isNull);
    final plain = tester.widget<Semantics>(_planSem('方案 随手冲'));
    expect(plain.properties.button, isFalse);
    // 有内容方案：按钮语义
    final rich = tester.widget<Semantics>(_planSem('方案 日常手冲，已展开'));
    expect(rich.properties.button, isTrue);
  });

  testWidgets('点击方案卡：收起为一行摘要并更新语义，再次点击恢复展开', (tester) async {
    await setupDb(tester);
    await _pumpDetail(tester, db, beanId);

    await tester.tap(find.text('日常手冲'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 收起：备注隐藏，步骤要点保留但为单行省略
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
    expect(_planSem('方案 日常手冲，已展开'), findsNothing);
    expect(_planExpanded(tester, '方案 日常手冲，已收起'), isFalse);
    expect(find.text('风味与调整备注'), findsNothing);
    expect(find.textContaining('甜感更明显'), findsNothing);
    expect(find.text('步骤要点'), findsNWidgets(2));
    final collapsedSteps = tester.widget<Text>(find.text(_steps1));
    expect(collapsedSteps.maxLines, 1);
    expect(collapsedSteps.overflow, TextOverflow.ellipsis);
    // 另一套不受影响
    expect(_planSem('方案 冰手冲，已展开'), findsOneWidget);
    expect(tester.widget<Text>(find.text(_steps2)).maxLines, isNull);

    await tester.tap(find.text('日常手冲'));
    await tester.pumpAndSettle();
    expect(_planSem('方案 日常手冲，已展开'), findsOneWidget);
    expect(_planExpanded(tester, '方案 日常手冲，已展开'), isTrue);
    expect(find.text('风味与调整备注'), findsOneWidget);
    expect(tester.widget<Text>(find.text(_notes1)).maxLines, isNull);
    expect(tester.widget<Text>(find.text(_steps1)).maxLines, isNull);
  });

  testWidgets('多套方案互不影响；无内容方案不可切换；点「⋯」菜单不改变展开状态', (tester) async {
    await setupDb(tester);
    await _pumpDetail(tester, db, beanId);

    // 收起方案 1，再收起方案 2
    await tester.tap(find.text('日常手冲'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('冰手冲'));
    await tester.pumpAndSettle();
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
    expect(_planSem('方案 冰手冲，已收起'), findsOneWidget);
    // 两套都只保留一行步骤要点；冰手冲本无备注，收起后不出现备注标签
    expect(find.text('步骤要点'), findsNWidgets(2));
    expect(find.text('风味与调整备注'), findsNothing);
    expect(tester.widget<Text>(find.text(_steps1)).maxLines, 1);
    expect(tester.widget<Text>(find.text(_steps2)).maxLines, 1);

    // 无步骤要点且无备注的方案点击后不变
    await tester.tap(find.text('随手冲'));
    await tester.pumpAndSettle();
    expect(_planExpanded(tester, '方案 随手冲'), isNull);
    expect(find.text('步骤要点'), findsNWidgets(2));

    // 点方案 1 的「⋯」菜单：弹出菜单但不切换展开状态
    await tester.tap(find.byTooltip('方案操作').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
    expect(find.text('风味与调整备注'), findsNothing);

    // 点击空白处关闭菜单，状态不变
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsNothing);
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
    expect(_planSem('方案 冰手冲，已收起'), findsOneWidget);

    // 再点方案 2 标题恢复展开，不影响方案 1
    await tester.tap(find.text('冰手冲'));
    await tester.pumpAndSettle();
    expect(_planSem('方案 冰手冲，已展开'), findsOneWidget);
    expect(tester.widget<Text>(find.text(_steps2)).maxLines, isNull);
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
  });

  testWidgets('停留页面期间设为当前常用：列表重排后已手动收起的卡片仍保持收起', (tester) async {
    await setupDb(tester);
    await _pumpDetail(tester, db, beanId);
    final container = ProviderScope.containerOf(tester.element(find.byType(BeanDetailPage)));

    await tester.tap(find.text('日常手冲'));
    await tester.pumpAndSettle();
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);

    final detail = container.read(beanDetailProvider(beanId)).valueOrNull!;
    final ice = detail.plans.firstWhere((v) => v.plan.name == '冰手冲').plan;
    await tester.runAsync(() async {
      await PlanRepository(db).setCurrent(ice.id);
    });
    container.read(dataVersionProvider.notifier).state++;
    await _settle(tester);
    expect(tester.takeException(), isNull);
    // 已设为当前常用（排到第一），日常手冲仍保持手动收起
    expect(find.text('当前常用'), findsOneWidget);
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
    expect(find.text('风味与调整备注'), findsNothing);
  });

  testWidgets('新增方案后回到详情：已手动收起的方案保持收起，新方案默认展开', (tester) async {
    await setupDb(tester);
    await _pumpDetail(tester, db, beanId);
    final container = ProviderScope.containerOf(tester.element(find.byType(BeanDetailPage)));

    await tester.tap(find.text('日常手冲'));
    await tester.pumpAndSettle();
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);

    final detail = container.read(beanDetailProvider(beanId)).valueOrNull!;
    final filterId = detail.plans.first.plan.filterEquipmentId;
    await tester.runAsync(() async {
      await PlanRepository(db).savePlan(
        beanId: beanId,
        draft: PlanDraft(
          name: '新方案',
          filterEquipmentId: filterId,
          grindSetting: '23 格',
          doseTenths: 150,
          waterMl: 240,
          waterTempC: 92,
          steps: '新方案的步骤要点。',
        ),
      );
    });
    container.read(dataVersionProvider.notifier).state++;
    await _settle(tester);
    expect(tester.takeException(), isNull);
    // 新方案默认展开；原先手动收起的方案仍保持收起
    expect(_planSem('方案 新方案，已展开'), findsOneWidget);
    expect(find.text('新方案的步骤要点。'), findsOneWidget);
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
    expect(find.text('风味与调整备注'), findsNothing);
  });

  testWidgets('页面内刷新保持手动收起状态；离开再进入恢复默认展开', (tester) async {
    await setupDb(tester);
    await _pumpDetail(tester, db, beanId);
    final container = ProviderScope.containerOf(tester.element(find.byType(BeanDetailPage)));

    await tester.tap(find.text('日常手冲'));
    await tester.pumpAndSettle();
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
    final before = container.read(beanDetailProvider(beanId)).valueOrNull;
    expect(before, isNotNull);

    // 触发页面数据刷新（同 dataVersionProvider 自增 / 设为当前常用后的重读路径）
    container.read(dataVersionProvider.notifier).state++;
    await _settle(tester);
    expect(tester.takeException(), isNull);
    final after = container.read(beanDetailProvider(beanId)).valueOrNull;
    expect(after, isNotNull);
    expect(identical(before, after), isFalse);
    // 手动收起保留，方案 2 仍默认展开
    expect(_planSem('方案 日常手冲，已收起'), findsOneWidget);
    expect(_planSem('方案 冰手冲，已展开'), findsOneWidget);
    expect(find.text('风味与调整备注'), findsNothing);

    // 离开再进入（整棵树重建）→ 恢复全部默认展开
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: BeanDetailPage(beanId: beanId),
        ),
      ),
    );
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(_planSem('方案 日常手冲，已展开'), findsOneWidget);
    expect(_planSem('方案 冰手冲，已展开'), findsOneWidget);
    expect(find.text('风味与调整备注'), findsOneWidget);
    expect(tester.widget<Text>(find.text(_notes1)).maxLines, isNull);
  });
}
