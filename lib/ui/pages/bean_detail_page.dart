import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/derived.dart';
import '../../core/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/bag.dart';
import '../../data/models/bean.dart';
import '../../data/models/bean_detail.dart';
import '../../state/providers.dart';
import '../sheets/simple_sheets.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';

class BeanDetailPage extends ConsumerStatefulWidget {
  const BeanDetailPage({super.key, required this.beanId, this.highlightBagId});

  final String beanId;
  final String? highlightBagId;

  @override
  ConsumerState<BeanDetailPage> createState() => _BeanDetailPageState();
}

class _BeanDetailPageState extends ConsumerState<BeanDetailPage> {
  final _scrollController = ScrollController();
  final Map<String, GlobalKey> _bagKeys = {};
  bool _highlightHandled = false;

  // 本次停留详情页期间被手动收起的方案 id：列表刷新 / 重排 / 新增方案时保持，
  // 离开详情页后随页面 State 释放，重新进入恢复全部默认展开。
  final Set<String> _collapsedPlanIds = {};

  void _togglePlan(String planId) {
    setState(() {
      if (!_collapsedPlanIds.remove(planId)) {
        _collapsedPlanIds.add(planId);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleHighlight(BeanDetail detail) {
    final id = widget.highlightBagId;
    if (_highlightHandled || id == null) return;
    if (!detail.bags.any((b) => b.id == id)) return;
    _highlightHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      final ctx = _bagKeys[id]?.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.15,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _editBean() async {
    final msg = await context.push<String>('/bean/${widget.beanId}/edit');
    if (msg != null && mounted) AppSnack.show(context, msg);
  }

  Future<void> _addPlan() async {
    final msg = await context.push<String>('/bean/${widget.beanId}/plans/new');
    if (msg != null && mounted) AppSnack.show(context, msg);
  }

  Future<void> _addBag() async {
    final msg = await context.push<String>(
      '/purchase/new?mode=existing&beanId=${widget.beanId}',
    );
    if (msg != null && mounted) AppSnack.show(context, msg);
  }

  Future<void> _deleteBean(BeanDetail detail) async {
    final ok = await showConfirmDialog(
      context,
      title: '删除这个豆款？',
      message:
          '将同时删除「${detail.bean.name}」下的 ${detail.bagCount} 袋购买记录与 ${detail.planCount} 套冲煮方案；删除后不会出现在豆仓、搜索与统计中。',
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(beanRepositoryProvider).deleteBean(widget.beanId);
      ref.read(dataVersionProvider.notifier).state++;
      if (!mounted) return;
      context.pop('豆款已删除');
    } catch (_) {
      if (mounted) AppSnack.show(context, '操作失败，请重试');
    }
  }

  Future<void> _setCurrent(PlanView view) async {
    try {
      await ref.read(planRepositoryProvider).setCurrent(view.plan.id);
      ref.read(dataVersionProvider.notifier).state++;
      if (mounted) AppSnack.show(context, '已设为当前常用');
    } catch (_) {
      if (mounted) AppSnack.show(context, '操作失败，请重试');
    }
  }

  Future<void> _editPlan(PlanView view) async {
    final msg = await context.push<String>(
      '/bean/${widget.beanId}/plans/${view.plan.id}/edit',
    );
    if (msg != null && mounted) AppSnack.show(context, msg);
  }

  Future<void> _deletePlan(PlanView view, BeanDetail detail) async {
    final plan = view.plan;
    var message = '「${plan.name}」删除后无法在本机恢复。';
    if (plan.isCurrent && detail.plans.length > 1) {
      message += '删除后会自动将最近调整的另一套方案设为当前常用。';
    }
    final ok = await showConfirmDialog(
      context,
      title: '删除这套方案？',
      message: message,
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(planRepositoryProvider).deletePlan(plan.id);
      ref.read(dataVersionProvider.notifier).state++;
      if (mounted) AppSnack.show(context, '方案已删除');
    } catch (_) {
      if (mounted) AppSnack.show(context, '操作失败，请重试');
    }
  }

  Future<void> _changeStatus(Bag bag) async {
    final res = await showStatusSheet(context, current: bag.status);
    if (res == null || res == bag.status || !mounted) return;
    try {
      await ref.read(bagRepositoryProvider).updateStatus(bag.id, res);
      ref.read(dataVersionProvider.notifier).state++;
      if (mounted) AppSnack.show(context, '状态已更新为${res.label}');
    } catch (_) {
      if (mounted) AppSnack.show(context, '操作失败，请重试');
    }
  }

  Future<void> _editBag(Bag bag) async {
    final msg = await context.push<String>('/purchase/${bag.id}/edit');
    if (msg != null && mounted) AppSnack.show(context, msg);
  }

  Future<void> _deleteBag(Bag bag, BeanDetail detail) async {
    final isLast = detail.bags.length == 1;
    final message = isLast
        ? '这是豆款「${detail.bean.name}」的最后一袋，删除后将同时删除该豆款及其 ${detail.planCount} 套冲煮方案，且无法在本机恢复。'
        : '删除后该袋不再出现在豆仓、搜索与统计中；豆款「${detail.bean.name}」及其冲煮方案保留。';
    final ok = await showConfirmDialog(
      context,
      title: '删除这袋豆子？',
      message: message,
    );
    if (ok != true || !mounted) return;
    try {
      final res = await ref.read(bagRepositoryProvider).deleteBag(bag.id);
      ref.read(dataVersionProvider.notifier).state++;
      if (!mounted) return;
      if (res.beanDeleted) {
        context.pop('购买袋与豆款已删除');
      } else {
        AppSnack.show(context, '购买袋已删除');
      }
    } catch (_) {
      if (mounted) AppSnack.show(context, '操作失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final async = ref.watch(beanDetailProvider(widget.beanId));
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        title: const Text('豆款详情'),
        actions: [
          PopupMenuButton<String>(
            tooltip: '更多操作',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (value) {
              if (value == 'delete') {
                final detail = async.valueOrNull;
                if (detail != null) _deleteBean(detail);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                value: 'delete',
                child: Text('删除豆款', style: TextStyle(color: c.danger)),
              ),
            ],
          ),
        ],
      ),
      body: async.when(
        // 页面内刷新（dataVersion 自增 / 编辑返回）期间保留已渲染列表，不闪加载骨架。
        skipLoadingOnReload: true,
        loading: () => const ListSkeleton(count: 3),
        error: (_, __) => ErrorRetry(
          onRetry: () => ref.invalidate(beanDetailProvider(widget.beanId)),
        ),
        data: (detail) {
          if (detail == null) {
            return EmptyState(
              icon: Icons.coffee_outlined,
              title: '豆款不存在',
              subtitle: '该豆款可能已被删除',
              buttonLabel: '返回豆仓',
              onButton: () => context.go('/warehouse'),
            );
          }
          _scheduleHighlight(detail);
          return _buildContent(context, detail);
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, BeanDetail detail) {
    final c = AppColors.of(context);
    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 28),
      children: [
        _buildTop(context, detail),
        _buildKpis(context, detail),
        const SizedBox(height: 8),
        _ProfileCard(bean: detail.bean),
        _SectionHead(
          title: '冲煮方案',
          actionLabel: '添加方案',
          onAction: _addPlan,
        ),
        _ScopeNote(
          text: '以下方案适用于「${detail.bean.name}」的所有购买袋，修改后各袋同步生效。',
        ),
        if (detail.plans.isEmpty)
          _PlanEmpty(onAdd: _addPlan)
        else
          for (var i = 0; i < detail.plans.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == detail.plans.length - 1 ? 0 : 8),
              child: _PlanCard(
                key: ValueKey('plan_${detail.plans[i].plan.id}'),
                view: detail.plans[i],
                expanded: !_collapsedPlanIds.contains(detail.plans[i].plan.id),
                onToggle: () => _togglePlan(detail.plans[i].plan.id),
                onSetCurrent: () => _setCurrent(detail.plans[i]),
                onEdit: () => _editPlan(detail.plans[i]),
                onDelete: () => _deletePlan(detail.plans[i], detail),
              ),
            ),
        _SectionHead(
          title: '购买记录',
          actionLabel: '添加一袋',
          onAction: _addBag,
        ),
        for (final bag in detail.bags)
          Padding(
            key: _bagKeys.putIfAbsent(bag.id, () => GlobalKey()),
            padding: const EdgeInsets.only(bottom: 8),
            child: _PurchaseBagCard(
              bag: bag,
              highlighted: widget.highlightBagId == bag.id,
              onTapStatus: () => _changeStatus(bag),
              onEdit: () => _editBag(bag),
              onDelete: () => _deleteBag(bag, detail),
            ),
          ),
        if (detail.bags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Center(
              child: Text(
                '— 已显示全部购买记录 —',
                style: TextStyle(
                  fontSize: 11.5,
                  color: c.muted,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTop(BuildContext context, BeanDetail detail) {
    final c = AppColors.of(context);
    final bean = detail.bean;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bean.name,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                    color: c.ink,
                    height: 1.25,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${bean.roaster} · ${bean.variety}',
                  style: TextStyle(fontSize: 13, color: c.muted, height: 1.45),
                ),
                const SizedBox(height: 1),
                Text(
                  '共 ${detail.bagCount} 袋 · 累计花费 ${formatMoney(detail.totalSpentCents)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: c.muted,
                    height: 1.45,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: _EditPill(onTap: _editBean),
          ),
        ],
      ),
    );
  }

  Widget _buildKpis(BuildContext context, BeanDetail detail) {
    final c = AppColors.of(context);
    final avgText = detail.averagePricePerGramText;
    final hasAvgPerGram = avgText.endsWith('/g');
    final priceText = detail.latestPricePerGramText;
    final hasPerGram = priceText.endsWith('/g');
    Widget kpiRow(List<Widget> cells) {
      final children = <Widget>[];
      for (var i = 0; i < cells.length; i++) {
        if (i != 0) {
          children.add(VerticalDivider(width: 1, thickness: 1, color: c.line));
        }
        children.add(Expanded(child: cells[i]));
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          kpiRow([
            _KpiCell(
              label: '累计购买',
              value: '${detail.bagCount}',
              unit: '袋',
            ),
            _KpiCell(
              label: '累计花费',
              value: formatMoney(detail.totalSpentCents),
            ),
          ]),
          Divider(height: 1, thickness: 1, color: c.line),
          kpiRow([
            _KpiCell(
              label: '累计克价',
              value: hasAvgPerGram ? avgText.substring(0, avgText.length - 2) : avgText,
              unit: hasAvgPerGram ? '/g' : null,
            ),
            _KpiCell(
              label: '最近一袋克价',
              value: hasPerGram ? priceText.substring(0, priceText.length - 2) : priceText,
              unit: hasPerGram ? '/g' : null,
            ),
          ]),
        ],
      ),
    );
  }
}

/// 顶部「编辑豆款」胶囊按钮。
class _EditPill extends StatelessWidget {
  const _EditPill({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.line, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_outlined, size: 14, color: c.brand),
              const SizedBox(width: 4),
              Text(
                '编辑豆款',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: c.brand),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 关键数字卡中的一列。
class _KpiCell extends StatelessWidget {
  const _KpiCell({required this.label, required this.value, this.unit});
  final String label;
  final String value;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(11, 10, 8, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.4),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (unit != null)
                    TextSpan(
                      text: unit == '袋' ? ' $unit' : unit,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                        color: c.muted,
                      ),
                    ),
                ],
                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 区块标题 + 右侧文字链接（添加方案 / 添加一袋）。
class _SectionHead extends StatelessWidget {
  const _SectionHead({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                color: c.ink,
                letterSpacing: -0.1,
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 16, color: c.brand),
                    const SizedBox(width: 2),
                    Text(
                      actionLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.brand,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 方案作用域说明（左侧细竖线）。
class _ScopeNote extends StatelessWidget {
  const _ScopeNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.only(left: 9),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: c.chip, width: 2)),
        ),
        child: Text(
          text,
          style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.5),
        ),
      ),
    );
  }
}

/// 豆款档案卡：产地/产区、庄园/海拔/处理站 + 两列信息 + 风味描述。
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.bean});
  final Bean bean;

  static String? _filled(String? v) {
    final s = v?.trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final origin = _filled(bean.origin);
    final hasFlavor = bean.flavorNotes.trim().isNotEmpty;
    final extra = <(String, String)>[
      if (_filled(bean.estate) case final estate?) ('庄园', estate),
      if (_filled(bean.altitude) case final altitude?) ('海拔', altitude),
      if (_filled(bean.station) case final station?) ('处理站', station),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (origin != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('产地/产区', style: TextStyle(fontSize: 11.5, color: c.muted)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    origin,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: c.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
          ],
          for (var i = 0; i < extra.length; i += 2) ...[
            if (i + 1 < extra.length)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _ProfileCell(label: extra[i].$1, value: extra[i].$2)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ProfileCell(label: extra[i + 1].$1, value: extra[i + 1].$2),
                  ),
                ],
              )
            else
              _ProfileCell(label: extra[i].$1, value: extra[i].$2),
            const SizedBox(height: 7),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _ProfileCell(label: '豆种', value: bean.variety)),
              const SizedBox(width: 10),
              Expanded(child: _ProfileCell(label: '处理法', value: bean.process)),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _ProfileCell(label: '烘焙程度', value: bean.roastLevel.label),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: bean.repurchase == null
                    ? const SizedBox.shrink()
                    : _ProfileCell(
                        label: '是否回购',
                        value: bean.repurchase!.label,
                        highlight: true,
                      ),
              ),
            ],
          ),
          if (hasFlavor) ...[
            Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.line, width: 1)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('风味描述', style: TextStyle(fontSize: 11.5, color: c.muted)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      bean.flavorNotes,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        height: 1.45,
                      ),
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

