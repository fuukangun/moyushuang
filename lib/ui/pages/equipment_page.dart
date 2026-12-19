import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/result.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/equipment_repository.dart';
import '../../state/providers.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_scaffold.dart';

class EquipmentPage extends ConsumerWidget {
  const EquipmentPage({super.key});

  Future<void> _add(BuildContext context, EquipmentType type) async {
    final res = await context.push<Object?>('/settings/equipment/new?type=${type.code}');
    if (res is String && context.mounted) AppSnack.show(context, res);
  }

  Future<void> _edit(BuildContext context, String id) async {
    final res = await context.push<Object?>('/settings/equipment/$id/edit');
    if (res is String && context.mounted) AppSnack.show(context, res);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, EquipmentUsage item) async {
    final e = item.equipment;
    final repo = ref.read(equipmentRepositoryProvider);
    try {
      final count = await repo.usageCount(e.id);
      if (!context.mounted) return;
      if (count > 0) {
        await showInfoDialog(
          context,
          title: '无法删除装备',
          message: '「${e.name}」正被 $count 套冲煮方案使用。请先在这些方案中改用其他装备，再回来删除。',
          buttonLabel: '知道了',
        );
        return;
      }
      final ok = await showConfirmDialog(
        context,
        title: '删除这件装备？',
        message: '「${e.name}」删除后无法在本机恢复。',
      );
      if (ok != true || !context.mounted) return;
      await repo.delete(e.id);
      ref.read(dataVersionProvider.notifier).state++;
      if (context.mounted) AppSnack.show(context, '装备已删除');
    } on EquipmentInUseException catch (ex) {
      if (context.mounted) {
        await showInfoDialog(
          context,
          title: '无法删除装备',
          message: '「${ex.equipmentName}」正被 ${ex.referenceCount} 套冲煮方案使用。请先在这些方案中改用其他装备，再回来删除。',
          buttonLabel: '知道了',
        );
      }
    } catch (_) {
      if (context.mounted) AppSnack.show(context, '操作失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(equipmentListProvider);
    return AppPageScaffold(
      title: '装备管理',
      body: async.when(
        loading: () => const ListSkeleton(count: 3),
        error: (_, __) => ErrorRetry(
          onRetry: () => ref.invalidate(equipmentListProvider),
        ),
        data: (items) {
          final filters = items.where((e) => e.equipment.isFilter).toList();
          final grinders = items.where((e) => e.equipment.isGrinder).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _GroupHeader(
                title: '滤杯',
                actionLabel: '添加滤杯',
                onAdd: () => _add(context, EquipmentType.filter),
              ),
              if (filters.isEmpty)
                _EmptyGroup(text: '还没有滤杯，添加后新增方案时可直接选择')
              else
                for (final item in filters)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _EquipmentRow(
                      item: item,
                      subtitle: FilterType.labelOf(item.equipment.filterType?.code),
                      onEdit: () => _edit(context, item.equipment.id),
                      onDelete: () => _delete(context, ref, item),
                    ),
                  ),
              const SizedBox(height: 14),
              _GroupHeader(
                title: '磨豆机',
                actionLabel: '添加磨豆机',
                onAdd: () => _add(context, EquipmentType.grinder),
              ),
              if (grinders.isEmpty)
                _EmptyGroup(text: '还没有磨豆机，添加后新增方案时可直接选择')
              else
                for (final item in grinders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _EquipmentRow(
                      item: item,
                      subtitle: item.usageCount > 0
                          ? '被 ${item.usageCount} 套方案使用'
                          : '暂未被方案使用',
                      onEdit: () => _edit(context, item.equipment.id),
                      onDelete: () => _delete(context, ref, item),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, required this.actionLabel, required this.onAdd});
  final String title;
  final String actionLabel;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: c.ink),
            ),
          ),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: Text(actionLabel),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 40),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyGroup extends StatelessWidget {
  const _EmptyGroup({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, color: c.muted, height: 1.5),
      ),
    );
  }
}

class _EquipmentRow extends StatelessWidget {
  const _EquipmentRow({
    required this.item,
    required this.subtitle,
    required this.onEdit,
    required this.onDelete,
  });

  final EquipmentUsage item;
  final String subtitle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final e = item.equipment;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: c.ink),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11.5, color: c.muted),
                  ),
                ],
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: '装备操作',
            padding: EdgeInsets.zero,
            icon: Icon(Icons.more_horiz_rounded, size: 20, color: c.muted),
            onSelected: (value) {
              if (value == 'edit') {
                onEdit();
              } else if (value == 'delete') {
                onDelete();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem<String>(value: 'edit', child: Text('编辑')),
              PopupMenuItem<String>(
                value: 'delete',
                child: Text('删除', style: TextStyle(color: c.danger)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
