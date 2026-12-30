import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/formatters.dart';
import 'package:moyushuang/core/reminder.dart';
import 'package:moyushuang/core/result.dart';
import 'package:moyushuang/core/theme/app_colors.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/data/repositories/bag_repository.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/drink_log_repository.dart';
import 'package:moyushuang/data/repositories/equipment_repository.dart';
import 'package:moyushuang/data/repositories/plan_repository.dart';
import 'package:moyushuang/data/repositories/settings_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:moyushuang/ui/pages/warehouse_page.dart';
import 'package:moyushuang/ui/widgets/common.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Seed {
  const _Seed({required this.beanAId, required this.beanBId, required this.beanCId});
  final String beanAId;
  final String beanBId;
  final String beanCId;
}

/// 让真实异步（sqlite ffi no-isolate / 底部弹层动画）推进并稳定。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
  await tester.pumpAndSettle();
}

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await _settle(tester);
}

Finder _semantics(String label) => find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == label,
    );

bool _semanticsSelected(WidgetTester tester, String label, {int index = 0}) {
  final w = tester.widget<Semantics>(_semantics(label).at(index));
  return w.properties.selected ?? false;
}

/// A 会回购（2 袋：在喝、已喝完，带一套方案；产地 + 海拔），
/// B 不会回购（未开封；有产地、未填海拔），
/// C 未标记（未开封；未填写产地、有海拔）。
Future<_Seed> _seed(AppDatabase db) async {
  final equipmentRepo = EquipmentRepository(db);
  final beanRepo = BeanRepository(db);
  final planRepo = PlanRepository(db);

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
      altitude: '2000–2300m',
      process: '日晒',
      roastLevel: RoastLevel.light,
      flavorNotes: '柑橘、白桃、茉莉',
      repurchase: Repurchase.yes,
    ),
    const BagDraft(
      weightGrams: 200,
      priceCents: 12800,
      roastDate: '2026-01-01',
      purchaseDate: '2026-12-12',
      purchaseChannel: '淘宝',
      status: BagStatus.drinking,
      openedDate: '2026-12-14',
    ),
  );
  await beanRepo.addBagToBean(
    a.id,
    const BagDraft(
      weightGrams: 200,
      priceCents: 11800,
      roastDate: '2026-01-01',
      purchaseDate: '2026-12-10',
      purchaseChannel: '淘宝',
      status: BagStatus.finished,
    ),
  );
  await planRepo.savePlan(
    beanId: a.id,
    draft: PlanDraft(
      name: '日常手冲',
      filterEquipmentId: filter.id,
      grindSetting: '22 格',
      doseTenths: 150,
      waterMl: 240,
      waterTempC: 92,
      totalTimeSeconds: 150,
      steps: '闷蒸 30g / 30s，两段注水至 240g。',
    ),
  );

  final b = await beanRepo.createBeanWithFirstBag(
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
    const BagDraft(
      weightGrams: 200,
      priceCents: 8800,
      roastDate: '2026-01-01',
      status: BagStatus.unopened,
    ),
  );

  final c = await beanRepo.createBeanWithFirstBag(
    const BeanDraft(
      name: '耶加雪菲',
      roaster: '晨光烘焙',
      variety: '原生种',
      altitude: '2100m',
      process: '水洗',
      roastLevel: RoastLevel.medium,
      flavorNotes: '柠檬、茉莉',
    ),
    const BagDraft(
      weightGrams: 200,
      priceCents: 10800,
      roastDate: '2026-01-01',
      status: BagStatus.unopened,
    ),
  );

  return _Seed(beanAId: a.id, beanBId: b.id, beanCId: c.id);
}

Future<GoRouter> _pumpWarehouse(
  WidgetTester tester,
  AppDatabase db, {
  List<Override> overrides = const [],
  ThemeData? theme,
}) async {
  // 高视口便于一屏渲染全部 4 张卡片与完整筛选面板，避免滚动干扰断言。
  tester.view.physicalSize = const Size(1170, 3600);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final router = GoRouter(
    initialLocation: '/warehouse',
    routes: [
      GoRoute(
        path: '/warehouse',
        builder: (_, __) => const Scaffold(body: WarehousePage()),
      ),
      GoRoute(
        path: '/bean/:id',
        builder: (_, state) => Scaffold(
          body: Center(child: Text('BEAN_DETAIL:${state.pathParameters['id']}')),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), ...overrides],
      child: MaterialApp.router(
        theme: theme ?? AppTheme.light(),
        routerConfig: router,
      ),
    ),
  );
  await _settle(tester);
  return router;
}

