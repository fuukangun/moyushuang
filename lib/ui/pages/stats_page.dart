import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/derived.dart';
import '../../core/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/stats.dart';
import '../../state/providers.dart';
import '../sheets/simple_sheets.dart';
import '../widgets/common.dart';

const _tabular = [FontFeature.tabularFigures()];

class StatsPage extends ConsumerWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportType = ref.watch(statsReportTypeProvider);
    final year = ref.watch(statsYearProvider);
    final month = ref.watch(statsMonthProvider);
    return Column(
      children: [
        const PageHeader(title: '购买统计', subtitle: '按年或按月回看'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
          child: _ReportSegmented(
            value: reportType,
            onChanged: (v) => ref.read(statsReportTypeProvider.notifier).state = v,
          ),
        ),
        Expanded(
          child: reportType == StatsReportType.annual
              ? _AnnualBody(year: year)
              : _MonthlyBody(month: month),
        ),
      ],
    );
  }
}

/// 「年报表 / 月报表」分段切换。
class _ReportSegmented extends StatelessWidget {
  const _ReportSegmented({required this.value, required this.onChanged});

  final StatsReportType value;
  final ValueChanged<StatsReportType> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget item(StatsReportType type, String label) {
      final selected = value == type;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(type),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? c.card : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 3,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                  color: selected ? c.ink : c.muted,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          item(StatsReportType.annual, '年报表'),
          item(StatsReportType.monthly, '月报表'),
        ],
      ),
    );
  }
}

/// 月报表主体。
class _MonthlyBody extends ConsumerWidget {
  const _MonthlyBody({required this.month});

  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final isCurrentMonth = month.year == now.year && month.month == now.month;
    final async = ref.watch(statsProvider(month));
    final earliestYear = ref.watch(statsEarliestYearProvider).valueOrNull ?? now.year;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
      children: [
        _PeriodSwitcher(
          label: formatMonthCn(month),
          prevTooltip: '上个月',
          nextTooltip: '下个月',
          canNext: !isCurrentMonth,
          onPrev: () => ref.read(statsMonthProvider.notifier).state = prevMonth(month),
          onNext: () => ref.read(statsMonthProvider.notifier).state = nextMonth(month),
          onTapLabel: () async {
            final picked = await showMonthPickerSheet(
              context,
              selected: month,
              earliestYear: earliestYear,
            );
            if (picked != null) {
              ref.read(statsMonthProvider.notifier).state = picked;
            }
          },
        ),
        const SizedBox(height: 6),
        async.when(
          loading: () => const _LoadingBlock(),
          error: (_, __) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: ErrorRetry(
              onRetry: () => ref.invalidate(statsProvider(month)),
            ),
          ),
          data: (stats) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MetricGrid(stats: stats),
              if (stats.isEmpty) ...[
                const SizedBox(height: 18),
                _StatsEmpty(title: '${month.year}年${month.month}月还没有购买记录'),
              ] else ...[
                const SizedBox(height: 12),
                _MonthlyDistSection(stats: stats),
              ],
              const SizedBox(height: 14),
              const _NoteLine('按购买日期所在月份；未填写购买日期的购买袋不计入。'),
            ],
          ),
        ),
      ],
    );
  }
}

/// 年报表主体。
class _AnnualBody extends ConsumerStatefulWidget {
  const _AnnualBody({required this.year});

  final int year;

  @override
  ConsumerState<_AnnualBody> createState() => _AnnualBodyState();
}

class _AnnualBodyState extends ConsumerState<_AnnualBody> {
  int? _selectedMonth;
  int? _selectionYear;

