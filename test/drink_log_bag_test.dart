import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/formatters.dart';
import 'package:moyushuang/core/remaining.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/data/models/drink_log.dart';
import 'package:moyushuang/data/repositories/bag_repository.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/drink_log_repository.dart';
import 'package:moyushuang/data/repositories/remaining_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:moyushuang/ui/sheets/bag_picker_sheet.dart';
import 'package:moyushuang/ui/sheets/drink_log_sheet.dart';
import 'package:moyushuang/ui/widgets/common.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
  await tester.pumpAndSettle();
}

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await _settle(tester);
}

class _SheetHost extends StatelessWidget {
  const _SheetHost({this.editing});

  final DrinkLogView? editing;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () => showDrinkLogSheet(
              ctx,
              initialDate: ymd(DateTime.now()),
              editing: editing,
            ),
            child: const Text('open-sheet'),
          ),
        ),
      ),
    );
  }
}

const _beanDraft = BeanDraft(
  name: '花魁 8.0',
  roaster: '某某烘焙',
  variety: '原生种',
  process: '日晒',
  roastLevel: RoastLevel.light,
  flavorNotes: '柑橘、白桃',
  repurchase: Repurchase.yes,
);

BagDraft _bagDraft({int weight = 200, String? opened}) => BagDraft(
      weightGrams: weight,
      priceCents: 10000,
      roastDate: '2026-01-01',
      purchaseDate: '2026-12-01',
      purchaseChannel: '淘宝',
      status: BagStatus.drinking,
      openedDate: opened,
    );

Finder _formError(String message) => find.byWidgetPredicate(
      (w) => w is FormErrorText && w.message == message,
    );

Future<void> _pumpHost(
  WidgetTester tester,
  AppDatabase db, {
  DrinkLogView? editing,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        ...overrides,
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: _SheetHost(editing: editing),
      ),
    ),
  );
  await _settle(tester);
}

class _FlakyRemainingRepository extends RemainingRepository {
  _FlakyRemainingRepository(super.db, {this.failures = 1});

  int failures;

  @override
  Future<RemainingSummary> remainingSummary() async {
    if (failures > 0) {
      failures--;
      throw StateError('remaining summary failed');
    }
    return super.remainingSummary();
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase db;
  late BeanRepository beanRepo;
  late BagRepository bagRepo;
  late DrinkLogRepository logRepo;
  late RemainingRepository remainingRepo;

  Future<void> setupDb(WidgetTester tester) async {
    await tester.runAsync(() async {
      db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfiNoIsolate,
        singleInstance: false,
      );
      beanRepo = BeanRepository(db);
      bagRepo = BagRepository(db);
      logRepo = DrinkLogRepository(db);
      remainingRepo = RemainingRepository(db);
    });
    addTearDown(() async {
      await db.close();
    });
  }

  testWidgets('P17 单袋在喝：选豆后自动选中只读展示，保存写入 bag_id', (tester) async {
    await setupDb(tester);
    late String beanId;
    late String bagId;
    await tester.runAsync(() async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft,
        _bagDraft(weight: 200, opened: '2026-12-01'),
      );
      beanId = bean.id;
      final bag = (await bagRepo.listValidByBean(beanId)).single;
      bagId = bag.id;
      await logRepo.addLog(
        beanId: beanId,
        bagId: bagId,
        drunkDate: ymd(DateTime.now()),
        grams: 30,
      );
    });
    await _pumpHost(tester, db);
    await _tapAndSettle(tester, find.text('open-sheet'));
    expect(find.text('记一杯'), findsOneWidget);

    await _tapAndSettle(tester, find.text('请选择在喝咖啡豆'));
    expect(find.text('选择在喝咖啡豆'), findsOneWidget);
    await _tapAndSettle(tester, find.text('花魁 8.0'));

    expect(find.text('扣减购买袋 *'), findsOneWidget);
    expect(find.text('200g 袋 · 12月1日开封 · 剩 170g'), findsOneWidget);
    expect(find.text('该豆款仅 1 袋在喝，已自动选中'), findsOneWidget);
    // 单袋只读：仅豆款字段有下拉箭头
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
    expect(find.text('请选择扣减哪一袋'), findsNothing);

