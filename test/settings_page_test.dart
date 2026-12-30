import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/data/backup/backup_export_service.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/models/drafts.dart';
import 'package:moyushuang/data/repositories/bag_repository.dart';
import 'package:moyushuang/data/repositories/bean_repository.dart';
import 'package:moyushuang/data/repositories/drink_log_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:moyushuang/ui/pages/settings_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  testWidgets('设置页清空全部数据：副文案与确认弹窗正文包含饮用记录，清空后回到豆仓', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late AppDatabase db;
    await tester.runAsync(() async {
      db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfiNoIsolate,
        singleInstance: false,
      );
      final bean = await BeanRepository(db).createBeanWithFirstBag(
        const BeanDraft(
          name: '花魁 8.0',
          roaster: '某某烘焙',
          variety: '原生种',
          process: '日晒',
          roastLevel: RoastLevel.light,
          flavorNotes: '柑橘',
          repurchase: Repurchase.yes,
        ),
        const BagDraft(
          weightGrams: 200,
          priceCents: 12800,
          roastDate: '2026-01-01',
          purchaseDate: '2026-12-10',
          status: BagStatus.drinking,
          openedDate: '2026-12-12',
        ),
      );
      final bag = (await BagRepository(db).listValidByBean(bean.id)).first;
      await DrinkLogRepository(db).addLog(
        beanId: bean.id,
        bagId: bag.id,
        drunkDate: '2026-12-19',
        grams: 15,
      );
    });
    addTearDown(() async {
      await db.close();
    });

    final router = GoRouter(
      initialLocation: '/settings',
      routes: [
        GoRoute(
          path: '/settings',
          builder: (_, __) => const Scaffold(body: SettingsPage()),
        ),
        GoRoute(
          path: '/warehouse',
          builder: (_, __) => const Scaffold(body: Center(child: Text('WAREHOUSE_PAGE'))),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.text('清空全部数据'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('清空装备、豆款、购买袋、方案与饮用记录'), findsOneWidget);

    await tester.tap(find.text('清空全部数据'));
    await tester.pumpAndSettle();
    expect(find.text('清空全部数据？'), findsOneWidget);
    expect(
      find.text('将删除本机全部装备、豆款、购买袋、冲煮方案与饮用记录，且无法恢复。建议先导出备份。主题与提醒设置会保留。'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '清空');
    await tester.pump();
    await tester.tap(find.text('确认清空'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();

    expect(find.text('WAREHOUSE_PAGE'), findsOneWidget);
    await tester.runAsync(() async {
      final summary = await BackupExportService(db).summary();
      expect(summary.beanCount, 0);
      expect(summary.bagCount, 0);
      expect(summary.drinkLogCount, 0);
    });
    expect(tester.takeException(), isNull);
  });
}