  @override
  Widget build(BuildContext context) {
    final year = widget.year;
    final now = DateTime.now();
    final isCurrentYear = year >= now.year;
    final async = ref.watch(annualStatsProvider(year));
    final earliestYear = ref.watch(statsEarliestYearProvider).valueOrNull ?? now.year;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
      children: [
        _PeriodSwitcher(
          label: '$year年',
          prevTooltip: '上一年',
          nextTooltip: '下一年',
          canNext: !isCurrentYear,
          onPrev: () => ref.read(statsYearProvider.notifier).state = year - 1,
          onNext: () => ref.read(statsYearProvider.notifier).state = year + 1,
          onTapLabel: () async {
            final picked = await showYearPickerSheet(
              context,
              selected: year,
              earliestYear: earliestYear,
            );
            if (picked != null) {
              ref.read(statsYearProvider.notifier).state = picked;
            }
          },
        ),
        const SizedBox(height: 6),
        async.when(
          loading: () => const _LoadingBlock(),
          error: (_, __) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: ErrorRetry(
              onRetry: () => ref.invalidate(annualStatsProvider(year)),
            ),
          ),
          data: (stats) {
            final selected = (_selectionYear == year && _selectedMonth != null)
                ? _selectedMonth!
                : stats.peakMonthIndex;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _YearSummaryCard(stats: stats),
                if (stats.isEmpty) ...[
                  const SizedBox(height: 14),
                  _StatsEmpty(title: '$year年还没有购买记录'),
                ] else ...[
                  const SizedBox(height: 8),
                  _MonthlySpendCard(
                    stats: stats,
                    selectedMonth: selected,
                    onSelect: (m) => setState(() {
                      _selectedMonth = m;
                      _selectionYear = year;
                    }),
                  ),
                  const SizedBox(height: 10),
                  _AnnualDistSection(stats: stats),
                ],
                const SizedBox(height: 14),
                const _NoteLine('按购买日期所在年份；未填写购买日期的购买袋不计入。'),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _LoadingBlock extends StatelessWidget {
  const _LoadingBlock();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 48),
      child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
    );
  }
}

/// 年份 / 年月切换器：`‹ 2026年 ›`、`‹ 2026年12月 ›`。
class _PeriodSwitcher extends StatelessWidget {
  const _PeriodSwitcher({
    required this.label,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
    required this.onTapLabel,
    required this.prevTooltip,
    required this.nextTooltip,
  });

  final String label;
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
          _ArrowButton(
            icon: Icons.chevron_left_rounded,
            enabled: true,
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
          _ArrowButton(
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

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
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

/// 空状态（统计页）。
class _StatsEmpty extends StatelessWidget {
  const _StatsEmpty({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Center(
        child: Column(
          children: [
            SizedBox(
              width: 88,
              height: 88,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    decoration: BoxDecoration(color: c.chip, shape: BoxShape.circle),
                  ),
                  Icon(Icons.bar_chart_rounded, size: 38, color: c.brand),
                  Positioned(
                    top: 17,
                    right: 17,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: c.accent.withValues(alpha: 0.75),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 18,
                    left: 15,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: c.accent.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(
              '为购买袋填写购买日期后，这里会自动生成统计。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: c.muted, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteLine extends StatelessWidget {
  const _NoteLine(this.body);

  final String body;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '统计口径：',
            style: TextStyle(fontWeight: FontWeight.w500, color: c.ink),
          ),
          TextSpan(text: body),
        ],
        style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.55),
      ),
    );
  }
}

/// 年报汇总卡：年度总花费 + 三列小指标。
class _YearSummaryCard extends StatelessWidget {
  const _YearSummaryCard({required this.stats});

  final AnnualStats stats;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final avg = averagePricePerGramLabel(stats.totalCents, stats.totalGrams);
    final hasPerGram = avg.endsWith('/g');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('年度总花费', style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.4)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatMoney(stats.totalCents),
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: c.ink,
                letterSpacing: -0.4,
                height: 1.2,
                fontFeatures: _tabular,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _YearCell(
                  label: '购买袋数',
                  value: '${stats.bagCount}',
                  unit: '袋',
                  highlight: true,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _YearCell(
                  label: '购入总克数',
                  value: '${stats.totalGrams}',
                  unit: 'g',
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _YearCell(
                  label: '平均克价',
                  value: hasPerGram ? avg.substring(0, avg.length - 2) : avg,
                  unit: hasPerGram ? '/g' : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _YearCell extends StatelessWidget {
  const _YearCell({
    required this.label,
    required this.value,
    this.unit,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String? unit;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: c.muted, height: 1.4),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: highlight ? c.brand : c.ink,
                    height: 1.3,
                  ),
                ),
                if (unit != null)
                  TextSpan(
                    text: unit == '袋' ? ' $unit' : unit,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                      color: c.muted,
                    ),
                  ),
              ],
              style: const TextStyle(fontFeatures: _tabular),
            ),
          ),
        ),
      ],
    );
  }
}

