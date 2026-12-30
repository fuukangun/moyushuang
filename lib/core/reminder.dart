import 'formatters.dart';
import 'remaining.dart';

/// 三项提醒的设置（开关 + 阈值 / 天数），存于 app_meta。
class ReminderSettings {
  const ReminderSettings({
    this.beanEnabled = false,
    this.beanThreshold = defaultBeanThreshold,
    this.totalEnabled = false,
    this.totalThreshold = defaultTotalThreshold,
    this.openedEnabled = false,
    this.openedDays = defaultOpenedDays,
  });

  static const int defaultBeanThreshold = 45;
  static const int defaultTotalThreshold = 105;
  static const int defaultOpenedDays = 30;

  static const int thresholdMin = 1;
  static const int thresholdMax = 9999;
  static const int openedDaysMin = 1;
  static const int openedDaysMax = 365;

  /// 点「本次不再提示」后的暂缓时长。
  static const Duration snoozeDuration = Duration(hours: 72);

  /// 全新安装 / 未改过设置时的默认值：三项全部关闭。
  static const ReminderSettings defaults = ReminderSettings();

  final bool beanEnabled;
  final int beanThreshold;
  final bool totalEnabled;
  final int totalThreshold;
  final bool openedEnabled;
  final int openedDays;

  ReminderSettings copyWith({
    bool? beanEnabled,
    int? beanThreshold,
    bool? totalEnabled,
    int? totalThreshold,
    bool? openedEnabled,
    int? openedDays,
  }) {
    return ReminderSettings(
      beanEnabled: beanEnabled ?? this.beanEnabled,
      beanThreshold: beanThreshold ?? this.beanThreshold,
      totalEnabled: totalEnabled ?? this.totalEnabled,
      totalThreshold: totalThreshold ?? this.totalThreshold,
      openedEnabled: openedEnabled ?? this.openedEnabled,
      openedDays: openedDays ?? this.openedDays,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReminderSettings &&
          beanEnabled == other.beanEnabled &&
          beanThreshold == other.beanThreshold &&
          totalEnabled == other.totalEnabled &&
          totalThreshold == other.totalThreshold &&
          openedEnabled == other.openedEnabled &&
          openedDays == other.openedDays;

  @override
  int get hashCode => Object.hash(
        beanEnabled,
        beanThreshold,
        totalEnabled,
        totalThreshold,
        openedEnabled,
        openedDays,
      );
}

/// 命中的豆款余量提醒项（排序后）。
class BeanAlertItem {
  const BeanAlertItem({
    required this.beanId,
    required this.name,
    required this.remaining,
  });

  final String beanId;
  final String name;
  final int remaining;
}

/// 命中的开封超期袋（排序后）。
class OverdueBagItem {
  const OverdueBagItem({
    required this.bagId,
    required this.beanId,
    required this.beanName,
    required this.days,
  });

  final String bagId;
  final String beanId;
  final String beanName;

  /// 今天 − 开封日期（本地自然日）。
  final int days;
}

/// 提示条命中结果：与是否处于暂缓无关，仅描述当前命中了哪些原因。
class ReminderBanner {
  const ReminderBanner({
    required this.totalAlert,
    required this.totalRemaining,
    required this.totalThreshold,
    required this.beanAlerts,
    required this.beanThreshold,
    required this.overdueBags,
    required this.overdueThresholdDays,
  });

  static const ReminderBanner empty = ReminderBanner(
    totalAlert: false,
    totalRemaining: 0,
    totalThreshold: 0,
    beanAlerts: [],
    beanThreshold: 0,
    overdueBags: [],
    overdueThresholdDays: 0,
  );

  final bool totalAlert;
  final int totalRemaining;
  final int totalThreshold;
  final List<BeanAlertItem> beanAlerts;
  final int beanThreshold;
  final List<OverdueBagItem> overdueBags;
  final int overdueThresholdDays;

  bool get hasReasons =>
      totalAlert || beanAlerts.isNotEmpty || overdueBags.isNotEmpty;

  /// 命中的豆款 id（卡片余量高亮使用，暂缓不影响）。
  Set<String> get beanAlertBeanIds => {for (final a in beanAlerts) a.beanId};

  String get totalLine => '豆仓共剩 ${totalRemaining}g，低于阈值 ${totalThreshold}g';

  String get beanLine {
    if (beanAlerts.isEmpty) return '';
    if (beanAlerts.length == 1) {
      final a = beanAlerts.first;
      return '${a.name} 剩 ${a.remaining}g，低于阈值 ${beanThreshold}g';
    }
    if (beanAlerts.length == 2) {
      final a = beanAlerts[0];
      final b = beanAlerts[1];
      return '${a.name} 剩 ${a.remaining}g、${b.name} 剩 ${b.remaining}g，低于阈值 ${beanThreshold}g';
    }
    final first = beanAlerts.first;
    return '${first.name} 剩 ${first.remaining}g 等 ${beanAlerts.length} 款，低于阈值 ${beanThreshold}g';
  }

  String get overdueLine {
    if (overdueBags.isEmpty) return '';
    if (overdueBags.length == 1) {
      final b = overdueBags.first;
      return '${b.beanName} 已开封 ${b.days} 天，尚未喝完';
    }
    return '${overdueBags.first.beanName} 等 ${overdueBags.length} 袋已开封超过 $overdueThresholdDays 天';
  }

  /// 提示条行：固定顺序 总量 → 豆款 → 超期（未命中的类型不占行）。
  List<String> get lines => [
        if (totalAlert) totalLine,
        if (beanAlerts.isNotEmpty) beanLine,
        if (overdueBags.isNotEmpty) overdueLine,
      ];
}

/// 按 PRD 5.4 计算当前命中的提醒原因（不处理暂缓；暂缓由调用方判定显示）。
ReminderBanner buildReminderBanner({
  required RemainingSummary summary,
  required ReminderSettings settings,
  required DateTime now,
}) {
  final totalAlert = settings.totalEnabled &&
      summary.totalRemaining > 0 &&
      summary.totalRemaining < settings.totalThreshold;

  final beanAlerts = <BeanAlertItem>[];
  if (settings.beanEnabled) {
    for (final bean in summary.beans) {
      if (bean.drinkingCount < 1) continue;
      if (bean.unopenedCount != 0) continue;
      if (bean.remaining <= 0 || bean.remaining >= settings.beanThreshold) continue;
      beanAlerts.add(
        BeanAlertItem(beanId: bean.id, name: bean.name, remaining: bean.remaining),
      );
    }
    beanAlerts.sort((a, b) {
      final r = a.remaining.compareTo(b.remaining);
      if (r != 0) return r;
      final n = a.name.compareTo(b.name);
      if (n != 0) return n;
      return a.beanId.compareTo(b.beanId);
    });
  }

  final overdueBags = <OverdueBagItem>[];
  if (settings.openedEnabled) {
    // 用年月日构造 UTC 日期求自然日差，避免夏令时 23 小时日被算成 0 天。
    final today = DateTime.utc(now.year, now.month, now.day);
    final hits = <(RemainingBag, int)>[];
    for (final bag in summary.drinkingBags) {
      final opened = parseYmd(bag.openedDate);
      if (opened == null) continue;
      final openedDay = DateTime.utc(opened.year, opened.month, opened.day);
      final days = today.difference(openedDay).inDays;
      if (days < settings.openedDays) continue;
      hits.add((bag, days));
    }
    hits.sort((a, b) {
      final d = b.$2.compareTo(a.$2);
      if (d != 0) return d;
      final c = a.$1.createdAt.compareTo(b.$1.createdAt);
      if (c != 0) return c;
      return a.$1.id.compareTo(b.$1.id);
    });
    for (final hit in hits) {
      overdueBags.add(
        OverdueBagItem(
          bagId: hit.$1.id,
          beanId: hit.$1.beanId,
          beanName: hit.$1.beanName,
          days: hit.$2,
        ),
      );
    }
  }

  return ReminderBanner(
    totalAlert: totalAlert,
    totalRemaining: summary.totalRemaining,
    totalThreshold: settings.totalThreshold,
    beanAlerts: beanAlerts,
    beanThreshold: settings.beanThreshold,
    overdueBags: overdueBags,
    overdueThresholdDays: settings.openedDays,
  );
}

/// 下一次需要自动重算提醒的时刻：暂缓到期时刻与下一个本地零点的较早者。
/// 三项提醒全关且未暂缓时返回 null（不会再有命中变化）。
DateTime? nextReminderRefreshAt({
  required DateTime now,
  required ReminderSettings settings,
  required DateTime? snoozeUntil,
}) {
  final candidates = <DateTime>[];
  if (snoozeUntil != null && now.isBefore(snoozeUntil)) {
    candidates.add(snoozeUntil);
  }
  if (settings.beanEnabled || settings.totalEnabled || settings.openedEnabled) {
    candidates.add(DateTime(now.year, now.month, now.day + 1));
  }
  if (candidates.isEmpty) return null;
  candidates.sort();
  return candidates.first;
}