    await tester.enterText(find.byType(TextField), '15');
    await _tapAndSettle(tester, find.text('保存记录'));
    expect(tester.takeException(), isNull);
    expect(find.text('记一杯'), findsNothing);

    await tester.runAsync(() async {
      final logs = await logRepo.monthLogs(DateTime.now());
      expect(logs.recordCount, 2);
      late List<Map<String, Object?>> rows;
      rows = await db.db.query(
        'drink_logs',
        where: 'deleted_at IS NULL AND grams = ?',
        whereArgs: [15],
      );
      expect(rows.length, 1);
      expect(rows.single['bag_id'], bagId);
      final summary = await remainingRepo.remainingSummary();
      expect(summary.bagRemaining[bagId], 155);
    });
  });

  testWidgets('P17 多袋在喝：不预选、未选保存报错；P20 选袋后保存扣减所选袋', (tester) async {
    await setupDb(tester);
    late String beanId;
    late String bag1Id;
    late String bag2Id;
    await tester.runAsync(() async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft,
        _bagDraft(weight: 200, opened: '2026-12-01'),
      );
      beanId = bean.id;
      await beanRepo.addBagToBean(beanId, _bagDraft(weight: 150, opened: '2026-12-05'));
      final all = await bagRepo.listValidByBean(beanId);
      bag1Id = all.firstWhere((b) => b.openedDate == '2026-12-01').id;
      bag2Id = all.firstWhere((b) => b.openedDate == '2026-12-05').id;
      await logRepo.addLog(
        beanId: beanId,
        bagId: bag1Id,
        drunkDate: ymd(DateTime.now()),
        grams: 10,
      );
    });
    await _pumpHost(tester, db);
    await _tapAndSettle(tester, find.text('open-sheet'));

    await _tapAndSettle(tester, find.text('请选择在喝咖啡豆'));
    await _tapAndSettle(tester, find.text('花魁 8.0'));

    // 多袋：占位、箭头两个、无自动选中提示
    expect(find.text('扣减购买袋 *'), findsOneWidget);
    expect(find.text('请选择扣减哪一袋'), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNWidgets(2));
    expect(find.text('该豆款仅 1 袋在喝，已自动选中'), findsNothing);

    // 未选袋直接保存 → 校验错误、弹层保留、未写入
    await tester.enterText(find.byType(TextField), '15');
    await _tapAndSettle(tester, find.text('保存记录'));
    expect(find.text('记一杯'), findsOneWidget);
    expect(_formError('请选择扣减哪一袋'), findsOneWidget);
    await tester.runAsync(() async {
      final rows = await db.db.query('drink_logs', where: 'deleted_at IS NULL');
      expect(rows.length, 1);
    });

    // 点字段打开 P20：标题、提示、副标题、两种选项及剩余
    await _tapAndSettle(tester, find.text('请选择扣减哪一袋').first);
    expect(find.text('选择扣减购买袋'), findsOneWidget);
    expect(find.text('只列出该豆款「在喝」的购买袋'), findsOneWidget);
    expect(find.text('花魁 8.0 · 在喝 2 袋'), findsOneWidget);
    expect(find.text('200g 袋 · 12月1日开封'), findsOneWidget);
    expect(find.text('剩余 190g'), findsOneWidget);
    expect(find.text('150g 袋 · 12月5日开封'), findsOneWidget);
    expect(find.text('剩余 150g'), findsOneWidget);

    await _tapAndSettle(tester, find.text('150g 袋 · 12月5日开封'));
    expect(find.text('选择扣减购买袋'), findsNothing);
    expect(find.text('150g 袋 · 12月5日开封 · 剩 150g'), findsOneWidget);
    expect(_formError('请选择扣减哪一袋'), findsNothing);

    // 再次打开 P20：当前选中项带对勾
    await _tapAndSettle(tester, find.text('150g 袋 · 12月5日开封 · 剩 150g'));
    expect(find.text('选择扣减购买袋'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await _tapAndSettle(tester, find.text('150g 袋 · 12月5日开封'));
    expect(find.text('选择扣减购买袋'), findsNothing);

    // 保存成功：bag_id 为所选第 2 袋，剩余按所选袋扣减
    await _tapAndSettle(tester, find.text('保存记录'));
    expect(tester.takeException(), isNull);
    expect(find.text('记一杯'), findsNothing);
    await tester.runAsync(() async {
      final rows = await db.db.query(
        'drink_logs',
        where: 'deleted_at IS NULL AND grams = ?',
        whereArgs: [15],
      );
      expect(rows.length, 1);
      expect(rows.single['bag_id'], bag2Id);
      final summary = await remainingRepo.remainingSummary();
      expect(summary.bagRemaining[bag1Id], 190);
      expect(summary.bagRemaining[bag2Id], 135);
      expect(summary.beanRemaining[beanId], 325);
    });
  });

  testWidgets('P17 编辑：原扣减袋已不可用展示原袋并可保存；可改选当前在喝袋', (tester) async {
    await setupDb(tester);
    late String beanId;
    late String bag1Id;
    late String bag2Id;
    late DrinkLogView editing;
    await tester.runAsync(() async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft,
        _bagDraft(weight: 200, opened: '2026-12-01'),
      );
      beanId = bean.id;
      await beanRepo.addBagToBean(beanId, _bagDraft(weight: 150, opened: '2026-12-05'));
      final all = await bagRepo.listValidByBean(beanId);
      bag1Id = all.firstWhere((b) => b.openedDate == '2026-12-01').id;
      bag2Id = all.firstWhere((b) => b.openedDate == '2026-12-05').id;
      final log = await logRepo.addLog(
        beanId: beanId,
        bagId: bag1Id,
        drunkDate: ymd(DateTime.now()),
        grams: 20,
      );
      await bagRepo.updateStatus(bag1Id, BagStatus.finished);
      editing = DrinkLogView(
        log: log,
        beanName: '花魁 8.0',
        roaster: '某某烘焙',
        origin: null,
        beanRemoved: false,
      );
    });
    await _pumpHost(tester, db, editing: editing);
    await _tapAndSettle(tester, find.text('open-sheet'));
    await _settle(tester);

    expect(find.text('编辑记录'), findsOneWidget);
    expect(find.text('扣减购买袋 *'), findsOneWidget);
    expect(find.text('200g 袋 · 12月1日开封（已不可用）'), findsOneWidget);
    expect(find.text('原扣减袋已不可用，可重新选择'), findsOneWidget);
    expect(find.text('该豆款仅 1 袋在喝，已自动选中'), findsNothing);

    // 未改选直接保存：保留原 bag_id 且允许保存
    await _tapAndSettle(tester, find.text('保存修改'));
    expect(tester.takeException(), isNull);
    expect(find.text('编辑记录'), findsNothing);
    await tester.runAsync(() async {
      final rows = await db.db.query(
        'drink_logs',
        where: 'deleted_at IS NULL',
      );
      expect(rows.length, 1);
      expect(rows.single['bag_id'], bag1Id);
      expect(rows.single['grams'], 20);
    });

    // 再次打开编辑：P20 只列当前在喝袋（已喝完的原袋不出现）
    await _pumpHost(tester, db, editing: editing);
    await _tapAndSettle(tester, find.text('open-sheet'));
    await _settle(tester);
    await _tapAndSettle(tester, find.text('200g 袋 · 12月1日开封（已不可用）'));
    expect(find.text('选择扣减购买袋'), findsOneWidget);
    expect(find.text('花魁 8.0 · 在喝 1 袋'), findsOneWidget);
    expect(find.text('200g 袋 · 12月1日开封'), findsNothing);
    expect(find.text('150g 袋 · 12月5日开封'), findsOneWidget);
    expect(find.text('剩余 150g'), findsOneWidget);

    await _tapAndSettle(tester, find.text('150g 袋 · 12月5日开封'));
    expect(find.text('150g 袋 · 12月5日开封 · 剩 150g'), findsOneWidget);
    expect(find.text('原扣减袋已不可用，可重新选择'), findsNothing);

    await _tapAndSettle(tester, find.text('保存修改'));
    expect(tester.takeException(), isNull);
    expect(find.text('编辑记录'), findsNothing);
    await tester.runAsync(() async {
      final rows = await db.db.query('drink_logs', where: 'deleted_at IS NULL');
      expect(rows.length, 1);
      expect(rows.single['bag_id'], bag2Id);
      expect(rows.single['grams'], 20);
      final summary = await remainingRepo.remainingSummary();
      expect(summary.bagRemaining[bag2Id], 130);
      expect(summary.beanRemaining[beanId], 130);
    });
  });

  testWidgets('P20 无在喝袋时显示空状态（豆款可选状态在打开弹层后变化）', (tester) async {
    await setupDb(tester);
    late String beanId;
    await tester.runAsync(() async {
      final bean = await beanRepo.createBeanWithFirstBag(
        _beanDraft,
        _bagDraft(weight: 200, opened: '2026-12-01'),
      );
      beanId = bean.id;
      final bag = (await bagRepo.listValidByBean(beanId)).single;
      await bagRepo.updateStatus(bag.id, BagStatus.finished);
    });
    // 直接打开 P20（打开时该豆款已无在喝袋）
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showBagPickerSheet(
                    ctx,
                    beanId: beanId,
                    beanName: '花魁 8.0',
                  ),
                  child: const Text('open-p20'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(tester);
    await _tapAndSettle(tester, find.text('open-p20'));
    await _settle(tester);
    expect(find.text('选择扣减购买袋'), findsOneWidget);
    expect(find.text('花魁 8.0 · 在喝 0 袋'), findsOneWidget);
    expect(find.text('该豆款当前没有在喝的购买袋'), findsOneWidget);
  });

  testWidgets('P17 选袋信息加载失败：内联错误与重试可见，保存提示且不写入，重试后可保存', (tester) async {
    await setupDb(tester);
    await tester.runAsync(() async {
      await beanRepo.createBeanWithFirstBag(
        _beanDraft,
        _bagDraft(weight: 200, opened: '2026-12-01'),
      );
    });
    final flaky = _FlakyRemainingRepository(db, failures: 1);
    await _pumpHost(
      tester,
      db,
      overrides: [remainingRepositoryProvider.overrideWithValue(flaky)],
    );
    await _tapAndSettle(tester, find.text('open-sheet'));
    await _tapAndSettle(tester, find.text('请选择在喝咖啡豆'));
    await _tapAndSettle(tester, find.text('花魁 8.0'));

    // 首次加载失败：展示内联错误与重试入口，选袋字段不出现
    expect(find.text('购买袋信息加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('扣减购买袋 *'), findsNothing);

    // 失败状态下直接保存：给出可见提示，弹层保留且未写入
    await tester.enterText(find.byType(TextField), '15');
    await _tapAndSettle(tester, find.text('保存记录'));
    expect(find.text('购买袋信息加载失败，请重试'), findsOneWidget);
    expect(find.text('记一杯'), findsOneWidget);
    await tester.runAsync(() async {
      final rows = await db.db.query('drink_logs', where: 'deleted_at IS NULL');
      expect(rows, isEmpty);
    });

    // 重试成功：字段出现、单袋自动选中，可正常保存
    await _tapAndSettle(tester, find.text('重试'));
    expect(find.text('购买袋信息加载失败'), findsNothing);
    expect(find.text('扣减购买袋 *'), findsOneWidget);
    expect(find.text('200g 袋 · 12月1日开封 · 剩 200g'), findsOneWidget);
    expect(find.text('该豆款仅 1 袋在喝，已自动选中'), findsOneWidget);

    await _tapAndSettle(tester, find.text('保存记录'));
    expect(tester.takeException(), isNull);
    expect(find.text('记一杯'), findsNothing);
    await tester.runAsync(() async {
      final rows = await db.db.query('drink_logs', where: 'deleted_at IS NULL');
      expect(rows.length, 1);
      expect(rows.single['bag_id'], isNotNull);
    });
  });
}
