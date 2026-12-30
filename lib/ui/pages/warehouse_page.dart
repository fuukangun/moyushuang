import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/reminder.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/bag_card.dart';
import '../../data/models/bean.dart';
import '../../data/repositories/bag_repository.dart';
import '../../state/providers.dart';
import '../../state/warehouse_controller.dart';
import '../sheets/filter_sheet.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';

class WarehousePage extends ConsumerStatefulWidget {
  const WarehousePage({super.key});

  @override
  ConsumerState<WarehousePage> createState() => _WarehousePageState();
}

class _WarehousePageState extends ConsumerState<WarehousePage> with WidgetsBindingObserver {
  final _searchController = TextEditingController();

  // 喜爱乐观更新：beanId → 乐观显示值；每豆款序号只让最新一次点击改界面。
  final Map<String, bool> _favoriteOverrides = {};
  final Map<String, int> _favoriteSeq = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchController.text = ref.read(warehouseControllerProvider).keyword;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 后台期间定时器可能被挂起：回到前台时重算一次提醒与暂缓状态。
    if (state == AppLifecycleState.resumed && mounted) {
      ref.read(reminderRevisionProvider.notifier).state++;
    }
  }

  Future<void> _openNewPurchase() async {
    dismissKeyboard();
    final msg = await context.push<String>('/purchase/new');
    if (msg != null && mounted) {
      AppSnack.show(context, msg);
    }
  }

  Future<void> _openDetail(BagCard card) async {
    dismissKeyboard();
    final msg = await context.push<String>(
      '/bean/${card.bean.id}?highlightBagId=${card.bag.id}',
    );
    if (msg != null && mounted) {
      AppSnack.show(context, msg);
    }
  }

  void _clearAll() {
    dismissKeyboard();
    _searchController.clear();
    ref.read(warehouseControllerProvider.notifier).clearAll();
  }

  bool _favoriteOf(Bean bean) => _favoriteOverrides[bean.id] ?? bean.isFavorite;

  Future<void> _toggleFavorite(Bean bean) async {
    final beanId = bean.id;
    final target = !_favoriteOf(bean);
    final seq = (_favoriteSeq[beanId] ?? 0) + 1;
    _favoriteSeq[beanId] = seq;
    // 乐观更新：同款所有卡片按 beanId 读取覆盖值，当帧同步。
    setState(() => _favoriteOverrides[beanId] = target);

    try {
      await ref.read(beanRepositoryProvider).setFavorite(beanId, target);
    } catch (_) {
      if (!mounted || _favoriteSeq[beanId] != seq) return;
      setState(() => _favoriteOverrides.remove(beanId));
      ref.invalidate(warehouseDataProvider);
      AppSnack.show(context, '操作失败，请重试');
      return;
    }

    // 写入成功：刷新豆仓，等新数据到位后再撤离覆盖，避免旧数据回跳。
    if (!mounted || _favoriteSeq[beanId] != seq) return;
    try {
      ref.invalidate(warehouseDataProvider);
      await ref.read(warehouseDataProvider.future);
    } catch (_) {
      if (mounted && _favoriteSeq[beanId] == seq) {
        setState(() => _favoriteOverrides.remove(beanId));
      }
      return;
    }
    if (!mounted || _favoriteSeq[beanId] != seq) return;
    setState(() => _favoriteOverrides.remove(beanId));
  }

  Future<void> _dismissReminder() async {
    dismissKeyboard();
    try {
      final until = DateTime.now().toUtc().add(ReminderSettings.snoozeDuration);
      await ref.read(settingsRepositoryProvider).setSnoozeUntil(until);
      if (!mounted) return;
      ref.read(reminderRevisionProvider.notifier).state++;
      AppSnack.show(context, '3 天内不再提示');
    } catch (_) {
      if (!mounted) return;
      AppSnack.show(context, '操作失败，请重试');
    }
  }

  Future<void> _openFilter(FilterOptions options) async {
    dismissKeyboard();
    final current = ref.read(warehouseControllerProvider);
    final repo = ref.read(bagRepositoryProvider);
    final result = await showFilterSheet(
      context,
      options: options,
      current: current,
      countResults: (sel) => repo
          .listBagCards(
            keyword: current.appliedKeyword,
            status: current.status,
            processes: sel.processes,
            roastLevels: sel.roastLevels,
            repurchases: sel.repurchases,
            origins: sel.origins,
            roasters: sel.roasters,
          )
          .then((list) => list.length),
    );
    if (result != null && mounted) {
      ref.read(warehouseControllerProvider.notifier).applyFilters(
            processes: result.processes,
            roastLevels: result.roastLevels,
            repurchases: result.repurchases,
            origins: result.origins,
            roasters: result.roasters,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(warehouseControllerProvider);
    final async = ref.watch(warehouseDataProvider);
    final reminder = ref.watch(reminderDataProvider).valueOrNull;
    return Column(
      children: [
        const PageHeader(title: '豆仓', subtitle: appSlogan),
        Expanded(
          child: async.when(
            loading: () => const ListSkeleton(count: 4),
            error: (_, __) => ErrorRetry(
              onRetry: () => ref.invalidate(warehouseDataProvider),
            ),
            data: (data) => _buildData(context, data, filter, reminder),
          ),
        ),
      ],
    );
  }

  Widget _buildData(
    BuildContext context,
    WarehouseData data,
    WarehouseFilter filter,
    ReminderData? reminder,
  ) {
    final c = AppColors.of(context);
    final notifier = ref.read(warehouseControllerProvider.notifier);
    return Column(
      children: [
        if (reminder != null && reminder.visible)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: _ReminderBar(data: reminder, onDismiss: _dismissReminder),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: _OverviewCard(
            overview: data.overview,
            totalRemaining: reminder?.summary.totalRemaining,
            totalLow: reminder?.banner.totalAlert ?? false,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: TextField(
            controller: _searchController,
            onChanged: notifier.setKeyword,
            onTapOutside: (_) => dismissKeyboard(),
            textInputAction: TextInputAction.search,
            style: Theme.of(context).textTheme.bodyLarge,
            decoration: InputDecoration(
              hintText: '搜索品名、烘焙商、豆种、产地、风味、渠道或备注',
              prefixIcon: Icon(Icons.search_rounded, size: 20, color: c.muted),
              prefixIconConstraints: const BoxConstraints(minWidth: 38),
              suffixIcon: filter.keyword.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清除搜索',
                      icon: Icon(Icons.close_rounded, size: 18, color: c.muted),
                      onPressed: () {
                        _searchController.clear();
                        notifier.clearKeyword();
                      },
                    ),
              suffixIconConstraints: const BoxConstraints(minWidth: 40),
            ),
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _ChipButton(
                label: '全部',
                selected: filter.status == null,
                onTap: () => notifier.setStatus(null),
              ),
              const SizedBox(width: 8),
              for (final s in const [BagStatus.drinking, BagStatus.unopened, BagStatus.finished]) ...[
                _ChipButton(
                  label: s.label,
                  selected: filter.status == s,
                  onTap: () => notifier.setStatus(s),
                ),
                const SizedBox(width: 8),
              ],
              _FilterButton(
                count: filter.filterBadgeCount,
                active: filter.hasActiveFilters,
                onTap: () => _openFilter(data.options),
              ),
            ],
          ),
        ),
        if (filter.hasActiveFilters)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SizedBox(
              height: 30,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final v in filter.processes) ...[
                    _ActiveFilterChip(
                      label: '处理法：$v',
                      onRemove: () => notifier.removeFilter(FilterKind.process, v),
                    ),
                    const SizedBox(width: 8),
                  ],
                  for (final code in filter.roastLevels) ...[
                    _ActiveFilterChip(
                      label: '烘焙程度：${RoastLevel.labelOf(code)}',
                      onRemove: () => notifier.removeFilter(FilterKind.roastLevel, code),
                    ),
                    const SizedBox(width: 8),
                  ],
                  for (final v in filter.repurchases) ...[
                    _ActiveFilterChip(
                      label: '是否回购：${RepurchaseFilterOption.labelOf(v)}',
                      onRemove: () => notifier.removeFilter(FilterKind.repurchase, v),
                    ),
                    const SizedBox(width: 8),
                  ],
                  for (final v in filter.origins) ...[
                    _ActiveFilterChip(
                      label: '产地/产区：$v',
                      onRemove: () => notifier.removeFilter(FilterKind.origin, v),
                    ),
                    const SizedBox(width: 8),
                  ],
                  for (final v in filter.roasters) ...[
                    _ActiveFilterChip(
                      label: '烘焙商：$v',
                      onRemove: () => notifier.removeFilter(FilterKind.roaster, v),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 4),
        Expanded(child: _buildList(context, data, reminder)),
      ],
    );
  }

  Widget _buildList(BuildContext context, WarehouseData data, ReminderData? reminder) {
    if (data.overview.bagCount == 0) {
      return EmptyState(
        icon: Icons.coffee_outlined,
        title: '豆仓还是空的',
        subtitle: '添加第一袋豆子，开始记录它的风味与冲煮方案',
        buttonLabel: '添加豆子',
        onButton: _openNewPurchase,
      );
    }
    if (data.cards.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: '没有找到匹配的购买记录',
        subtitle: '试试更换关键词或清除筛选',
        buttonLabel: '清除搜索与筛选',
        onButton: _clearAll,
      );
    }
    return ListView.separated(
      key: const PageStorageKey('warehouse_list'),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        96 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      itemCount: data.cards.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final card = data.cards[i];
        return _WarehouseBagCard(
          card: card,
          isFavorite: _favoriteOf(card.bean),
          onToggleFavorite: () => _toggleFavorite(card.bean),
          onTap: () => _openDetail(card),
          beanRemaining: reminder?.summary.beanRemaining[card.bean.id],
          lowBeanRemaining: reminder?.banner.beanAlertBeanIds.contains(card.bean.id) ?? false,
        );
      },
    );
  }
}