Future<bool> _dbFavorite(WidgetTester tester, AppDatabase db, String beanId) async {
  late bool value;
  await tester.runAsync(() async {
    final bean = await BeanRepository(db).findValidById(beanId);
    value = bean!.isFavorite;
  });
  return value;
}

/// 点击爱心并等待实际异步完成（用于成功写入；失败回滚用例单独控制完成时机）。
Future<void> _tapFavorite(WidgetTester tester, String beanName, {int index = 0}) async {
  await tester.tap(_semantics('喜爱 $beanName').at(index));
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
  await tester.pumpAndSettle();
}

class _ControlledBeanRepository extends BeanRepository {
  _ControlledBeanRepository(super.db);

  Completer<void>? pending;
  int calls = 0;

  @override
  Future<void> setFavorite(String beanId, bool value) {
    calls++;
    pending = Completer<void>();
    return pending!.future;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase db;
  late _Seed seed;

  Future<void> setupDb(WidgetTester tester, {bool favoriteB = false}) async {
    await tester.runAsync(() async {
      db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfiNoIsolate,
        singleInstance: false,
      );
      seed = await _seed(db);
      if (favoriteB) {
        await BeanRepository(db).setFavorite(seed.beanBId, true);
      }
    });
    addTearDown(() async {
      await db.close();
    });
  }