class _ProfileCell extends StatelessWidget {
  const _ProfileCell({required this.label, required this.value, this.highlight = false});
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(label, style: TextStyle(fontSize: 11.5, color: c.muted)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: highlight ? c.brand : c.ink,
            ),
          ),
        ),
      ],
    );
  }
}

/// 冲煮方案空状态（虚线描边卡片）。
class _PlanEmpty extends StatelessWidget {
  const _PlanEmpty({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return CustomPaint(
      foregroundPainter: _DashedRRectPainter(color: c.line, radius: 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 15),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c.chip, shape: BoxShape.circle),
              child: Icon(Icons.local_cafe_outlined, size: 22, color: c.brand),
            ),
            const SizedBox(height: 8),
            Text(
              '还没有冲煮方案',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.ink),
            ),
            const SizedBox(height: 4),
            Text(
              '记录第一套手冲参数，下次照着冲',
              style: TextStyle(fontSize: 12.5, color: c.muted),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
              child: const Text('添加方案'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 方案卡：名称/当前常用/菜单、滤杯、研磨度、参数与步骤要点。
///
/// 展开状态由详情页统一持有（按方案 id 记入收起集合）：列表刷新、重排或新增方案时
/// 已手动收起的卡片保持不变；离开详情页后随页面 State 释放，重新进入恢复全部展开。
class _PlanCard extends StatelessWidget {
  const _PlanCard({
    super.key,
    required this.view,
    required this.expanded,
    required this.onToggle,
    required this.onSetCurrent,
    required this.onEdit,
    required this.onDelete,
  });

  final PlanView view;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onSetCurrent;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final plan = view.plan;
    final hasSteps = plan.steps != null && plan.steps!.trim().isNotEmpty;
    final hasNotes = plan.notes != null && plan.notes!.trim().isNotEmpty;
    final hasContent = hasSteps || hasNotes;
    final params = <(String, String, String?)>[
      (
        '粉量',
        plan.doseTenths == null ? '—' : doseTenthsLabel(plan.doseTenths),
        plan.doseTenths == null ? null : 'g',
      ),
      (
        '水量',
        plan.waterMl == null ? '—' : '${plan.waterMl}',
        plan.waterMl == null ? null : 'ml',
      ),
      ('粉水比', plan.ratioText ?? '—', null),
      (
        '水温',
        plan.waterTempC == null ? '—' : '${plan.waterTempC}',
        plan.waterTempC == null ? null : '℃',
      ),
    ];
    final grinder = view.grinderName?.trim();
    final semanticsLabel = hasContent
        ? '方案 ${plan.name}，${expanded ? '已展开' : '已收起'}'
        : '方案 ${plan.name}';
    final card = Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: plan.isCurrent ? c.brand : c.line, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: hasContent ? onToggle : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 6, 4, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        plan.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w500,
                          color: c.ink,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                    if (plan.isCurrent) ...[
                      const SizedBox(width: 6),
                      const _CurrentTag(),
                    ],
                    PopupMenuButton<String>(
                      tooltip: '方案操作',
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      icon: Icon(Icons.more_horiz_rounded, color: c.muted),
                      style: IconButton.styleFrom(
                        minimumSize: const Size(34, 34),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onSelected: (value) {
                        if (value == 'current') {
                          onSetCurrent();
                        } else if (value == 'edit') {
                          onEdit();
                        } else if (value == 'delete') {
                          onDelete();
                        }
                      },
                      itemBuilder: (_) => [
                        if (!plan.isCurrent)
                          const PopupMenuItem<String>(value: 'current', child: Text('设为当前常用')),
                        const PopupMenuItem<String>(value: 'edit', child: Text('编辑')),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Text('删除', style: TextStyle(color: c.danger)),
                        ),
                      ],
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.local_cafe_outlined, size: 14, color: c.brand),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              view.filterLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: c.muted),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                if (grinder != null && grinder.isNotEmpty) ...[
                                  Flexible(
                                    child: Text(
                                      grinder,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12, color: c.muted),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  plan.grindSetting,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w500,
                                    color: c.brand,
                                    letterSpacing: -0.1,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('研磨度', style: TextStyle(fontSize: 11.5, color: c.muted)),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final p in params)
                            _ParamChip(label: p.$1, value: p.$2, unit: p.$3),
                        ],
                      ),
                      if (hasContent) ...[
                        if (expanded) ...[
                          if (hasSteps)
                            _PlanNote(label: '步骤要点', text: plan.steps!, maxLines: null),
                          if (hasNotes)
                            _PlanNote(label: '风味与调整备注', text: plan.notes!, maxLines: null),
                        ] else if (hasSteps)
                          _PlanNote(label: '步骤要点', text: plan.steps!, maxLines: 1)
                        else
                          _PlanNote(label: '风味与调整备注', text: plan.notes!, maxLines: 1),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: hasContent,
      expanded: hasContent ? expanded : null,
      label: semanticsLabel,
      child: card,
    );
  }
}