class _ReminderBar extends StatelessWidget {
  const _ReminderBar({required this.data, required this.onDismiss});

  final ReminderData data;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      container: true,
      label: data.banner.lines.join('；'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 3,
              child: ColoredBox(color: c.accent),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 8, 6, 9),
              decoration: BoxDecoration(
                color: c.card,
                border: Border.all(color: c.line, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.notifications_none_rounded, size: 16, color: c.accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '豆仓提醒',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: c.ink,
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: '本次不再提示，3 天内不再显示',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: onDismiss,
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 36),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              alignment: Alignment.center,
                              child: Text(
                                '本次不再提示',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: c.brand,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  for (final line in data.banner.lines)
                    Padding(
                      padding: const EdgeInsets.only(top: 3, right: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: c.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              line,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: c.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.overview,
    this.totalRemaining,
    this.totalLow = false,
  });
  final WarehouseOverview overview;
  final int? totalRemaining;
  final bool totalLow;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final tabular = const [FontFeature.tabularFigures()];
    return SizedBox(
      width: double.infinity,
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '豆仓总览',
                    style: TextStyle(fontSize: 11.5, color: c.muted),
                  ),
                ),
                Text(
                  '豆款 ${overview.beanCount} 款',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: c.muted,
                    fontFeatures: tabular,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${overview.bagCount}',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    letterSpacing: -0.5,
                    height: 1.2,
                    fontFeatures: tabular,
                  ),
                ),
                const SizedBox(width: 4),
                Text('袋', style: TextStyle(fontSize: 13, color: c.muted)),
                const SizedBox(width: 8),
                Text('在仓购买袋', style: TextStyle(fontSize: 11.5, color: c.muted)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(label: '在喝', count: overview.drinkingCount, color: c.brand),
                ),
                Expanded(
                  child: _MiniStat(label: '未开封', count: overview.unopenedCount, color: c.accent),
                ),
                Expanded(
                  child: _MiniStat(label: '已喝完', count: overview.finishedCount, color: c.muted),
                ),
              ],
            ),
            if (totalRemaining != null) ...[
              const SizedBox(height: 10),
              Container(height: 1, color: c.line),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('剩余豆量', style: TextStyle(fontSize: 11.5, color: c.muted)),
                  const Spacer(),
                  Text(
                    '${totalRemaining}g',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: totalLow ? c.accent : c.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                  if (totalLow) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: c.chip,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '低于阈值',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: c.accent,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.count, required this.color});
  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: c.muted)),
        const SizedBox(height: 2),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ChipButton extends StatelessWidget {
  const _ChipButton({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            dismissKeyboard();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? c.brand : c.card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected ? c.brand : c.line, width: 1),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected ? c.onBrand : c.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.active, required this.onTap});
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      label: count > 0 ? '筛选，已选 $count 项' : '筛选',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            dismissKeyboard();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: active ? c.chip : c.card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: active ? c.brand : c.line, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune_rounded, size: 14, color: active ? c.brand : c.muted),
                const SizedBox(width: 4),
                Text(
                  '筛选',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: active ? c.brand : c.ink,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 5),
                  Container(
                    constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.brand, borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: c.onBrand,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({required this.label, required this.onRemove});
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      label: '移除筛选条件 $label',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            dismissKeyboard();
            onRemove();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(999)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11.5, color: c.muted, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 4),
                Icon(Icons.close_rounded, size: 13, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WarehouseBagCard extends StatelessWidget {
  const _WarehouseBagCard({
    required this.card,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onTap,
    this.beanRemaining,
    this.lowBeanRemaining = false,
  });

  final BagCard card;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTap;
  final int? beanRemaining;
  final bool lowBeanRemaining;

  // 卡片内边距与爱心占位：爱心视觉 18dp、热区 36×36dp；
  // 第一行只预留 26×20 的空白位，36×36 命中区由外层 Stack 叠加，不抬高第一行与卡片。
  static const double _padLeft = 14;
  static const double _padTop = 12;
  static const double _heartSlot = 26;
  static const double _heartHit = 36;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bean = card.bean;
    final bag = card.bag;
    // 第二行：烘焙商 · 产地/产区 · 海拔（按录入原值展示，不带标签）；产地/产区与海拔
    // 为选填，为空时不追加，也不再在产地为空时用豆种兜底（豆种固定在第三行）。
    final origin = bean.origin?.trim() ?? '';
    final altitude = bean.altitude?.trim() ?? '';
    final sub = [
      bean.roaster,
      if (origin.isNotEmpty) origin,
      if (altitude.isNotEmpty) altitude,
    ].join(' · ');
    // 第三行保持「处理法 · 烘焙程度 · 豆种」；第四行展示豆款级风味描述，
    // 规格与克价随购买袋变化，不再进入豆款卡片（仍在豆款详情购买记录展示）。
    final flavor = bean.flavorNotes.trim();
    final tabular = const [FontFeature.tabularFigures()];
    return Stack(
      children: [
        AppCard(
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(_padLeft, _padTop, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(width: _heartSlot, height: 20),
                  Expanded(
                    child: Text(
                      bean.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: c.ink),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusTag(label: bag.status.label, statusCode: bag.status.code),
                  if (card.sameBeanBagCount > 1) ...[
                    const SizedBox(width: 6),
                    TagPill(label: '同款 ${card.sameBeanBagCount} 袋', small: true),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: c.muted),
              ),
              const SizedBox(height: 3),
              Text(
                '${bean.process} · ${bean.roastLevel.label} · ${bean.variety}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.muted),
              ),
              if (flavor.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  flavor,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: c.ink),
                ),
              ],
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: c.chip,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_cafe_outlined,
                      size: 14,
                      color: card.hasPlan ? c.brand : c.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        card.planSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: card.hasPlan ? c.ink : c.muted,
                          fontFeatures: tabular,
                        ),
                      ),
                    ),
                    if (beanRemaining != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '余 ${beanRemaining}g',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: lowBeanRemaining ? FontWeight.w600 : FontWeight.w400,
                          color: lowBeanRemaining
                              ? c.accent
                              : (beanRemaining == 0
                                  ? c.muted.withValues(alpha: 0.55)
                                  : c.muted),
                          fontFeatures: tabular,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        // 爱心命中区叠加在卡片左上角：图标中心 (23, 22)dp 与第一行视觉中心对齐，
        // 图标视觉范围 14–32dp，热区 36×36dp（x 5–41、y 4–40），不越过第二行。
        Positioned(
          left: 5,
          top: 4,
          width: _heartHit,
          height: _heartHit,
          child: _FavoriteButton(
            beanName: bean.name,
            isFavorite: isFavorite,
            onTap: onToggleFavorite,
          ),
        ),
      ],
    );
  }
}