  testWidgets('卡片文案：第二行追加海拔、第三行豆种、第四行风味描述，不展示规格与克价', (tester) async {
    await setupDb(tester);
    await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);

    // 概览与筛选按钮仍在；默认三项提醒关闭 → 无提示条，总览显示剩余豆量
    expect(find.text('豆仓总览'), findsOneWidget);
    expect(find.text('豆款 3 款'), findsOneWidget);
    expect(_semantics('筛选'), findsOneWidget);
    expect(find.text('豆仓提醒'), findsNothing);
    expect(find.text('剩余豆量'), findsOneWidget);
    expect(find.text('600g'), findsOneWidget);
    expect(find.text('低于阈值'), findsNothing);
    // 四张卡片（A 在喝 + A 已喝完 + B + C）均追加豆款余量
    expect(find.text('余 200g'), findsNWidgets(4));

    // A（2 袋）：品名、状态、同款标签、第二行烘焙商 + 产地 + 海拔、第三行处理法 + 烘焙程度 + 豆种、第四行风味描述、方案摘要
    expect(find.text('花魁 8.0'), findsNWidgets(2));
    expect(find.widgetWithText(StatusTag, '在喝'), findsOneWidget);
    expect(find.widgetWithText(StatusTag, '已喝完'), findsOneWidget);
    expect(find.widgetWithText(StatusTag, '未开封'), findsNWidgets(2));
    expect(find.text('同款 2 袋'), findsNWidgets(2));
    expect(find.text('某某烘焙 · 埃塞俄比亚 · 古吉 · 罕贝拉 · 2000–2300m'), findsNWidgets(2));
    expect(find.text('日晒 · 浅烘 · 原生种'), findsNWidgets(2));
    expect(find.text('柑橘、白桃、茉莉'), findsNWidgets(2));
    expect(find.text('V60 · 22 格 · 1:16 · 92℃'), findsNWidgets(2));
    // 风味描述单行省略，不撑高卡片
    final flavorText = tester.widget<Text>(find.text('柑橘、白桃、茉莉').first);
    expect(flavorText.maxLines, 1);
    expect(flavorText.overflow, TextOverflow.ellipsis);

    // B：第二行烘焙商 + 产地（未填海拔时不追加分隔符，无多余 ·），第三行豆种为 SL28，第四行风味描述
    expect(find.text('山野咖啡 · 肯尼亚 · 涅里'), findsOneWidget);
    expect(find.text('水洗 · 浅烘 · SL28'), findsOneWidget);
    expect(find.text('乌梅、番茄、红糖'), findsOneWidget);

    // C：未填写产地，第二行烘焙商 + 海拔原值；豆种只在第三行出现一次
    expect(find.text('晨光烘焙 · 2100m'), findsOneWidget);
    expect(find.text('晨光烘焙 · 原生种'), findsNothing);
    expect(find.text('水洗 · 中烘 · 原生种'), findsOneWidget);
    expect(find.textContaining('水洗 · 中烘 · 原生种'), findsOneWidget);
    expect(find.text('柠檬、茉莉'), findsOneWidget);
    // 规格与克价随购买袋变化，不再出现在豆款卡片；烘焙日期同样不展示
    // （方案摘要行右侧仅追加豆款余量「余 {N}g」）
    expect(find.textContaining('200g 袋'), findsNothing);
    expect(find.textContaining('¥0.64/g'), findsNothing);
    expect(find.textContaining('¥0.59/g'), findsNothing);
    expect(find.textContaining('烘焙 2026-01-01'), findsNothing);
    expect(find.textContaining('2026-01-01'), findsNothing);
    expect(find.textContaining('烘焙日期'), findsNothing);
  });

  testWidgets('已有收藏的豆款显示实心爱心，其余空心', (tester) async {
    await setupDb(tester, favoriteB: true);
    await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);

    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsNWidgets(3));
    expect(_semanticsSelected(tester, '喜爱 肯尼亚'), isTrue);
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0'), isFalse);
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0', index: 1), isFalse);
    expect(_semanticsSelected(tester, '喜爱 耶加雪菲'), isFalse);
    // 语义节点带操作提示
    final favorite = tester.widget<Semantics>(_semantics('喜爱 肯尼亚'));
    expect(favorite.properties.hint, '已喜爱，点按取消');
    final unmarked = tester.widget<Semantics>(_semantics('喜爱 耶加雪菲'));
    expect(unmarked.properties.hint, '未标记喜爱，点按标记');
  });

  testWidgets('点击同款任意一张爱心：不跳转、同款两张同步更新、再点取消', (tester) async {
    await setupDb(tester);
    final router = await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.favorite_rounded), findsNothing);
    expect(find.byIcon(Icons.favorite_border_rounded), findsNWidgets(4));

    // 点第一张（在喝袋）爱心
    await _tapFavorite(tester, '花魁 8.0');
    expect(tester.takeException(), isNull);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/warehouse');
    expect(find.textContaining('BEAN_DETAIL'), findsNothing);
    expect(find.byIcon(Icons.favorite_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.favorite_border_rounded), findsNWidgets(2));
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0'), isTrue);
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0', index: 1), isTrue);
    expect(await _dbFavorite(tester, db, seed.beanAId), isTrue);

    // 点同款另一张（已喝完袋）爱心 → 取消
    await _tapFavorite(tester, '花魁 8.0', index: 1);
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.favorite_rounded), findsNothing);
    expect(find.byIcon(Icons.favorite_border_rounded), findsNWidgets(4));
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0'), isFalse);
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0', index: 1), isFalse);
    expect(await _dbFavorite(tester, db, seed.beanAId), isFalse);
  });

  testWidgets('喜爱乐观更新：写入未完成即同步变实心；失败后回滚并轻提示', (tester) async {
    await setupDb(tester);
    final repo = _ControlledBeanRepository(db);
    await _pumpWarehouse(
      tester,
      db,
      overrides: [beanRepositoryProvider.overrideWithValue(repo)],
    );
    expect(tester.takeException(), isNull);

    // 写入挂起：先看到乐观态（两张同款均为实心、语义选中）
    await tester.tap(_semantics('喜爱 花魁 8.0').first);
    await tester.pump();
    expect(repo.calls, 1);
    expect(find.byIcon(Icons.favorite_rounded), findsNWidgets(2));
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0'), isTrue);
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0', index: 1), isTrue);
    // 尚未写入数据库
    expect(await _dbFavorite(tester, db, seed.beanAId), isFalse);

    // 写入失败：回滚为空心并提示
    repo.pending!.completeError(ValidationException('写入失败'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.favorite_rounded), findsNothing);
    expect(find.byIcon(Icons.favorite_border_rounded), findsNWidgets(4));
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0'), isFalse);
    expect(_semanticsSelected(tester, '喜爱 花魁 8.0', index: 1), isFalse);
    expect(find.text('操作失败，请重试'), findsOneWidget);
    expect(await _dbFavorite(tester, db, seed.beanAId), isFalse);
  });

  testWidgets('点击卡片其他区域（品名）跳转豆款详情', (tester) async {
    await setupDb(tester);
    await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('花魁 8.0').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('BEAN_DETAIL:${seed.beanAId}'), findsOneWidget);
    expect(find.text('豆仓'), findsNothing);
    expect(await _dbFavorite(tester, db, seed.beanAId), isFalse);
  });

  testWidgets('是否回购筛选：面板位置、结果数、应用/角标/Chip 移除与重置/关闭', (tester) async {
    await setupDb(tester);
    await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);
    expect(find.text('花魁 8.0'), findsNWidgets(2));
    expect(find.text('肯尼亚'), findsOneWidget);
    expect(find.text('耶加雪菲'), findsOneWidget);
    expect(_semantics('筛选'), findsOneWidget);

    // 打开筛选面板
    await _tapAndSettle(tester, find.text('筛选'));
    expect(tester.takeException(), isNull);
    expect(find.text('是否回购'), findsOneWidget);
    expect(find.text('会回购'), findsOneWidget);
    expect(find.text('不会回购'), findsOneWidget);
    expect(find.text('未标记'), findsOneWidget);
    // 位于「烘焙程度」之后、「产地/产区」之前
    final roastY = tester.getCenter(find.text('烘焙程度')).dy;
    final repurchaseY = tester.getCenter(find.text('是否回购')).dy;
    final originY = tester.getCenter(find.text('产地/产区')).dy;
    expect(repurchaseY, greaterThan(roastY));
    expect(originY, greaterThan(repurchaseY));
    expect(find.text('查看 4 条结果'), findsOneWidget);

    // 选择「会回购」→ 结果数 2
    await _tapAndSettle(tester, find.text('会回购'));
    expect(find.text('查看 2 条结果'), findsOneWidget);
    // 应用筛选
    await _tapAndSettle(tester, find.text('查看 2 条结果'));
    expect(tester.takeException(), isNull);
    expect(find.text('是否回购'), findsNothing);
    expect(find.text('花魁 8.0'), findsNWidgets(2));
    expect(find.text('肯尼亚'), findsNothing);
    expect(find.text('耶加雪菲'), findsNothing);
    expect(_semantics('筛选，已选 1 项'), findsOneWidget);
    expect(_semantics('移除筛选条件 是否回购：会回购'), findsOneWidget);

    // 点 Chip 的 × 移除 → 列表恢复、角标消失
    await _tapAndSettle(tester, _semantics('移除筛选条件 是否回购：会回购'));
    expect(tester.takeException(), isNull);
    expect(find.text('花魁 8.0'), findsNWidgets(2));
    expect(find.text('肯尼亚'), findsOneWidget);
    expect(find.text('耶加雪菲'), findsOneWidget);
    expect(_semantics('筛选'), findsOneWidget);
    expect(find.textContaining('是否回购：'), findsNothing);

    // 多选：会回购 + 未标记 → 3；三项全选 → 4
    await _tapAndSettle(tester, find.text('筛选'));
    await _tapAndSettle(tester, find.text('会回购'));
    await _tapAndSettle(tester, find.text('未标记'));
    expect(find.text('查看 3 条结果'), findsOneWidget);
    await _tapAndSettle(tester, find.text('不会回购'));
    expect(find.text('查看 4 条结果'), findsOneWidget);
    await _tapAndSettle(tester, find.text('查看 4 条结果'));
    expect(tester.takeException(), isNull);
    expect(_semantics('筛选，已选 3 项'), findsOneWidget);
    expect(_semantics('移除筛选条件 是否回购：会回购'), findsOneWidget);
    expect(_semantics('移除筛选条件 是否回购：不会回购'), findsOneWidget);
    expect(_semantics('移除筛选条件 是否回购：未标记'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsNWidgets(2));
    expect(find.text('肯尼亚'), findsOneWidget);
    expect(find.text('耶加雪菲'), findsOneWidget);

    // 重新打开面板：重置后计数恢复 4；未确认直接关闭不改变列表与角标
    await _tapAndSettle(tester, _semantics('筛选，已选 3 项'));
    expect(find.text('已选 3'), findsWidgets);
    await _tapAndSettle(tester, find.text('重置'));
    expect(find.text('查看 4 条结果'), findsOneWidget);
    expect(find.text('已选 3'), findsNothing);
    // 重置后未应用，点遮罩关闭
    await tester.tapAt(const Offset(20, 20));
    await _settle(tester);
    expect(find.text('查看 4 条结果'), findsNothing);
    expect(_semantics('筛选，已选 3 项'), findsOneWidget);
    expect(_semantics('移除筛选条件 是否回购：会回购'), findsOneWidget);

    // 打开后取消勾选「会回购」（已选 3 → 2：不会回购 + 未标记），不应用直接关闭
    await _tapAndSettle(tester, _semantics('筛选，已选 3 项'));
    await _tapAndSettle(tester, find.text('会回购'));
    expect(find.text('查看 2 条结果'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await _settle(tester);
    expect(_semantics('筛选，已选 3 项'), findsOneWidget);
    expect(_semantics('移除筛选条件 是否回购：会回购'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsNWidgets(2));
    expect(find.text('肯尼亚'), findsOneWidget);
    expect(find.text('耶加雪菲'), findsOneWidget);
  });

  testWidgets('是否回购与状态组合无结果：空状态清除搜索与筛选后 Chip 一并消失', (tester) async {
    await setupDb(tester);
    final router = await _pumpWarehouse(tester, db);

    await _tapAndSettle(tester, find.text('筛选'));
    await _tapAndSettle(tester, find.text('未标记'));
    expect(find.text('查看 1 条结果'), findsOneWidget);
    await _tapAndSettle(tester, find.text('查看 1 条结果'));
    expect(tester.takeException(), isNull);
    expect(find.text('耶加雪菲'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsNothing);
    expect(find.text('肯尼亚'), findsNothing);
    expect(_semantics('移除筛选条件 是否回购：未标记'), findsOneWidget);

    // 再叠加状态「在喝」→ 无结果
    await _tapAndSettle(tester, _semantics('在喝'));
    expect(tester.takeException(), isNull);
    expect(find.text('没有找到匹配的购买记录'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsNothing);

    // 清除搜索与筛选 → 恢复全部，是否回购 Chip 与角标一并消失
    await _tapAndSettle(tester, find.text('清除搜索与筛选'));
    expect(tester.takeException(), isNull);
    expect(find.text('没有找到匹配的购买记录'), findsNothing);
    expect(find.text('花魁 8.0'), findsNWidgets(2));
    expect(find.text('肯尼亚'), findsOneWidget);
    expect(find.text('耶加雪菲'), findsOneWidget);
    expect(find.textContaining('是否回购：'), findsNothing);
    expect(_semantics('筛选'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/warehouse');
  });

  testWidgets('深色主题下卡片、爱心与筛选 Chip 正常渲染', (tester) async {
    await setupDb(tester, favoriteB: true);
    await _pumpWarehouse(tester, db, theme: AppTheme.dark());
    expect(tester.takeException(), isNull);
    expect(find.text('花魁 8.0'), findsNWidgets(2));
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);

    await _tapAndSettle(tester, find.text('筛选'));
    await _tapAndSettle(tester, find.text('会回购'));
    await _tapAndSettle(tester, find.text('查看 2 条结果'));
    expect(tester.takeException(), isNull);
    expect(_semantics('移除筛选条件 是否回购：会回购'), findsOneWidget);
    expect(find.text('花魁 8.0'), findsNWidgets(2));
  });

  testWidgets('提醒条三行命中、总览剩余行与卡片余量高亮；本次不再提示暂缓 72h 且重启有效、到期恢复',
      (tester) async {
    await setupDb(tester);
    final opened = ymd(DateTime.now().subtract(const Duration(days: 10)));
    late String bagAId;
    await tester.runAsync(() async {
      final bags = await BagRepository(db).listValidByBean(seed.beanAId);
      bagAId = bags.firstWhere((b) => b.status == BagStatus.drinking).id;
      await db.db.update(
        'bags',
        {'opened_date': opened},
        where: 'id = ?',
        whereArgs: [bagAId],
      );
      await DrinkLogRepository(db).addLog(
        beanId: seed.beanAId,
        bagId: bagAId,
        drunkDate: ymd(DateTime.now()),
        grams: 190,
      );
      await SettingsRepository(db).saveReminderSettings(
        const ReminderSettings(
          beanEnabled: true,
          beanThreshold: 45,
          totalEnabled: true,
          totalThreshold: 500,
          openedEnabled: true,
          openedDays: 5,
        ),
      );
    });
    await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);

    // 提示条：标题、按钮与三行原因（总量 → 豆款 → 超期）
    expect(find.text('豆仓提醒'), findsOneWidget);
    expect(find.text('本次不再提示'), findsOneWidget);
    expect(find.text('豆仓共剩 410g，低于阈值 500g'), findsOneWidget);
    expect(find.text('花魁 8.0 剩 10g，低于阈值 45g'), findsOneWidget);
    expect(find.text('花魁 8.0 已开封 10 天，尚未喝完'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == '本次不再提示，3 天内不再显示',
      ),
      findsOneWidget,
    );
    final yTotal = tester.getCenter(find.text('豆仓共剩 410g，低于阈值 500g')).dy;
    final yBean = tester.getCenter(find.text('花魁 8.0 剩 10g，低于阈值 45g')).dy;
    final yOverdue = tester.getCenter(find.text('花魁 8.0 已开封 10 天，尚未喝完')).dy;
    expect(yBean, greaterThan(yTotal));
    expect(yOverdue, greaterThan(yBean));

    // 总览卡剩余行 + 低于阈值标签；卡片余量：花魁两张高亮 w600，其余常态 w400
    expect(find.text('剩余豆量'), findsOneWidget);
    expect(find.text('410g'), findsOneWidget);
    expect(find.text('低于阈值'), findsOneWidget);
    expect(find.text('余 10g'), findsNWidgets(2));
    expect(find.text('余 200g'), findsNWidgets(2));
    final lowText = tester.widget<Text>(find.text('余 10g').first);
    expect(lowText.style!.fontWeight, FontWeight.w600);
    expect(lowText.style!.color, AppColors.light.accent);
    final normalText = tester.widget<Text>(find.text('余 200g').first);
    expect(normalText.style!.fontWeight, FontWeight.w400);
    expect(normalText.style!.color, AppColors.light.muted);

    // 点击「本次不再提示」→ 提示条隐藏、轻提示、暂缓写入 72h；余量展示与高亮保留
    await _tapAndSettle(tester, find.text('本次不再提示'));
    expect(tester.takeException(), isNull);
    expect(find.text('豆仓提醒'), findsNothing);
    expect(find.text('本次不再提示'), findsNothing);
    expect(find.text('3 天内不再提示'), findsOneWidget);
    expect(find.text('410g'), findsOneWidget);
    expect(find.text('低于阈值'), findsOneWidget);
    expect(find.text('余 10g'), findsNWidgets(2));
    late DateTime? snooze;
    await tester.runAsync(() async {
      snooze = await SettingsRepository(db).getSnoozeUntil();
    });
    expect(snooze, isNotNull);
    expect(
      snooze!.difference(DateTime.now().toUtc()).inMinutes,
      inInclusiveRange(71 * 60, 72 * 60),
    );

    // 模拟重启：卸载旧 ProviderScope 后重建（容器与缓存全部丢弃），暂缓内仍不显示提示条，高亮照常
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);
    expect(find.text('豆仓提醒'), findsNothing);
    expect(find.text('410g'), findsOneWidget);
    expect(find.text('低于阈值'), findsOneWidget);
    expect(find.text('余 10g'), findsNWidgets(2));

    // 暂缓到期后应用回到前台（不重建容器）：自动重算，提示条恢复
    await tester.runAsync(() async {
      await SettingsRepository(db).setSnoozeUntil(
        DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      );
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('豆仓提醒'), findsOneWidget);
    expect(find.text('本次不再提示'), findsOneWidget);

    // 暂缓到期后重新进入（重建容器）：提示条自动恢复
    await tester.runAsync(() async {
      await SettingsRepository(db).setSnoozeUntil(
        DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      );
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);
    expect(find.text('豆仓提醒'), findsOneWidget);
    expect(find.text('本次不再提示'), findsOneWidget);
  });

  testWidgets('仅命中总量提醒：提示条一行、总览标签高亮，卡片余量不高亮为低余量', (tester) async {
    await setupDb(tester);
    await tester.runAsync(() async {
      await SettingsRepository(db).saveReminderSettings(
        const ReminderSettings(totalEnabled: true, totalThreshold: 700),
      );
    });
    await _pumpWarehouse(tester, db);
    expect(tester.takeException(), isNull);
    expect(find.text('豆仓提醒'), findsOneWidget);
    expect(find.text('豆仓共剩 600g，低于阈值 700g'), findsOneWidget);
    expect(find.textContaining('低于阈值 45g'), findsNothing);
    expect(find.text('低于阈值'), findsOneWidget);
    expect(find.text('600g'), findsOneWidget);
    final lowText = tester.widget<Text>(find.text('余 200g').first);
    expect(lowText.style!.fontWeight, FontWeight.w400);
    expect(lowText.style!.color, AppColors.light.muted);
  });
}
