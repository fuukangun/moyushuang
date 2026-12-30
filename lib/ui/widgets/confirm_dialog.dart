import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'common.dart';

class _DialogShell extends StatelessWidget {
  const _DialogShell({
    required this.icon,
    required this.title,
    required this.content,
    required this.actions,
    this.danger = true,
  });

  final IconData icon;
  final String title;
  final Widget content;
  final List<Widget> actions;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: (danger ? c.danger : c.brand).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 24, color: danger ? c.danger : c.brand),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: c.ink),
            ),
            const SizedBox(height: 8),
            content,
            const SizedBox(height: 18),
            Row(children: actions),
          ],
        ),
      ),
    );
  }
}

Widget _dialogButton({
  required BuildContext context,
  required String label,
  required VoidCallback? onTap,
  required bool primary,
  bool danger = false,
}) {
  final c = AppColors.of(context);
  if (!primary) {
    return Expanded(
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(44),
          foregroundColor: c.ink,
          side: BorderSide(color: c.line),
        ),
        child: Text(label),
      ),
    );
  }
  return Expanded(
    child: FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        backgroundColor: danger ? c.danger : c.brand,
        foregroundColor: danger ? c.onDanger : c.onBrand,
        disabledBackgroundColor: (danger ? c.danger : c.brand).withValues(alpha: 0.35),
        disabledForegroundColor: (danger ? c.onDanger : c.onBrand).withValues(alpha: 0.75),
      ),
      child: Text(label),
    ),
  );
}

/// 危险操作确认弹窗：取消在左、确认在右。
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '删除',
  String cancelLabel = '取消',
  bool danger = true,
  IconData icon = Icons.delete_outline_rounded,
}) async {
  final c = AppColors.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => _DialogShell(
      icon: icon,
      title: title,
      danger: danger,
      content: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13.5, color: c.muted, height: 1.55),
      ),
      actions: [
        _dialogButton(
          context: ctx,
          label: cancelLabel,
          onTap: () => Navigator.of(ctx).pop(false),
          primary: false,
        ),
        const SizedBox(width: 10),
        _dialogButton(
          context: ctx,
          label: confirmLabel,
          onTap: () => Navigator.of(ctx).pop(true),
          primary: true,
          danger: danger,
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 提示弹窗（单按钮）。
Future<void> showInfoDialog(
  BuildContext context, {
  required String title,
  required String message,
  String buttonLabel = '知道了',
  IconData icon = Icons.info_outline_rounded,
}) async {
  final c = AppColors.of(context);
  await showDialog<void>(
    context: context,
    builder: (ctx) => _DialogShell(
      icon: icon,
      title: title,
      danger: false,
      content: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13.5, color: c.muted, height: 1.55),
      ),
      actions: [
        _dialogButton(
          context: ctx,
          label: buttonLabel,
          onTap: () => Navigator.of(ctx).pop(),
          primary: true,
          danger: false,
        ),
      ],
    ),
  );
}

/// 放弃未保存修改确认：返回 true 表示放弃。
Future<bool> showDiscardDialog(BuildContext context) {
  return showConfirmDialog(
    context,
    title: '放弃未保存的修改？',
    message: '当前填写的内容尚未保存。',
    confirmLabel: '放弃',
    cancelLabel: '继续编辑',
    danger: true,
    icon: Icons.edit_off_outlined,
  );
}

/// 重复豆款弹窗：返回 true 表示「改为添加一袋」。
Future<bool> showDuplicateBeanDialog(
  BuildContext context, {
  required String name,
  required String roaster,
}) async {
  final c = AppColors.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => _DialogShell(
      icon: Icons.local_cafe_outlined,
      title: '已存在同款豆子',
      danger: false,
      content: Text(
        '「$name · $roaster」已在豆仓中，是否改为给该豆款添加一袋？',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13.5, color: c.muted, height: 1.55),
      ),
      actions: [
        _dialogButton(
          context: ctx,
          label: '修改信息',
          onTap: () => Navigator.of(ctx).pop(false),
          primary: false,
        ),
        const SizedBox(width: 10),
        _dialogButton(
          context: ctx,
          label: '改为添加一袋',
          onTap: () => Navigator.of(ctx).pop(true),
          primary: true,
          danger: false,
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 清空全部数据确认弹窗：输入「清空」后确认按钮才可用。
Future<bool> showClearDataDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => const _ClearDataDialog(),
  );
  return result ?? false;
}

class _ClearDataDialog extends StatefulWidget {
  const _ClearDataDialog();

  @override
  State<_ClearDataDialog> createState() => _ClearDataDialogState();
}

class _ClearDataDialogState extends State<_ClearDataDialog> {
  final _controller = TextEditingController();

  bool get _canConfirm => _controller.text.trim() == '清空';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(18)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: c.danger.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.delete_forever_outlined, size: 24, color: c.danger),
            ),
            const SizedBox(height: 12),
            Text(
              '清空全部数据？',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: c.ink),
            ),
            const SizedBox(height: 8),
            Text(
              '将删除本机全部装备、豆款、购买袋、冲煮方案与饮用记录，且无法恢复。建议先导出备份。主题与提醒设置会保留。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: c.muted, height: 1.55),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              onChanged: (_) => setState(() {}),
              onTapOutside: (_) => dismissKeyboard(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
              decoration: const InputDecoration(hintText: '请输入「清空」以确认'),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _dialogButton(
                  context: context,
                  label: '取消',
                  onTap: () => Navigator.of(context).pop(false),
                  primary: false,
                ),
                const SizedBox(width: 10),
                _dialogButton(
                  context: context,
                  label: '确认清空',
                  onTap: _canConfirm ? () => Navigator.of(context).pop(true) : null,
                  primary: true,
                  danger: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
