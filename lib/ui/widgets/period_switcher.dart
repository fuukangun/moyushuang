import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'common.dart';

const _tabular = [FontFeature.tabularFigures()];

/// 年份 / 年月切换器：`‹ 2026年 ›`、`‹ 2026年12月 ›`。
///
/// 统计页与日历页共用；`canPrev` 默认 true（统计页行为不变），日历页按最早年份控制左箭头。
class PeriodSwitcher extends StatelessWidget {
  const PeriodSwitcher({
    super.key,
    required this.label,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
    required this.onTapLabel,
    required this.prevTooltip,
    required this.nextTooltip,
    this.canPrev = true,
  });

  final String label;
  final bool canPrev;
  final bool canNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onTapLabel;
  final String prevTooltip;
  final String nextTooltip;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          PeriodArrowButton(
            icon: Icons.chevron_left_rounded,
            enabled: canPrev,
            tooltip: prevTooltip,
            onTap: onPrev,
          ),
          Expanded(
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onTapLabel,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        letterSpacing: -0.1,
                        fontFeatures: _tabular,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          PeriodArrowButton(
            icon: Icons.chevron_right_rounded,
            enabled: canNext,
            tooltip: nextTooltip,
            onTap: onNext,
          ),
        ],
      ),
    );
  }
}

class PeriodArrowButton extends StatelessWidget {
  const PeriodArrowButton({
    super.key,
    required this.icon,
    required this.enabled,
    required this.onTap,
    required this.tooltip,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: enabled ? onTap : null,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: enabled ? c.card : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: c.line, width: 1),
              ),
              child: Icon(icon, size: 20, color: enabled ? c.ink : c.line),
            ),
          ),
        ),
      ),
    );
  }
}

class PeriodPickCell extends StatelessWidget {
  const PeriodPickCell({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? c.brand : c.field,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: selected ? c.brand : c.line, width: 1),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                color: selected ? c.onBrand : c.ink,
                fontFeatures: _tabular,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 「选择年月」弹层：年份切换 + 1–12 月网格。
Future<DateTime?> showMonthPickerSheet(
  BuildContext context, {
  required DateTime selected,
  required int earliestYear,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => _MonthPickerSheet(selected: selected, earliestYear: earliestYear),
  );
}

class _MonthPickerSheet extends StatefulWidget {
  const _MonthPickerSheet({required this.selected, required this.earliestYear});

  final DateTime selected;
  final int earliestYear;

  @override
  State<_MonthPickerSheet> createState() => _MonthPickerSheetState();
}

class _MonthPickerSheetState extends State<_MonthPickerSheet> {
  late int _year = widget.selected.year;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final now = DateTime.now();
    final currentYear = now.year;
    final currentMonth = now.month;
    final minYear = math.min(
      widget.earliestYear,
      math.min(widget.selected.year, currentYear),
    );
    final canPrevYear = _year > minYear;
    final canNextYear = _year < currentYear;
    return SheetShell(
      title: '选择年月',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                PeriodArrowButton(
                  icon: Icons.chevron_left_rounded,
                  enabled: canPrevYear,
                  tooltip: '上一年',
                  onTap: () => setState(() => _year--),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '$_year年',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        fontFeatures: _tabular,
                      ),
                    ),
                  ),
                ),
                PeriodArrowButton(
                  icon: Icons.chevron_right_rounded,
                  enabled: canNextYear,
                  tooltip: '下一年',
                  onTap: () => setState(() => _year++),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 8.0;
                final cellWidth = (constraints.maxWidth - spacing * 3) / 4;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (var m = 1; m <= 12; m++)
                      SizedBox(
                        width: cellWidth,
                        height: 40,
                        child: PeriodPickCell(
                          label: '$m月',
                          selected: _year == widget.selected.year &&
                              m == widget.selected.month,
                          enabled: !(_year == currentYear && m > currentMonth),
                          onTap: () => Navigator.of(context).pop(DateTime(_year, m, 1)),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '当前年份晚于当前月的月份不可选；点击月份立即切换并关闭弹层。',
                style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
