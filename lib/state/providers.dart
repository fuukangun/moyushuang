import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_info.dart';
import '../core/reminder.dart';
import '../core/remaining.dart';
import '../data/backup/backup_export_service.dart';
import '../data/backup/backup_file_service.dart';
import '../data/backup/backup_import_service.dart';
import '../data/db/app_database.dart';
import '../data/models/bag_card.dart';
import '../data/models/bean_detail.dart';
import '../data/models/drink_log.dart';
import '../data/models/stats.dart';
import '../data/repositories/bag_repository.dart';
import '../data/repositories/bean_repository.dart';
import '../data/repositories/drink_log_repository.dart';
import '../data/repositories/equipment_repository.dart';
import '../data/repositories/plan_repository.dart';
import '../data/repositories/remaining_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/stats_repository.dart';
import 'warehouse_controller.dart';

final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

final dataVersionProvider = StateProvider<int>((ref) => 0);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(databaseProvider)),
);
final beanRepositoryProvider = Provider<BeanRepository>(
  (ref) => BeanRepository(ref.watch(databaseProvider)),
);
final bagRepositoryProvider = Provider<BagRepository>(
  (ref) => BagRepository(ref.watch(databaseProvider)),
);
final planRepositoryProvider = Provider<PlanRepository>(
  (ref) => PlanRepository(ref.watch(databaseProvider)),
);
final equipmentRepositoryProvider = Provider<EquipmentRepository>(
  (ref) => EquipmentRepository(ref.watch(databaseProvider)),
);
final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => StatsRepository(ref.watch(databaseProvider)),
);
final drinkLogRepositoryProvider = Provider<DrinkLogRepository>(
  (ref) => DrinkLogRepository(ref.watch(databaseProvider)),
);
final remainingRepositoryProvider = Provider<RemainingRepository>(
  (ref) => RemainingRepository(ref.watch(databaseProvider)),
);
final exportServiceProvider = Provider<BackupExportService>(
  (ref) => BackupExportService(ref.watch(databaseProvider)),
);
final importServiceProvider = Provider<BackupImportService>(
  (ref) => BackupImportService(ref.watch(databaseProvider)),
);
final backupFileServiceProvider = Provider<BackupFileService>(
  (ref) => BackupFileService(),
);

/// 启动时由 main 覆盖为数据库读取到的主题模式。
final initialThemeModeProvider = Provider<ThemeMode>((ref) => ThemeMode.system);

class ThemeModeController extends StateNotifier<ThemeMode> {
  ThemeModeController(this._repo, super.initial);

  final SettingsRepository _repo;

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    try {
      await _repo.setThemeMode(mode);
    } catch (_) {
      // 写入失败不阻塞界面切换
    }
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeController, ThemeMode>((ref) {
  return ThemeModeController(
    ref.watch(settingsRepositoryProvider),
    ref.watch(initialThemeModeProvider),
  );
});

final warehouseControllerProvider =
    StateNotifierProvider<WarehouseController, WarehouseFilter>((ref) {
  return WarehouseController();
});

class WarehouseData {
  const WarehouseData({
    required this.overview,
    required this.cards,
    required this.options,
  });

  final WarehouseOverview overview;
  final List<BagCard> cards;
  final FilterOptions options;
}

final warehouseDataProvider = FutureProvider<WarehouseData>((ref) async {
  ref.watch(dataVersionProvider);
  final filter = ref.watch(warehouseControllerProvider);
  final repo = ref.watch(bagRepositoryProvider);
  final cards = await repo.listBagCards(
    keyword: filter.appliedKeyword,
    status: filter.status,
    processes: filter.processes,
    roastLevels: filter.roastLevels,
    repurchases: filter.repurchases,
    origins: filter.origins,
    roasters: filter.roasters,
  );
  final overview = await repo.overview();
  final options = await repo.filterOptions();
  return WarehouseData(overview: overview, cards: cards, options: options);
});

/// 提醒设置 / 暂缓的写入信号：保存设置、点「本次不再提示」后自增。
final reminderRevisionProvider = StateProvider<int>((ref) => 0);

/// 仅提醒设置（P09 行尾、P19 初始值使用；不计算余量）。
final reminderSettingsProvider = FutureProvider<ReminderSettings>((ref) async {
  ref.watch(reminderRevisionProvider);
  return ref.watch(settingsRepositoryProvider).getReminderSettings();
});

class ReminderData {
  const ReminderData({
    required this.summary,
    required this.settings,
    required this.snoozeUntil,
    required this.banner,
    required this.now,
  });

  final RemainingSummary summary;
  final ReminderSettings settings;
  final DateTime? snoozeUntil;

  /// 命中原因（与是否暂缓无关）。
  final ReminderBanner banner;
  final DateTime now;

