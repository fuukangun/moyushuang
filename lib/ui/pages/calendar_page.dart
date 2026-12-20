import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/derived.dart';
import '../../core/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/drink_log.dart';
import '../../state/providers.dart';
import '../sheets/drink_log_sheet.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/period_switcher.dart';

const _tabular = [FontFeature.tabularFigures()];

/// P16 饮豆日历（底部 Tab 页，无返回键、无 FAB）。
class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  bool _fixingSelection = false;

  Future<void> _selectMonth(DateTime target) async {
    if (!mounted) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentMonth = DateTime(now.year, now.month, 1);
    var normalized = DateTime(target.year, target.month, 1);
    if (normalized.isAfter(currentMonth)) normalized = currentMonth;

    DateTime selected;
    if (sameMonth(normalized, currentMonth)) {
      selected = today;
    } else {
      var day = 1;
      try {
        final logs = await ref.read(calendarLogsProvider(normalized).future);
        day = logs.lastRecordedDay;
      } catch (_) {
        day = 1;
      }
      selected = DateTime(normalized.year, normalized.month, day);
    }
    if (!mounted) return;
    ref.read(calendarMonthProvider.notifier).state = normalized;
    ref.read(calendarSelectedDayProvider.notifier).state = selected;
  }

  void _onTapDay(DateTime day, DateTime today) {
    if (day.isAfter(today)) return;
    final selected = ref.read(calendarSelectedDayProvider);
    if (selected.year == day.year && selected.month == day.month && selected.day == day.day) {
      return;
    }
    ref.read(calendarSelectedDayProvider.notifier).state = day;
  }

  Future<void> _handleOutcome(DrinkLogSheetOutcome? outcome, DateTime fallbackDate) async {
    if (outcome == null || !mounted) return;
    if (outcome.goWarehouse) {
      context.go('/warehouse');
      return;
    }
    final log = outcome.log;
    if (log == null) return;
    final date = parseYmd(log.drunkDate) ?? fallbackDate;
    ref.read(calendarMonthProvider.notifier).state = DateTime(date.year, date.month, 1);
    ref.read(calendarSelectedDayProvider.notifier).state = date;
    ref.read(dataVersionProvider.notifier).state++;
    if (outcome.isEdit) {
      AppSnack.show(context, '已更新记录');
    } else {
      AppSnack.show(context, '已记录：${outcome.beanName ?? ''} · ${log.grams}g');
    }
  }

  Future<void> _addLog(DateTime selected) async {
    final outcome = await showDrinkLogSheet(context, initialDate: ymd(selected));
    await _handleOutcome(outcome, selected);
  }

  Future<void> _editLog(DrinkLogView view) async {
    final date = parseYmd(view.log.drunkDate) ?? DateTime.now();
    final outcome = await showDrinkLogSheet(
      context,
      initialDate: view.log.drunkDate,
      editing: view,
    );
    await _handleOutcome(outcome, date);
  }

  Future<void> _deleteLog(DrinkLogView view) async {
    dismissKeyboard();
    final log = view.log;
    final d = parseYmd(log.drunkDate);
    final dateLabel = d == null ? log.drunkDate : '${d.month}月${d.day}日';
    final ok = await showConfirmDialog(
      context,
      title: '删除这条记录？',
      message: '将删除 $dateLabel 的「${view.beanName} · ${log.grams}g」记录。删除后无法恢复。',
      confirmLabel: '删除',
      cancelLabel: '取消',
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(drinkLogRepositoryProvider).softDelete(log.id);
      if (!mounted) return;
      ref.read(dataVersionProvider.notifier).state++;
      AppSnack.show(context, '已删除记录');
    } catch (_) {
      if (mounted) AppSnack.show(context, '操作失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentMonth = DateTime(now.year, now.month, 1);

    final storedMonth = ref.watch(calendarMonthProvider);
    var month = DateTime(storedMonth.year, storedMonth.month, 1);
    if (month.isAfter(currentMonth)) month = currentMonth;
    var selected = ref.watch(calendarSelectedDayProvider);

    // 防御：选中日晚于今天或不在当前月份时修正回写。
    final bool needFix;
    final DateTime fixed;
    if (!sameMonth(selected, month)) {
      needFix = true;
      fixed = sameMonth(month, currentMonth) ? today : DateTime(month.year, month.month, 1);
    } else if (selected.isAfter(today)) {
      needFix = true;
      fixed = today;
    } else {
      needFix = false;
      fixed = selected;
    }
    if (needFix) {
      selected = fixed;
      if (!_fixingSelection) {
        _fixingSelection = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _fixingSelection = false;
          if (!mounted) return;
          ref.read(calendarSelectedDayProvider.notifier).state = fixed;
        });
      }
    }

    final earliestAsync = ref.watch(calendarEarliestYearProvider);
    final earliestYear = earliestAsync.valueOrNull ?? now.year;
    final minYear = math.min(earliestYear, math.min(month.year, now.year));
    final canPrev = !(month.year <= minYear && month.month == 1);
    final canNext = month.isBefore(currentMonth);
    final logsAsync = ref.watch(calendarLogsProvider(month));

    return Column(
      children: [
        const PageHeader(title: '饮豆日历', subtitle: '每天喝了什么豆、多少克'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
            children: [
              PeriodSwitcher(
                label: formatMonthCn(month),
                prevTooltip: '上个月',
                nextTooltip: '下个月',
                canPrev: canPrev,
                canNext: canNext,
                onPrev: () => _selectMonth(prevMonth(month)),
                onNext: () => _selectMonth(nextMonth(month)),
                onTapLabel: () async {
                  final picked = await showMonthPickerSheet(
                    context,
                    selected: month,
                    earliestYear: earliestYear,
                  );
                  if (picked != null) await _selectMonth(picked);
                },
              ),
              const SizedBox(height: 6),
              logsAsync.when(
                loading: () => const _CalendarSkeleton(),
                error: (_, __) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: ErrorRetry(
                    onRetry: () {
                      ref.invalidate(calendarLogsProvider(month));
                      ref.invalidate(calendarEarliestYearProvider);
                    },
                  ),
                ),
                data: (logs) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _MonthSummaryCard(logs: logs),
                    const SizedBox(height: 10),
                    _CalendarCard(
                      month: month,
                      today: today,
                      selected: selected,
                      logs: logs,
                      onSelect: (d) => _onTapDay(d, today),
                    ),
                    const SizedBox(height: 12),
                    _DaySection(
                      selected: selected,
                      today: today,
                      logs: logs.logsOf(ymd(selected)),
                      onAdd: () => _addLog(selected),
                      onEdit: _editLog,
                      onDelete: _deleteLog,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CalendarSkeleton extends StatelessWidget {
  const _CalendarSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  SkeletonBox(width: 52, height: 12),
                  Spacer(),
                  SkeletonBox(width: 72, height: 11),
                ],
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Expanded(child: SkeletonBox(height: 20)),
                  SizedBox(width: 18),
                  Expanded(child: SkeletonBox(height: 20)),
                  SizedBox(width: 18),
                  Expanded(child: SkeletonBox(height: 20)),
                ],
              ),
              const SizedBox(height: 8),
              const Row(
                children: [
                  Expanded(child: SkeletonBox(height: 10)),
                  SizedBox(width: 18),
                  Expanded(child: SkeletonBox(height: 10)),
                  SizedBox(width: 18),
                  Expanded(child: SkeletonBox(height: 10)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AppCard(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Column(
            children: [
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    const Expanded(child: Center(child: SkeletonBox(width: 12, height: 10))),
                ],
              ),
              const SizedBox(height: 10),
              const SkeletonBox(height: 264, radius: 10),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Row(
          children: [
            SkeletonBox(width: 96, height: 16),
            Spacer(),
            SkeletonBox(width: 64, height: 28, radius: 999),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < 2; i++) ...[
          const SkeletonBox(height: 56, radius: 12),
          const SizedBox(height: 6),
        ],
      ],
    );
  }
}

class _MonthSummaryCard extends StatelessWidget {
  const _MonthSummaryCard({required this.logs});

  final MonthDrinkLogs logs;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '本月小计',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.muted),
              ),
              const Spacer(),
              Text(
                '共 ${logs.recordCount} 条记录',
                style: TextStyle(fontSize: 11, color: c.muted, fontFeatures: _tabular),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _SummaryMetric(value: '${logs.dayCount}', unit: '天', label: '记录天数'),
              _summaryDivider(c),
              _SummaryMetric(value: '${logs.totalGrams}', unit: 'g', label: '合计克数'),
              _summaryDivider(c),
              _SummaryMetric(value: '${logs.beanCount}', unit: '款', label: '涉及豆款'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryDivider(AppColors c) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Container(width: 1, height: 26, color: c.line),
      );
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.value, required this.unit, required this.label});

  final String value;
  final String unit;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    fontFeatures: _tabular,
                  ),
                ),
                TextSpan(
                  text: ' $unit',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: c.muted,
                    fontFeatures: _tabular,
                  ),
                ),
              ],
            ),
            maxLines: 1,
          ),
          const SizedBox(height: 1),
          Text(label, style: TextStyle(fontSize: 10.5, color: c.muted)),
        ],
      ),
    );
  }
}

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.month,
    required this.today,
    required this.selected,
    required this.logs,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final MonthDrinkLogs logs;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final isCurrentMonth = sameMonth(month, today);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: Column(
        children: [
          Row(
            children: [
              for (final w in const ['一', '二', '三', '四', '五', '六', '日'])
                Expanded(
                  child: Center(
                    child: Text(w, style: TextStyle(fontSize: 10.5, color: c.muted)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          LayoutBuilder(
            builder: (context, constraints) {
              final slot = constraints.maxWidth / 7;
              final boxW = slot - 5;
              final boxH = math.max(boxW + 4, 38.0);
              return Column(
                children: [
                  for (var row = 0; row < 6; row++)
                    SizedBox(
                      height: boxH + 5,
                      child: Row(
                        children: [
                          for (var col = 0; col < 7; col++)
                            Expanded(
                              child: _buildCell(
                                context,
                                c,
                                row * 7 + col,
                                firstWeekday,
                                daysInMonth,
                                isCurrentMonth,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 2),
          _DashedDivider(color: c.line),
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 1),
                        child: Container(
                          width: 3.5,
                          height: 3.5,
                          decoration: BoxDecoration(color: c.brand, shape: BoxShape.circle),
                        ),
                      ),
                    const SizedBox(width: 4),
                    Text(
                      '记录条数（最多 3 个）',
                      style: TextStyle(fontSize: 9, color: c.muted),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  '30g',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                    color: c.brand,
                    fontFeatures: _tabular,
                  ),
                ),
                const SizedBox(width: 3),
                Text('当日合计克数', style: TextStyle(fontSize: 9, color: c.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCell(
    BuildContext context,
    AppColors c,
    int index,
    int firstWeekday,
    int daysInMonth,
    bool isCurrentMonth,
  ) {
    final day = index - (firstWeekday - 1) + 1;
    if (day < 1 || day > daysInMonth) {
      return const ExcludeSemantics(child: SizedBox.expand());
    }
    final date = DateTime(month.year, month.month, day);
    final isFuture = isCurrentMonth && day > today.day;
    final isToday = isCurrentMonth && day == today.day;
    final isSelected =
        selected.year == date.year && selected.month == date.month && selected.day == date.day;
    final entries = logs.logsOf(ymd(date));
    final count = entries.length;
    final totalGrams = entries.fold<int>(0, (sum, e) => sum + e.log.grams);

    final dateLabel = '${month.month}月$day日';
    final String semanticsLabel;
    if (isFuture) {
      semanticsLabel = '$dateLabel，未来日期';
    } else if (count > 0) {
      semanticsLabel = '$dateLabel，$count 条记录，合计 $totalGrams 克';
    } else {
      semanticsLabel = '$dateLabel，无记录';
    }

    final Color bg;
    if (count > 0) {
      bg = c.chip;
    } else if (isSelected) {
      bg = c.card;
    } else {
      bg = Colors.transparent;
    }

    final Color dateColor;
    if (isFuture) {
      dateColor = c.muted.withValues(alpha: 0.4);
    } else if (isSelected || isToday) {
      dateColor = c.brand;
    } else {
      dateColor = c.ink;
    }
    final dateWeight = (!isFuture && (isSelected || isToday || count > 0))
        ? FontWeight.w500
        : FontWeight.w400;

    return Semantics(
      button: !isFuture,
      enabled: !isFuture,
      selected: isSelected,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: isFuture ? null : () => onSelect(date),
          child: Padding(
            padding: const EdgeInsets.all(2.5),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
                border: isSelected
                    ? Border.all(color: c.brand, width: 1.5)
                    : Border.all(color: Colors.transparent, width: 1.5),
              ),
              child: MediaQuery.withNoTextScaling(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$day',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.05,
                                fontWeight: dateWeight,
                                color: dateColor,
                                fontFeatures: _tabular,
                              ),
                            ),
                          ),
                          if (count > 0) _RecordDots(count: count, color: c.brand),
                        ],
                      ),
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: count > 0
                            ? Text(
                                drinkGramsBlockLabel(totalGrams),
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 9,
                                  height: 1.05,
                                  fontWeight: FontWeight.w500,
                                  color: c.brand,
                                  letterSpacing: -0.2,
                                  fontFeatures: _tabular,
                                ),
                              )
                            : const SizedBox(height: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordDots extends StatelessWidget {
  const _RecordDots({required this.count, required this.color});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final n = math.min(count, 3);
    if (n <= 0) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 1),
            child: Container(
              width: 3.5,
              height: 3.5,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
      ],
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.selected,
    required this.today,
    required this.logs,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final DateTime selected;
  final DateTime today;
  final List<DrinkLogView> logs;
  final VoidCallback onAdd;
  final ValueChanged<DrinkLogView> onEdit;
  final ValueChanged<DrinkLogView> onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isToday =
        selected.year == today.year && selected.month == today.month && selected.day == today.day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        dayTitleLabel(selected),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: c.ink,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ),
                    if (isToday) ...[
                      const SizedBox(width: 6),
                      Container(
                        height: 19,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.brand,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '今天',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: c.onBrand,
                            height: 1,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: '记一杯',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      dismissKeyboard();
                      onAdd();
                    },
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: c.brand,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 12, color: c.onBrand),
                          const SizedBox(width: 2),
                          Text(
                            '记一杯',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: c.onBrand,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (logs.isEmpty)
          const _EmptyDayCard()
        else
          for (final view in logs)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _RecordCard(
                view: view,
                onEdit: () => onEdit(view),
                onDelete: () => onDelete(view),
              ),
            ),
      ],
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.view,
    required this.onEdit,
    required this.onDelete,
  });

  final DrinkLogView view;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final log = view.log;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            dismissKeyboard();
            onEdit();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              view.beanName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: c.ink,
                              ),
                            ),
                          ),
                          if (view.beanRemoved) ...[
                            const SizedBox(width: 5),
                            Container(
                              height: 18,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: c.chip,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '已移除',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: c.muted,
                                  height: 1,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (view.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          view.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: c.muted),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '${log.grams}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.brand,
                        fontFeatures: _tabular,
                      ),
                    ),
                    Text(' g', style: TextStyle(fontSize: 10, color: c.muted)),
                  ],
                ),
                PopupMenuButton<String>(
                  tooltip: '更多操作',
                  padding: EdgeInsets.zero,
                  iconSize: 20,
                  icon: Icon(Icons.more_horiz_rounded, size: 20, color: c.muted),
                  onSelected: (value) {
                    if (value == 'edit') {
                      onEdit();
                    } else if (value == 'delete') {
                      onDelete();
                    }
                  },
                  itemBuilder: (ctx) => [
                    PopupMenuItem<String>(
                      value: 'edit',
                      height: 40,
                      child: Text('编辑记录', style: TextStyle(fontSize: 13.5, color: c.ink)),
                    ),
                    PopupMenuItem<String>(
                      value: 'delete',
                      height: 40,
                      child: Text('删除记录', style: TextStyle(fontSize: 13.5, color: c.danger)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyDayCard extends StatelessWidget {
  const _EmptyDayCard();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return CustomPaint(
      foregroundPainter: _DashedRRectPainter(color: c.line, radius: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: c.chip, shape: BoxShape.circle),
              child: Icon(Icons.local_cafe_outlined, size: 16, color: c.brand),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '这一天还没有记录',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '点右上角「记一杯」，记下这天喝过的豆子。',
                    style: TextStyle(fontSize: 10, color: c.muted, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _DashedLinePainter(color: color)),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    var x = 0.0;
    while (x < size.width) {
      final end = math.min(x + 4, size.width);
      canvas.drawLine(Offset(x, size.height / 2), Offset(end, size.height / 2), paint);
      x += 8;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) => oldDelegate.color != color;
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rect = Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1);
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final end = math.min(d + 4, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += 8;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