/// 「当前常用」标签（带小圆点）。
class _CurrentTag extends StatelessWidget {
  const _CurrentTag();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: c.brand, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 4,
            height: 4,
            decoration: BoxDecoration(color: c.onBrand, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            '当前常用',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: c.onBrand,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// 方案卡中的参数小标签（浅底描边）。
class _ParamChip extends StatelessWidget {
  const _ParamChip({required this.label, required this.value, this.unit});
  final String label;
  final String value;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: c.muted, height: 1.2)),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: c.ink,
              height: 1.2,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (unit != null)
            Padding(
              padding: const EdgeInsets.only(left: 1),
              child: Text(
                unit!,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: c.muted,
                  height: 1.2,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 方案卡底部虚线分隔的说明行（步骤要点 / 风味与调整备注）。
class _PlanNote extends StatelessWidget {
  const _PlanNote({required this.label, required this.text, this.maxLines});
  final String label;
  final String text;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DashedLine(color: c.line),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: c.ink,
                  height: 1.45,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  text,
                  maxLines: maxLines,
                  overflow: maxLines == null ? null : TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.45),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 购买记录卡片。
class _PurchaseBagCard extends StatefulWidget {
  const _PurchaseBagCard({
    required this.bag,
    required this.highlighted,
    required this.onTapStatus,
    required this.onEdit,
    required this.onDelete,
  });

  final Bag bag;
  final bool highlighted;
  final VoidCallback onTapStatus;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_PurchaseBagCard> createState() => _PurchaseBagCardState();
}

class _PurchaseBagCardState extends State<_PurchaseBagCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bag = widget.bag;
    final tabular = const [FontFeature.tabularFigures()];
    final info = <String>[
      if (bag.purchaseDate != null) '购买 ${bag.purchaseDate}',
      if (bag.purchaseChannel != null && bag.purchaseChannel!.isNotEmpty) bag.purchaseChannel!,
      if (bag.openedDate != null) '开袋 ${bag.openedDate}',
    ];
    final notes = bag.notes;
    final hasNotes = notes != null && notes.trim().isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: widget.highlighted ? c.brand : c.line, width: 1),
        boxShadow: widget.highlighted
            ? [BoxShadow(color: c.brand, spreadRadius: 1.5, blurRadius: 0)]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: hasNotes ? () => setState(() => _expanded = !_expanded) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 6, 4, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '烘焙 ${bag.roastDate}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: c.ink,
                          letterSpacing: -0.1,
                          fontFeatures: tabular,
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: widget.onTapStatus,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                          child: StatusTag(
                            label: bag.status.label,
                            statusCode: bag.status.code,
                          ),
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: '购买袋操作',
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      icon: Icon(Icons.more_horiz_rounded, color: c.muted),
                      style: IconButton.styleFrom(
                        minimumSize: const Size(34, 34),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onSelected: (value) {
                        if (value == 'edit') {
                          widget.onEdit();
                        } else if (value == 'delete') {
                          widget.onDelete();
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem<String>(value: 'edit', child: Text('编辑购买袋')),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Text('删除购买袋', style: TextStyle(color: c.danger)),
                        ),
                      ],
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '规格 ${bag.weightGrams}g · 价格 ${formatMoney(bag.priceCents)} · 克价 ${bag.pricePerGramText}',
                        style: TextStyle(
                          fontSize: 13,
                          color: c.ink,
                          fontFeatures: tabular,
                          height: 1.5,
                        ),
                      ),
                      if (info.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          info.join(' · '),
                          style: TextStyle(
                            fontSize: 12,
                            color: c.muted,
                            fontFeatures: tabular,
                            height: 1.5,
                          ),
                        ),
                      ],
                      if (hasNotes) ...[
                        const SizedBox(height: 7),
                        _DashedLine(color: c.line),
                        const SizedBox(height: 7),
                        Text(
                          notes,
                          maxLines: _expanded ? null : 2,
                          overflow: _expanded ? null : TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.muted, height: 1.55),
                        ),
                      ],
                    ],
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

/// 1px 横向虚线分隔线。
class _DashedLine extends StatelessWidget {
  const _DashedLine({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 1,
      child: CustomPaint(painter: _DashedLinePainter(color: color)),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 3.0;
    var x = 0.0;
    while (x < size.width) {
      final end = (x + dash).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, 0), Offset(end, 0), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) => oldDelegate.color != color;
}

/// 圆角虚线描边。
class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 3.0;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final end = (d + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
