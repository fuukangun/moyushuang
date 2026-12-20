import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import 'app_snack.dart';

/// 底部导航 Shell：仅在豆仓、日历、统计、设置四个 Tab 页显示。
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  Future<void> _openNewPurchase(BuildContext context) async {
    final msg = await context.push<String>('/purchase/new');
    if (msg != null && context.mounted) {
      AppSnack.show(context, msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final index = navigationShell.currentIndex;
    // 键盘弹出时不压缩外壳，也不显示右下角新增按钮，避免被输入法顶起。
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        top: true,
        bottom: false,
        child: navigationShell,
      ),
      floatingActionButton: index == 0 && !keyboardOpen
          ? FloatingActionButton(
              onPressed: () => _openNewPurchase(context),
              tooltip: '新增购买',
              child: const Icon(Icons.add_rounded, size: 28),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: c.card,
          border: Border(top: BorderSide(color: c.line, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 58,
            child: Row(
              children: [
                _NavItem(
                  label: '豆仓',
                  icon: Icons.coffee_outlined,
                  activeIcon: Icons.coffee_rounded,
                  selected: index == 0,
                  onTap: () => navigationShell.goBranch(0, initialLocation: index == 0),
                ),
                _NavItem(
                  label: '日历',
                  icon: Icons.calendar_month_outlined,
                  activeIcon: Icons.calendar_month_rounded,
                  selected: index == 1,
                  onTap: () => navigationShell.goBranch(1, initialLocation: index == 1),
                ),
                _NavItem(
                  label: '统计',
                  icon: Icons.bar_chart_outlined,
                  activeIcon: Icons.bar_chart_rounded,
                  selected: index == 2,
                  onTap: () => navigationShell.goBranch(2, initialLocation: index == 2),
                ),
                _NavItem(
                  label: '设置',
                  icon: Icons.settings_outlined,
                  activeIcon: Icons.settings_rounded,
                  selected: index == 3,
                  onTap: () => navigationShell.goBranch(3, initialLocation: index == 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final color = selected ? c.brand : c.muted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(selected ? activeIcon : icon, size: 22, color: color),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                    color: color,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
