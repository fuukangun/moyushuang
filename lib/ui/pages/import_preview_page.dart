import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../data/backup/merge_engine.dart';
import '../../state/backup_controller.dart';
import '../../state/providers.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/page_scaffold.dart';

class ImportPreviewPage extends ConsumerWidget {
  const ImportPreviewPage({super.key});

  void _close(BuildContext context, WidgetRef ref) {
    ref.read(importControllerProvider.notifier).reset();
    context.pop();
  }

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(importControllerProvider.notifier).confirmImport();
      ref.read(dataVersionProvider.notifier).state++;
      if (!context.mounted) return;
      context.pushReplacement('/settings/import/result');
    } catch (_) {
      if (context.mounted) AppSnack.show(context, '导入失败，本机数据未改变');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final state = ref.watch(importControllerProvider);
    final preview = state.preview;
    if (preview == null) {
      return AppPageScaffold(
        title: '导入预览',
        body: EmptyState(
          icon: Icons.file_download_outlined,
          title: '没有可预览的导入内容',
          subtitle: '请返回设置重新选择备份文件',
          buttonLabel: '返回',
          onButton: () => context.pop(),
        ),
      );
    }
    final result = preview.result;
    final noChanges = result.noChanges;
    final exportedAt = preview.exportedAtUtc;
    final metaParts = <String>[
      '导出时间 ${exportedAt == null ? '未知' : formatLocalDateTime(exportedAt)}',
      if (preview.appVersion.isNotEmpty) '版本 ${preview.appVersion}',
      '备份 v${preview.schemaVersion}',
    ];

    return AppPageScaffold(
      title: '导入预览',
      bottomBar: noChanges
          ? BottomActionButton(
              label: '关闭',
              onPressed: () => _close(context, ref),
            )
          : Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: state.loading ? null : () => _close(context, ref),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: BottomActionButton(
                    label: '确认导入',
                    loading: state.loading,
                    onPressed: () => _confirm(context, ref),
                  ),
                ),
              ],
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          AppCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.description_outlined, size: 20, color: c.brand),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preview.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: c.ink),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        metaParts.join(' · '),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: c.muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              children: [
                _TableHeader(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Divider(height: 1, color: c.line),
                ),
                _CounterRow(label: '装备', counters: result.equipmentCounters),
                _CounterRow(label: '豆款', counters: result.beanCounters),
                _CounterRow(label: '购买袋', counters: result.bagCounters),
                _CounterRow(label: '冲煮方案', counters: result.planCounters),
                _CounterRow(label: '饮用记录', counters: result.drinkLogCounters),
              ],
            ),
          ),
          if (result.invalidTotal > 0) ...[
            const SizedBox(height: 12),
            InfoBanner(
              icon: Icons.warning_amber_rounded,
              text: '有 ${result.invalidTotal} 条记录因格式不完整被跳过。',
            ),
          ],
          const SizedBox(height: 12),
          _ExpectedCard(result: result),
          const SizedBox(height: 14),
          Text(
            '导入会按记录 ID 合并：备份中较新的记录会覆盖本机同 ID 记录，备份中较新的删除标记会删除本机对应记录；本机独有的记录会保留。',
            style: TextStyle(fontSize: 12.5, color: c.muted, height: 1.6),
          ),
          if (noChanges) ...[
            const SizedBox(height: 18),
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded, size: 20, color: c.brand),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '备份与本机数据一致，无需导入',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: c.ink),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExpectedCard extends StatelessWidget {
  const _ExpectedCard({required this.result});

  final MergeResult result;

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
                '合并后预计（本机）',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.muted),
              ),
              const Spacer(),
              Text('仅统计有效记录', style: TextStyle(fontSize: 10, color: c.muted)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ExpectedCell(value: result.finalEquipmentCount, unit: '件', label: '装备'),
              _ExpectedCell(value: result.finalBeanCount, unit: '款', label: '豆款'),
              _ExpectedCell(value: result.finalBagCount, unit: '袋', label: '购买袋'),
              _ExpectedCell(value: result.finalPlanCount, unit: '套', label: '冲煮方案'),
              _ExpectedCell(value: result.finalDrinkLogCount, unit: '条', label: '饮用记录'),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExpectedCell extends StatelessWidget {
  const _ExpectedCell({required this.value, required this.unit, required this.label});

  final int value;
  final String unit;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$value',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  TextSpan(
                    text: unit,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: c.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              maxLines: 1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 9.5, color: c.muted),
          ),
        ],
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final style = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: c.muted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(flex: 20, child: Text('类型', style: style)),
          for (final label in const ['新增', '更新', '删除', '跳过'])
            Expanded(
              flex: 14,
              child: Text(label, textAlign: TextAlign.center, style: style),
            ),
        ],
      ),
    );
  }
}

class _CounterRow extends StatelessWidget {
  const _CounterRow({required this.label, required this.counters});
  final String label;
  final MergeCounters counters;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget num(int value, Color color) => Expanded(
          flex: 14,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: value == 0 ? c.muted : color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            flex: 20,
            child: Text(
              label,
              style: TextStyle(fontSize: 13.5, color: c.ink, fontWeight: FontWeight.w500),
            ),
          ),
          num(counters.added, c.brand),
          num(counters.updated, c.ink),
          num(counters.deleted, c.danger),
          num(counters.skipped, c.muted),
        ],
      ),
    );
  }
}
