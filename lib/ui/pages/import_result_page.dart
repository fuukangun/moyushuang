import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../state/backup_controller.dart';
import '../widgets/common.dart';
import '../widgets/page_scaffold.dart';

class ImportResultPage extends ConsumerWidget {
  const ImportResultPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final state = ref.watch(importControllerProvider);
    final result = state.preview?.result;
    if (result == null) {
      return AppPageScaffold(
        title: '导入完成',
        body: EmptyState(
          icon: Icons.check_circle_outline_rounded,
          title: '没有导入结果',
          subtitle: '请返回设置页查看当前数据',
          buttonLabel: '完成',
          onButton: () {
            ref.read(importControllerProvider.notifier).reset();
            context.pop();
          },
        ),
      );
    }
    final logCounters = result.drinkLogCounters;
    final logLines = <({String label, int count, Color color})>[
      if (logCounters.added > 0) (label: '新增', count: logCounters.added, color: c.brand),
      if (logCounters.updated > 0) (label: '更新', count: logCounters.updated, color: c.ink),
      if (logCounters.deleted > 0) (label: '删除', count: logCounters.deleted, color: c.danger),
      if (logCounters.skipped > 0) (label: '跳过', count: logCounters.skipped, color: c.muted),
    ];
    return AppPageScaffold(
      title: '导入完成',
      bottomBar: BottomActionButton(
        label: '完成',
        onPressed: () {
          ref.read(importControllerProvider.notifier).reset();
          context.pop();
        },
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: c.brand.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check_circle_rounded, size: 36, color: c.brand),
                ),
                const SizedBox(height: 14),
                Text(
                  '导入完成',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w500, color: c.ink),
                ),
                const SizedBox(height: 6),
                Text(
                  '数据已合并到本机，豆仓与购买统计已同步更新。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: c.muted, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          AppCard(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
            child: Row(
              children: [
                _ResultCell(label: '新增', value: result.added, color: c.brand),
                _ResultCell(label: '更新', value: result.updated, color: c.ink),
                _ResultCell(label: '删除', value: result.deleted, color: c.danger),
                _ResultCell(label: '跳过', value: result.skipped, color: c.muted),
              ],
            ),
          ),
          if (result.invalidTotal > 0) ...[
            const SizedBox(height: 12),
            InfoBanner(
              icon: Icons.warning_amber_rounded,
              text: '${result.invalidTotal} 条记录因格式不完整被跳过',
            ),
          ],
          if (logLines.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '饮用记录',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.muted),
                  ),
                  const SizedBox(height: 4),
                  for (final line in logLines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(color: line.color, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${line.label} · 饮用记录 ${line.count} 条',
                            style: TextStyle(
                              fontSize: 13,
                              color: c.ink,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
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

class _ResultCell extends StatelessWidget {
  const _ResultCell({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w500,
              color: value == 0 ? c.muted : color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 11.5, color: c.muted)),
        ],
      ),
    );
  }
}
