import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/reminder.dart';
import '../../core/theme/app_colors.dart';
import '../../data/backup/backup_import_service.dart';
import '../../state/backup_controller.dart';
import '../../state/providers.dart';
import '../sheets/reminder_sheet.dart';
import '../sheets/simple_sheets.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _importBackup(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(importControllerProvider.notifier);
    if (ref.read(importControllerProvider).loading) return;
    try {
      final preview = await controller.pickAndPreview();
      if (preview != null && context.mounted) {
        await context.push('/settings/import/preview');
      }
    } on ImportValidationException catch (e) {
      if (context.mounted) {
        await showInfoDialog(
          context,
          title: '无法导入',
          message: e.message,
          icon: Icons.error_outline_rounded,
        );
      }
    } catch (_) {
      if (context.mounted) {
        await showInfoDialog(
          context,
          title: '无法导入',
          message: '无法读取所选文件，请重试',
          icon: Icons.error_outline_rounded,
        );
      }
    }
  }

  Future<void> _clearAll(BuildContext context, WidgetRef ref) async {
    final ok = await showClearDataDialog(context);
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(settingsRepositoryProvider).clearAll();
      ref.read(warehouseControllerProvider.notifier).clearAll();
      ref.read(dataVersionProvider.notifier).state++;
      if (!context.mounted) return;
      context.go('/warehouse');
      AppSnack.show(context, '已清空全部数据');
    } catch (_) {
      if (context.mounted) AppSnack.show(context, '操作失败，请重试');
    }
  }

  Future<void> _openReminder(BuildContext context, WidgetRef ref, ReminderKind kind) async {
    // 始终从仓库读取最新设置，避免异步缓存未刷新时用旧的其他两项覆盖刚保存的改动。
    late ReminderSettings settings;
    try {
      settings = await ref.read(settingsRepositoryProvider).getReminderSettings();
    } catch (_) {
      settings = ref.read(reminderSettingsProvider).valueOrNull ?? ReminderSettings.defaults;
    }
    if (!context.mounted) return;
    await showReminderSheet(context, kind, settings);
  }

  String _reminderTail(ReminderSettings? settings, ReminderKind kind) {
    if (settings == null) return '';
    return switch (kind) {
      ReminderKind.bean =>
        settings.beanEnabled ? '低于 ${settings.beanThreshold}g' : '已关闭',
      ReminderKind.total =>
        settings.totalEnabled ? '低于 ${settings.totalThreshold}g' : '已关闭',
      ReminderKind.opened =>
        settings.openedEnabled ? '超过 ${settings.openedDays} 天' : '已关闭',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final counts = ref.watch(equipmentCountsProvider).valueOrNull;
    final version = ref.watch(appVersionProvider).valueOrNull ?? appVersion;
    final importing = ref.watch(importControllerProvider.select((s) => s.loading));
    final reminderSettings = ref.watch(reminderSettingsProvider).valueOrNull;

    final themeLabel = switch (themeMode) {
      ThemeMode.system => '跟随系统',
      ThemeMode.light => '浅色',
      ThemeMode.dark => '深色',
    };
    final equipmentTail = counts == null
        ? ''
        : '滤杯 ${counts['filter'] ?? 0} · 磨豆机 ${counts['grinder'] ?? 0}';

    return ListView(
      padding: const EdgeInsets.only(bottom: 28),
      children: [
        const PageHeader(title: '设置', subtitle: '数据与偏好'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: AppCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(
                    'assets/app_icon.png',
                    width: 38,
                    height: 38,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        appName,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        appSlogan,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: c.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'v$version',
                  style: TextStyle(fontSize: 11.5, color: c.muted),
                ),
              ],
            ),
          ),
        ),
        const _GroupTitle('装备'),
        _SettingGroup(
          children: [
            _SettingRow(
              icon: Icons.local_cafe_outlined,
              title: '装备管理',
              subtitle: '管理滤杯与磨豆机',
              tail: equipmentTail,
              onTap: () => context.push('/settings/equipment'),
            ),
          ],
        ),
        const _GroupTitle('数据管理'),
        _SettingGroup(
          children: [
            _SettingRow(
              icon: Icons.file_upload_outlined,
              title: '导出备份',
              subtitle: '生成备份文件，换手机时导入恢复',
              onTap: () => context.push('/settings/export'),
            ),
            _SettingRow(
              icon: Icons.file_download_outlined,
              title: '导入备份',
              subtitle: '选择备份文件并预览合并结果',
              trailing: importing
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.brand),
                    )
                  : null,
              onTap: importing ? null : () => _importBackup(context, ref),
            ),
            _SettingRow(
              icon: Icons.delete_outline_rounded,
              title: '清空全部数据',
              subtitle: '清空装备、豆款、购买袋、方案与饮用记录',
              danger: true,
              onTap: () => _clearAll(context, ref),
            ),
          ],
        ),
        const _GroupTitle('提醒'),
        _SettingGroup(
          children: [
            _SettingRow(
              icon: Icons.notifications_none_rounded,
              title: '豆款余量提醒',
              subtitle: '在喝豆款余量低于阈值时提示',
              tail: _reminderTail(reminderSettings, ReminderKind.bean),
              onTap: () => _openReminder(context, ref, ReminderKind.bean),
            ),
            _SettingRow(
              icon: Icons.notifications_none_rounded,
              title: '总量余量提醒',
              subtitle: '豆仓总剩余低于阈值时提示',
              tail: _reminderTail(reminderSettings, ReminderKind.total),
              onTap: () => _openReminder(context, ref, ReminderKind.total),
            ),
            _SettingRow(
              icon: Icons.schedule_rounded,
              title: '开封超期提醒',
              subtitle: '开袋超过设定天数仍未喝完时提示',
              tail: _reminderTail(reminderSettings, ReminderKind.opened),
              onTap: () => _openReminder(context, ref, ReminderKind.opened),
            ),
          ],
        ),
        const _GroupTitle('偏好'),
        _SettingGroup(
          children: [
            _SettingRow(
              icon: Icons.wb_sunny_outlined,
              title: '主题模式',
              tail: themeLabel,
              onTap: () async {
                final mode = await showThemeSheet(context, current: themeMode);
                if (mode != null) {
                  await ref.read(themeModeProvider.notifier).setMode(mode);
                }
              },
            ),
            _SettingRow(
              icon: Icons.info_outline_rounded,
              title: '关于磨遇爽',
              tail: 'v$version',
              onTap: () => context.push('/settings/about'),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.verified_user_outlined, size: 17, color: c.muted),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '完全离线运行 · 不申请网络权限',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: c.muted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '不收集、不上传任何数据；所有记录只保存在本机，换机由你主动导出与导入备份。',
                      style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.55),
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

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 7),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: c.muted),
      ),
    );
  }
}

class _SettingGroup extends StatelessWidget {
  const _SettingGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.line, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i != children.length - 1)
                Divider(height: 1, indent: 46, color: c.line),
            ],
          ],
        ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.tail,
    this.trailing,
    this.danger = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? tail;
  final Widget? trailing;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fg = danger ? c.danger : c.ink;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
          child: Row(
            children: [
              Icon(icon, size: 20, color: danger ? c.danger : c.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: fg),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
              if (tail != null && tail!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  tail!,
                  style: TextStyle(fontSize: 12, color: c.muted),
                ),
              ],
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 19, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}