  bool get visible => banner.hasReasons && !(snoozeUntil != null && now.isBefore(snoozeUntil!));
}

/// 余量 + 提醒 + 暂缓的统一派生（豆仓首页、卡片、总览卡使用）。
final reminderDataProvider = FutureProvider<ReminderData>((ref) async {
  ref.watch(dataVersionProvider);
  ref.watch(reminderRevisionProvider);
  final settingsRepo = ref.watch(settingsRepositoryProvider);
  final summary = await ref.watch(remainingRepositoryProvider).remainingSummary();
  final settings = await settingsRepo.getReminderSettings();
  var snoozeUntil = await settingsRepo.getSnoozeUntil();
  final now = DateTime.now();
  final banner = buildReminderBanner(summary: summary, settings: settings, now: now);
  if (!banner.hasReasons && snoozeUntil != null) {
    try {
      await settingsRepo.clearSnoozeUntil();
    } catch (_) {
      // 清除失败不阻塞展示
    }
    snoozeUntil = null;
  }
  _scheduleReminderRefresh(
    ref,
    settings: settings,
    snoozeUntil: snoozeUntil,
    now: now,
  );
  return ReminderData(
    summary: summary,
    settings: settings,
    snoozeUntil: snoozeUntil,
    banner: banner,
    now: now,
  );
});

/// 在暂缓到期或本地零点等时刻自动重算提醒：
/// - 暂缓到期后提示条应自动恢复；
/// - 跨过本地零点后超期天数变化、可能新命中或解除超期提醒。
/// 定时器随 provider 重建 / 销毁自动取消；应用回到前台时由豆仓页兜底触发重算。
void _scheduleReminderRefresh(
  Ref<AsyncValue<ReminderData>> ref, {
  required ReminderSettings settings,
  required DateTime? snoozeUntil,
  required DateTime now,
}) {
  final next = nextReminderRefreshAt(
    now: now,
    settings: settings,
    snoozeUntil: snoozeUntil,
  );
  if (next == null) return;
  final delay = next.difference(now);
  if (delay <= Duration.zero) return;
  final timer = Timer(delay, () {
    ref.read(reminderRevisionProvider.notifier).state++;
  });
  ref.onDispose(timer.cancel);
}

final beanDetailProvider = FutureProvider.family<BeanDetail?, String>((ref, beanId) async {
  ref.watch(dataVersionProvider);
  return ref.watch(beanRepositoryProvider).detail(beanId);
});

/// 统计页报表类型（默认月报表）。
enum StatsReportType { annual, monthly }

/// 统计页占比分区维度（烘焙商 / 处理法 / 烘焙程度）。
enum StatsDimension {
  roaster('烘焙商'),
  process('处理法'),
  roastLevel('烘焙程度');

  const StatsDimension(this.label);
  final String label;
}

final statsReportTypeProvider = StateProvider<StatsReportType>(
  (ref) => StatsReportType.monthly,
);

/// 年报表与月报表共用：占比分区当前选择的统计维度（默认烘焙商）。
final statsDimensionProvider = StateProvider<StatsDimension>(
  (ref) => StatsDimension.roaster,
);

final statsYearProvider = StateProvider<int>((ref) => DateTime.now().year);

final statsMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, 1);
});

final statsProvider = FutureProvider.family<MonthlyStats, DateTime>((ref, month) async {
  ref.watch(dataVersionProvider);
  return ref.watch(statsRepositoryProvider).monthly(month);
});

final annualStatsProvider = FutureProvider.family<AnnualStats, int>((ref, year) async {
  ref.watch(dataVersionProvider);
  return ref.watch(statsRepositoryProvider).annual(year);
});

/// 最早有购买记录的年份（无记录时为当前自然年）。
final statsEarliestYearProvider = FutureProvider<int>((ref) async {
  ref.watch(dataVersionProvider);
  final year = await ref.watch(statsRepositoryProvider).earliestPurchaseYear();
  return year ?? DateTime.now().year;
});

/// 日历页当前月份（当月 1 日）。
final calendarMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, 1);
});

/// 日历页当前选中日（当天零点）。
final calendarSelectedDayProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

/// 指定自然月的饮用记录（含豆款展示信息与小计）。
final calendarLogsProvider = FutureProvider.family<MonthDrinkLogs, DateTime>((ref, month) async {
  ref.watch(dataVersionProvider);
  return ref.watch(drinkLogRepositoryProvider).monthLogs(month);
});

/// 日历页最早可回看年份：min(最早饮用记录年份, 最早购买袋年份, 当前年)。
final calendarEarliestYearProvider = FutureProvider<int>((ref) async {
  ref.watch(dataVersionProvider);
  final repo = ref.watch(drinkLogRepositoryProvider);
  final logYear = await repo.earliestDrinkYear();
  final purchaseYear = await ref.watch(statsRepositoryProvider).earliestPurchaseYear();
  var minYear = DateTime.now().year;
  if (logYear != null && logYear < minYear) minYear = logYear;
  if (purchaseYear != null && purchaseYear < minYear) minYear = purchaseYear;
  return minYear;
});

/// 在喝咖啡豆列表（P18）。
final drinkingBeansProvider = FutureProvider<List<DrinkingBeanOption>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(drinkLogRepositoryProvider).listDrinkingBeans();
});

final equipmentListProvider = FutureProvider<List<EquipmentUsage>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(equipmentRepositoryProvider).listValidWithUsage();
});

final equipmentCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(equipmentRepositoryProvider).validCountsByType();
});

final exportSummaryProvider = FutureProvider<ExportSummary>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(exportServiceProvider).summary();
});

/// 应用版本号（读取构建信息，失败回退常量）。
final appVersionProvider = FutureProvider<String>((ref) async {
  return loadAppVersion();
});