/// 月报 2×2 指标卡。
class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.stats});

  final MonthlyStats stats;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final avg = averagePricePerGramLabel(stats.totalCents, stats.totalGrams);
    final hasPerGram = avg.endsWith('/g');

    Widget value(String text, {String? unit}) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: text,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: c.ink),
              ),
              if (unit != null)
                TextSpan(
                  text: unit == '/g' ? unit : ' $unit',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w400, color: c.muted),
                ),
            ],
            style: const TextStyle(fontFeatures: _tabular),
          ),
        ),
      );
    }

    Widget cell(String label, Widget child) {
      return Expanded(
        child: AppCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 11.5, color: c.muted)),
              const SizedBox(height: 4),
              child,
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cell('购买袋数', value('${stats.bagCount}', unit: '袋')),
              const SizedBox(width: 8),
              cell('购买花费', value(formatMoney(stats.totalCents))),
            ],
          ),
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cell('购入总克数', value('${stats.totalGrams}', unit: 'g')),
              const SizedBox(width: 8),
              cell(
                '平均克价',
                value(
                  hasPerGram ? avg.substring(0, avg.length - 2) : avg,
                  unit: hasPerGram ? '/g' : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 占比分区标题栏：左侧标题与口径说明，右侧下拉选择统计维度。
class _DistSectionHeader extends StatelessWidget {
  const _DistSectionHeader({
    required this.caption,
    required this.dimension,
    required this.onTap,
  });

  final String caption;
  final StatsDimension dimension;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      children: [
        Text(
          '占比统计',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: c.ink),
        ),
        const SizedBox(width: 6),
        Text(caption, style: TextStyle(fontSize: 11, color: c.muted)),
        const Spacer(),
        Semantics(
          button: true,
          label: '统计维度：${dimension.label}',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTap,
              child: Container(
                height: 32,
                padding: const EdgeInsets.only(left: 10, right: 5),
                decoration: BoxDecoration(
                  color: c.field,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: c.line, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      dimension.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: c.muted),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> _pickStatsDimension(
  BuildContext context,
  WidgetRef ref,
  StatsDimension current,
) async {
  final picked = await showSingleOptionSheet(
    context,
    title: '选择统计维度',
    options: [for (final d in StatsDimension.values) d.label],
    current: current.label,
  );
  if (picked == null) return;
  final next = StatsDimension.values.firstWhere((d) => d.label == picked);
  ref.read(statsDimensionProvider.notifier).state = next;
}

/// 月报占比分区（按花费）：烘焙商 / 处理法 / 烘焙程度合并为一张卡，下拉切换。
class _MonthlyDistSection extends ConsumerWidget {
  const _MonthlyDistSection({required this.stats});

  final MonthlyStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final dimension = ref.watch(statsDimensionProvider);
    final rows = switch (dimension) {
      StatsDimension.roaster => stats.roasters,
      StatsDimension.process => stats.processes,
      StatsDimension.roastLevel => stats.roastLevels,
    };
    return AppCard(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DistSectionHeader(
            caption: '按花费',
            dimension: dimension,
            onTap: () => _pickStatsDimension(context, ref, dimension),
          ),
          const SizedBox(height: 10),
          if (rows.isEmpty)
            Text('暂无数据', style: TextStyle(fontSize: 12.5, color: c.muted))
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i != 0) const SizedBox(height: 10),
              _DistRowView(row: rows[i]),
            ],
        ],
      ),
    );
  }
}

class _DistRowView extends StatelessWidget {
  const _DistRowView({required this.row});

  final DistRow row;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final name = row.name.isEmpty ? '未填写' : row.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: c.ink, height: 1.4),
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: formatMoney(row.cents),
                    style: TextStyle(color: c.ink, fontWeight: FontWeight.w500),
                  ),
                  TextSpan(
                    text: ' · ${row.percent}%',
                    style: TextStyle(color: c.muted),
                  ),
                ],
                style: const TextStyle(fontSize: 11.5, fontFeatures: _tabular),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Semantics(
          label: '$name，${formatMoney(row.cents)}，占 ${row.percent}%',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: row.percent / 100,
              minHeight: 5,
              backgroundColor: c.track,
              color: c.brand,
            ),
          ),
        ),
      ],
    );
  }
}

/// 年报每月购买花费折线图卡片。
class _MonthlySpendCard extends StatelessWidget {
  const _MonthlySpendCard({
    required this.stats,
    required this.selectedMonth,
    required this.onSelect,
  });

