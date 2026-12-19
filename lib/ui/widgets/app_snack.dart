import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// 统一轻提示：深色底浅色字、圆角 12、浮于底部导航之上。
class AppSnack {
  static void show(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final c = AppColors.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink,
        elevation: 0,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(milliseconds: 1800),
        content: Text(
          message,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: c.background),
        ),
      ),
    );
  }
}