/// 豆款喜爱按钮：视觉 18dp（未喜爱空心次文字色 / 已喜爱实心强调色），
/// 命中区由外层给定 36×36dp；点击触发轻触感与约 150ms 缩放 / 颜色过渡。
class _FavoriteButton extends StatefulWidget {
  const _FavoriteButton({
    required this.beanName,
    required this.isFavorite,
    required this.onTap,
  });

  final String beanName;
  final bool isFavorite;
  final VoidCallback onTap;

  @override
  State<_FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<_FavoriteButton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.15).chain(CurveTween(curve: Curves.easeOut)),
      weight: 2,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.15, end: 1.0).chain(CurveTween(curve: Curves.easeIn)),
      weight: 3,
    ),
  ]).animate(_controller);

  @override
  void didUpdateWidget(covariant _FavoriteButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isFavorite != widget.isFavorite) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final color = widget.isFavorite ? c.accent : c.muted;
    return Semantics(
      button: true,
      selected: widget.isFavorite,
      label: '喜爱 ${widget.beanName}',
      hint: widget.isFavorite ? '已喜爱，点按取消' : '未标记喜爱，点按标记',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: Center(
          child: ScaleTransition(
            scale: _scale,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: Icon(
                widget.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey<bool>(widget.isFavorite),
                size: 18,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
