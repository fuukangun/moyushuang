import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moyushuang/core/reminder.dart';
import 'package:moyushuang/core/theme/app_colors.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/data/db/app_database.dart';
import 'package:moyushuang/data/repositories/settings_repository.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:moyushuang/ui/pages/settings_page.dart';
import 'package:moyushuang/ui/sheets/reminder_sheet.dart';
import 'package:moyushuang/ui/widgets/period_switcher.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
  await tester.pumpAndSettle();
}

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await _settle(tester);
}

bool _chipSelected(WidgetTester tester, String label) {
  final cell = tester.widget<PeriodPickCell>(find.widgetWithText(PeriodPickCell, label));
  return cell.selected;
}

Future<GoRouter> _pumpSettings(WidgetTester tester, AppDatabase db) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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
  await _settle(tester);
  return router;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase db;

  Future<void> setupDb(WidgetTester tester) async {
    await tester.runAsync(() async {
      db = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfiNoIsolate,
        singleInstance: false,
      );
    });
    addTearDown(() async {
      await db.close();
    });
  }

  testWidgets('设置页「提醒」分组：默认三项已关闭，位于数据管理与偏好之间', (tester) async {
    await setupDb(tester);
    await _pumpSettings(tester, db);
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.text('豆款余量提醒'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);

    expect(find.text('提醒'), findsOneWidget);
    expect(find.text('豆款余量提醒'), findsOneWidget);
    expect(find.text('总量余量提醒'), findsOneWidget);
    expect(find.text('开封超期提醒'), findsOneWidget);
    expect(find.text('在喝豆款余量低于阈值时提示'), findsOneWidget);
    expect(find.text('豆仓总剩余低于阈值时提示'), findsOneWidget);
    expect(find.text('开袋超过设定天数仍未喝完时提示'), findsOneWidget);
    expect(find.text('已关闭'), findsNWidgets(3));

    final yData = tester.getCenter(find.text('清空全部数据')).dy;
    final yRemind = tester.getCenter(find.text('豆款余量提醒')).dy;
    final yPref = tester.getCenter(find.text('主题模式')).dy;
    expect(yRemind, greaterThan(yData));
    expect(yPref, greaterThan(yRemind));
  });

  testWidgets('P19 豆款余量提醒：开关、快捷 Chip、校验、保存并清除暂缓', (tester) async {
    await setupDb(tester);
    await _pumpSettings(tester, db);
    await tester.scrollUntilVisible(
      find.text('豆款余量提醒'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _tapAndSettle(tester, find.text('豆款余量提醒'));
    expect(tester.takeException(), isNull);

    // 弹层初始：默认 45g 高亮、开关关闭
    expect(find.text('开启豆款余量提醒'), findsOneWidget);
    expect(find.text('低于多少克时提醒'), findsOneWidget);
    expect(find.text('30g'), findsOneWidget);
    expect(find.text('45g'), findsOneWidget);
    expect(find.text('60g'), findsOneWidget);
    expect(find.text('75g'), findsOneWidget);
    expect(find.text('仅当豆款有在喝袋且没有未开封袋时提醒；剩余为 0 视为已喝完，不提醒。'), findsOneWidget);
    expect(_chipSelected(tester, '45g'), isTrue);
    expect(_chipSelected(tester, '30g'), isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    // 点快捷 Chip 60g → 输入框变 60、高亮切换
    await _tapAndSettle(tester, find.text('60g'));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '60');
    expect(_chipSelected(tester, '60g'), isTrue);
    expect(_chipSelected(tester, '45g'), isFalse);

    // 手动输入 50 → 所有 Chip 不高亮
    await tester.enterText(find.byType(TextField), '50');
    await _settle(tester);
    expect(_chipSelected(tester, '30g'), isFalse);
    expect(_chipSelected(tester, '45g'), isFalse);
    expect(_chipSelected(tester, '60g'), isFalse);
    expect(_chipSelected(tester, '75g'), isFalse);

    // 输入 0 → 校验失败，弹层保留且不写入
    await tester.enterText(find.byType(TextField), '0');
    await _tapAndSettle(tester, find.text('保存'));
    expect(find.text('请输入 1–9999 的整数'), findsOneWidget);
    expect(find.text('开启豆款余量提醒'), findsOneWidget);
    late ReminderSettings stored;
    await tester.runAsync(() async {
      stored = await SettingsRepository(db).getReminderSettings();
    });
    expect(stored, ReminderSettings.defaults);

    // 打开开关、选 60g，写入前先造一个暂缓，验证保存后暂缓被清除
    await _tapAndSettle(tester, find.text('60g'));
    await _tapAndSettle(tester, find.byType(Switch));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('请输入 1–9999 的整数'), findsNothing);
    await tester.runAsync(() async {
      await SettingsRepository(db).setSnoozeUntil(
        DateTime.now().toUtc().add(const Duration(hours: 10)),
      );
    });

    await _tapAndSettle(tester, find.text('保存'));
    expect(tester.takeException(), isNull);
    expect(find.text('开启豆款余量提醒'), findsNothing);
    expect(find.text('低于 60g'), findsOneWidget);
    await tester.runAsync(() async {
      stored = await SettingsRepository(db).getReminderSettings();
      final snooze = await SettingsRepository(db).getSnoozeUntil();
      expect(snooze, isNull);
    });
    expect(stored.beanEnabled, isTrue);
    expect(stored.beanThreshold, 60);
    expect(stored.totalEnabled, isFalse);
    expect(stored.openedEnabled, isFalse);

    // 再次打开：选中态来自已保存设置
    await _tapAndSettle(tester, find.text('豆款余量提醒'));
    expect(find.text('开启豆款余量提醒'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '60');
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(_chipSelected(tester, '60g'), isTrue);
  });

  testWidgets('P19 开封超期提醒：天数范围校验、关闭状态仍可编辑阈值并保存', (tester) async {
    await setupDb(tester);
    await _pumpSettings(tester, db);
    await tester.scrollUntilVisible(
      find.text('开封超期提醒'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _tapAndSettle(tester, find.text('开封超期提醒'));
    expect(find.text('开启开封超期提醒'), findsOneWidget);
    expect(find.text('开封超过多少天时提醒'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '30');
    expect(_chipSelected(tester, '30天'), isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    // 366 超出范围 → 校验失败
    await tester.enterText(find.byType(TextField), '366');
    await _tapAndSettle(tester, find.text('保存'));
    expect(find.text('请输入 1–365 的整数'), findsOneWidget);
    expect(find.text('开启开封超期提醒'), findsOneWidget);

    // 快捷 45天 + 保持开关关闭 → 保存成功，行尾仍为已关闭，阈值保留
    await _tapAndSettle(tester, find.text('45天'));
    await _tapAndSettle(tester, find.text('保存'));
    expect(find.text('开启开封超期提醒'), findsNothing);
    expect(find.text('已关闭'), findsNWidgets(3));
    late ReminderSettings stored;
    await tester.runAsync(() async {
      stored = await SettingsRepository(db).getReminderSettings();
    });
    expect(stored.openedEnabled, isFalse);
    expect(stored.openedDays, 45);

    // 重新打开：45天 高亮保留
    await _tapAndSettle(tester, find.text('开封超期提醒'));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '45');
    expect(_chipSelected(tester, '45天'), isTrue);

    // 打开开关并保存 → 行尾「超过 45 天」
    await _tapAndSettle(tester, find.byType(Switch));
    await _tapAndSettle(tester, find.text('保存'));
    expect(find.text('超过 45 天'), findsOneWidget);
  });

  testWidgets('P19 总量余量提醒：快捷选项 90/105/120/135 与保存行尾', (tester) async {
    await setupDb(tester);
    await _pumpSettings(tester, db);
    await tester.scrollUntilVisible(
      find.text('总量余量提醒'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _tapAndSettle(tester, find.text('总量余量提醒'));
    expect(find.text('开启总量余量提醒'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '105');
    expect(find.text('90g'), findsOneWidget);
    expect(find.text('105g'), findsOneWidget);
    expect(find.text('120g'), findsOneWidget);
    expect(find.text('135g'), findsOneWidget);
    expect(_chipSelected(tester, '105g'), isTrue);

    await _tapAndSettle(tester, find.text('135g'));
    await _tapAndSettle(tester, find.byType(Switch));
    await _tapAndSettle(tester, find.text('保存'));
    expect(find.text('低于 135g'), findsOneWidget);
    late ReminderSettings stored;
    await tester.runAsync(() async {
      stored = await SettingsRepository(db).getReminderSettings();
    });
    expect(stored.totalEnabled, isTrue);
    expect(stored.totalThreshold, 135);
  });

  testWidgets('P19 深色主题下弹层正常渲染', (tester) async {
    await setupDb(tester);
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(body: SettingsPage()),
        ),
      ),
    );
    await _settle(tester);
    await tester.scrollUntilVisible(
      find.text('豆款余量提醒'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _tapAndSettle(tester, find.text('豆款余量提醒'));
    expect(tester.takeException(), isNull);
    expect(find.text('开启豆款余量提醒'), findsOneWidget);
    final c = AppColors.dark;
    final title = tester.widget<Text>(find.text('开启豆款余量提醒'));
    expect(title.style!.color, c.ink);
    expect(find.text('保存'), findsOneWidget);
  });

  test('ReminderKind 元数据与设置映射', () {
    expect(ReminderKind.bean.title, '豆款余量提醒');
    expect(ReminderKind.total.title, '总量余量提醒');
    expect(ReminderKind.opened.title, '开封超期提醒');
    expect(ReminderKind.bean.quickValues, [30, 45, 60, 75]);
    expect(ReminderKind.total.quickValues, [90, 105, 120, 135]);
    expect(ReminderKind.opened.quickValues, [30, 45, 60, 90]);
    expect(ReminderKind.bean.enabledOf(ReminderSettings.defaults), isFalse);
    expect(ReminderKind.bean.valueOf(ReminderSettings.defaults), 45);
    expect(ReminderKind.total.valueOf(ReminderSettings.defaults), 105);
    expect(ReminderKind.opened.valueOf(ReminderSettings.defaults), 30);
    final next = ReminderKind.opened.apply(
      ReminderSettings.defaults,
      enabled: true,
      value: 60,
    );
    expect(next.openedEnabled, isTrue);
    expect(next.openedDays, 60);
    expect(next.beanEnabled, isFalse);
  });
}
