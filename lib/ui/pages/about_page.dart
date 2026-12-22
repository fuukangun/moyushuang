import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/theme/app_colors.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/page_scaffold.dart';

class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final version = ref.watch(appVersionProvider).valueOrNull ?? appVersion;
    return AppPageScaffold(
      title: '关于与隐私',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
        children: [
          Center(
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(21),
                  child: Image.asset(
                    'assets/app_icon.png',
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  appName,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: c.ink),
                ),
                const SizedBox(height: 5),
                Text(
                  appSlogan,
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
                const SizedBox(height: 6),
                Text(
                  '版本 $version',
                  style: TextStyle(fontSize: 12, color: c.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          AppCard(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.shield_outlined, size: 18, color: c.brand),
                    const SizedBox(width: 8),
                    Text(
                      '隐私说明',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: c.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '磨遇爽完全离线运行，不申请网络权限，不收集、不上传任何数据。所有装备、豆款、购买袋、冲煮方案与饮用记录只保存在本机；换机迁移由你主动导出与导入备份文件完成。',
                  style: TextStyle(fontSize: 13, color: c.muted, height: 1.65),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.description_outlined, size: 18, color: c.brand),
                    const SizedBox(width: 8),
                    Text(
                      '备份与数据',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: c.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '备份格式：moyushuang-backup v4',
                  style: TextStyle(fontSize: 13, color: c.muted, height: 1.6),
                ),
                const SizedBox(height: 4),
                Text(
                  '本机数据保存在应用私有目录的 SQLite 数据库中，其他应用无法读取。',
                  style: TextStyle(fontSize: 12.5, color: c.muted, height: 1.6),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