  final AnnualStats stats;
  final int selectedMonth;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final idx = selectedMonth.clamp(0, 11);
    final monthCents = stats.monthlyCents[idx];
    return AppCard(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  '每月购买花费',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: c.ink),
                ),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${idx + 1}月',
                      style: TextStyle(color: c.ink, fontWeight: FontWeight.w500),
                    ),
                    TextSpan(text: ' · ', style: TextStyle(color: c.muted)),
                    TextSpan(
                      text: formatMoney(monthCents),
                      style: TextStyle(color: c.brand, fontWeight: FontWeight.w500),
                    ),
                  ],
                  style: TextStyle(
                    fontSize: 11.5,
                    color: c.muted,
                    fontFeatures: _tabular,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Semantics(
            container: true,
            label:
                '${stats.year}年每月购买花费折线图，当前显示${idx + 1}月 ${formatMoney(monthCents)}',
            child: _MonthlySpendChart(
              values: stats.monthlyCents,
              selectedIndex: idx,
              onSelect: onSelect,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text('单位：元', style: TextStyle(fontSize: 10.5, color: c.muted)),
              ),
              Text('点击图表可查看某月花费', style: TextStyle(fontSize: 10.5, color: c.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _MonthlySpendChart extends StatelessWidget {
  const _MonthlySpendChart({
    required this.values,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<int> values;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const double _height = 116;
  static const double _rightPad = 6;

  void _handleTap(TapDownDetails details, double width, double plotLeft) {
    final plotWidth = width - plotLeft - _rightPad;
    if (plotWidth <= 0) return;
    final dx = (details.localPosition.dx - plotLeft).clamp(0.0, plotWidth);
    final index = (dx / (plotWidth / 11)).round().clamp(0, 11);
    onSelect(index);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final axisStyle = _MonthlySpendPainter.axisTextStyle(c.muted);
    final plotLeft = _MonthlySpendPainter.plotLeftFor(values, axisStyle);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _handleTap(d, width, plotLeft),
          child: SizedBox(
            width: width,
            height: _height,
            child: CustomPaint(
              painter: _MonthlySpendPainter(
                values: values,
                selectedIndex: selectedIndex,
                plotLeft: plotLeft,
                brand: c.brand,
                muted: c.muted,
                line: c.line,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MonthlySpendPainter extends CustomPainter {
  _MonthlySpendPainter({
    required this.values,
    required this.selectedIndex,
    required this.plotLeft,
    required this.brand,
    required this.muted,
    required this.line,
  });

  final List<int> values;
  final int selectedIndex;
  final double plotLeft;
  final Color brand;
  final Color muted;
  final Color line;

  static const double _rightPad = 6;
  static const double _top = 8;
  static const double _bottomPad = 20;

  static TextStyle axisTextStyle(Color muted) => TextStyle(
        color: muted,
        fontSize: 9.5,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static double _niceStep(double raw) {
    if (raw <= 0) return 1;
    final exp = (math.log(raw) / math.ln10).floor();
    final pow10 = math.pow(10, exp).toDouble();
    final f = raw / pow10;
    double nice;
    if (f <= 1) {
      nice = 1;
    } else if (f <= 2) {
      nice = 2;
    } else if (f <= 5) {
      nice = 5;
    } else {
      nice = 10;
    }
    return nice * pow10;
  }

  static String _formatYuan(double yuan) {
    if ((yuan - yuan.roundToDouble()).abs() < 1e-6) {
      return yuan.toStringAsFixed(0);
    }
    return yuan.toStringAsFixed(1);
  }

  /// 纵轴刻度文本宽度决定绘图区左边距，避免窄屏或大字体下刻度被裁切。
  static double plotLeftFor(List<int> values, TextStyle style) {
    final maxCents = values.fold<int>(0, (a, b) => a > b ? a : b);
    final stepYuan = _niceStep(maxCents / 100 / 3);
    var maxWidth = 0.0;
    for (var i = 0; i < 4; i++) {
      final label = i == 0 ? '0' : '¥${_formatYuan(stepYuan * i)}';
      final tp = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      if (tp.width > maxWidth) maxWidth = tp.width;
    }
    return math.max(30, maxWidth + 10);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plotRight = size.width - _rightPad;
    final plotTop = _top;
    final plotBottom = size.height - _bottomPad;
    final plotWidth = plotRight - plotLeft;
    final plotHeight = plotBottom - plotTop;
    if (plotWidth <= 0 || plotHeight <= 0) return;

    final maxCents = values.fold<int>(0, (a, b) => a > b ? a : b);
    final stepYuan = _niceStep(maxCents / 100 / 3);
    final axisMaxYuan = stepYuan * 3;

    double yFor(int cents) {
      final ratio = axisMaxYuan <= 0 ? 0.0 : ((cents / 100) / axisMaxYuan).clamp(0.0, 1.0);
      return plotBottom - ratio * plotHeight;
    }

    double xFor(int i) => plotLeft + plotWidth * i / 11;

    final gridPaint = Paint()
      ..color = line
      ..strokeWidth = 1;
    final axisStyle = axisTextStyle(muted);

    for (var i = 0; i < 4; i++) {
      final y = plotBottom - plotHeight * i / 3;
      canvas.drawLine(Offset(plotLeft, y), Offset(plotRight, y), gridPaint);
      final label = i == 0 ? '0' : '¥${_formatYuan(stepYuan * i)}';
      final tp = TextPainter(
        text: TextSpan(text: label, style: axisStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plotLeft - 5 - tp.width, y - tp.height / 2));
    }

    for (var i = 0; i < 12; i++) {
      final tp = TextPainter(
        text: TextSpan(text: '${i + 1}月', style: axisStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (xFor(i) - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(x, plotBottom + 6));
    }

    final linePaint = Paint()
      ..color = brand
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final path = Path();
    for (var i = 0; i < 12; i++) {
      final x = xFor(i);
      final y = yFor(values[i]);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, linePaint);

    for (var i = 0; i < 12; i++) {
      final x = xFor(i);
      final y = yFor(values[i]);
      final isSelected = i == selectedIndex;
      final isZero = values[i] == 0;
      if (isSelected) {
        canvas.drawCircle(Offset(x, y), 5.5, Paint()..color = brand.withValues(alpha: 0.18));
        canvas.drawCircle(Offset(x, y), 2.8, Paint()..color = brand);
      } else if (isZero) {
        canvas.drawCircle(Offset(x, y), 1.8, Paint()..color = muted.withValues(alpha: 0.45));
      } else {
        canvas.drawCircle(Offset(x, y), 2.4, Paint()..color = brand);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlySpendPainter oldDelegate) {
    return oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.plotLeft != plotLeft ||
        oldDelegate.brand != brand ||
        oldDelegate.muted != muted ||
        oldDelegate.line != line ||
        !_sameValues(oldDelegate.values, values);
  }

  static bool _sameValues(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// 年报占比分区（按花费）：烘焙商 / 处理法 / 烘焙程度合并为一张卡，下拉切换。
class _AnnualDistSection extends ConsumerWidget {
  const _AnnualDistSection({required this.stats});

  final AnnualStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final dimension = ref.watch(statsDimensionProvider);
    final rows = switch (dimension) {
      StatsDimension.roaster => stats.roasters,
      StatsDimension.process => stats.processes,
      StatsDimension.roastLevel => stats.roastLevels,
    };
    return AppCard(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DistSectionHeader(
            caption: '按花费',
            dimension: dimension,
            onTap: () => _pickStatsDimension(context, ref, dimension),
          ),
          const SizedBox(height: 10),
          if (rows.isEmpty)
            Text('暂无数据', style: TextStyle(fontSize: 12.5, color: c.muted))
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i != 0) const SizedBox(height: 10),
              _AnnualDistRowView(row: rows[i]),
            ],
        ],
      ),
    );
  }
}

class _AnnualDistRowView extends StatelessWidget {
  const _AnnualDistRowView({required this.row});

  final AnnualDistRow row;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final name = row.name.isEmpty ? '未填写' : row.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: c.ink, height: 1.4),
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: formatMoney(row.cents),
                    style: TextStyle(color: c.ink, fontWeight: FontWeight.w500),
                  ),
                  TextSpan(
                    text: ' · ${row.percent}%',
                    style: TextStyle(color: c.muted),
                  ),
                ],
                style: const TextStyle(fontSize: 11.5, fontFeatures: _tabular),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Semantics(
          label: '$name，${formatMoney(row.cents)}，占 ${row.percent}%',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: row.percent / 100,
              minHeight: 5,
              backgroundColor: c.track,
              color: c.brand,
            ),
          ),
        ),
      ],
    );
  }
}

/// 「选择年份」弹层：3 列年份网格，范围最早有购买记录的年份至当前年。
Future<int?> showYearPickerSheet(
  BuildContext context, {
  required int selected,
  required int earliestYear,
}) {
  final nowYear = DateTime.now().year;
  final minYear = math.min(earliestYear, math.min(selected, nowYear));
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => SheetShell(
      title: '选择年份',
      scrollable: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 8.0;
            final cellWidth = (constraints.maxWidth - spacing * 2) / 3;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (var y = nowYear; y >= minYear; y--)
                  SizedBox(
                    width: cellWidth,
                    height: 42,
                    child: _PickCell(
                      label: '$y年',
                      selected: y == selected,
                      enabled: true,
                      onTap: () => Navigator.of(ctx).pop(y),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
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
                _ArrowButton(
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
                _ArrowButton(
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
                        child: _PickCell(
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

class _PickCell extends StatelessWidget {
  const _PickCell({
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
