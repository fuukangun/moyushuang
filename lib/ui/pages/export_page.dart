import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/stats.dart';
import '../../state/providers.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/page_scaffold.dart';

class ExportPage extends ConsumerStatefulWidget {
  const ExportPage({super.key});

  @override
  ConsumerState<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends ConsumerState<ExportPage> {
  bool _exporting = false;

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final version = await loadAppVersion();
      final device = await loadDeviceInfo();
      final result = await ref
          .read(exportServiceProvider)
          .buildBackup(appVersion: version, device: device);
      final fileService = ref.read(backupFileServiceProvider);
      final file = await fileService.writeBackupFile(result.fileName, result.bytes);
      await fileService.shareBackup(file, subject: '磨遇爽备份文件');
      if (!mounted) return;
      AppSnack.show(context, '已生成备份文件 ${result.fileName}');
    } catch (_) {
      if (mounted) AppSnack.show(context, '导出失败，请重试');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final async = ref.watch(exportSummaryProvider);
    return AppPageScaffold(
      title: '导出备份',
      bottomBar: BottomActionButton(
        label: '导出备份文件',
        loading: _exporting,
        onPressed: _export,
      ),
      body: async.when(
        loading: () => const ListSkeleton(count: 2),
        error: (_, __) => ErrorRetry(
          onRetry: () => ref.invalidate(exportSummaryProvider),
        ),
        data: (summary) => _buildBody(context, c, summary),
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppColors c, ExportSummary summary) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          '导出一份包含全部装备、豆款、购买袋、冲煮方案与饮用记录的备份文件，换手机时在新手机导入即可恢复。',
          style: TextStyle(fontSize: 13.5, color: c.muted, height: 1.6),
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SummaryCell(label: '装备', value: '${summary.equipmentCount} 件'),
                  _SummaryCell(label: '豆款', value: '${summary.beanCount} 款'),
                  _SummaryCell(label: '购买袋', value: '${summary.bagCount} 袋'),
                  _SummaryCell(label: '冲煮方案', value: '${summary.planCount} 套'),
                  _SummaryCell(label: '饮用记录', value: '${summary.drinkLogCount} 条'),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: c.line),
              const SizedBox(height: 10),
              Text(
                '备份文件同时包含已删除记录的同步标记，用于合并导入时同步删除；摘要只统计当前有效的装备、豆款、购买袋、方案与饮用记录。',
                style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.55),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.description_outlined, size: 18, color: c.brand),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('文件名规则', style: TextStyle(fontSize: 12, color: c.muted)),
                    const SizedBox(height: 4),
                    Text(
                      'moyushuang-backup-YYYYMMDD-HHmmss.json',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '时间为导出时的本地时间。',
                      style: TextStyle(fontSize: 11.5, color: c.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '备份文件为 moyushuang-backup v4 格式的 UTF-8 编码 JSON 文本，包含 data 的 SHA-256 校验和；导出后可在任意文本编辑器中打开查看。',
          style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.55),
        ),
      ],
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({required this.label, required this.value});
  final String label;
  final String value;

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
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: c.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: c.muted),
          ),
        ],
      ),
    );
  }
}
