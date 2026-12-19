import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/equipment.dart';
import '../../data/repositories/bean_repository.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';

/// 购买渠道弹层：返回 null 表示关闭未选；`(value: null)` 表示「不指定」。
Future<({String? value})?> showChannelSheet(BuildContext context, {String? current}) {
  dismissKeyboard();
  return showModalBottomSheet<({String? value})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => SheetShell(
      title: '选择购买渠道',
      child: SheetOptionList(
        children: [
          SheetOptionRow(
            label: '不指定',
            selected: current == null || current.isEmpty,
            onTap: () => Navigator.of(ctx).pop((value: null)),
          ),
          for (final ch in purchaseChannels)
            SheetOptionRow(
              label: ch,
              selected: current == ch,
              onTap: () => Navigator.of(ctx).pop((value: ch)),
            ),
        ],
      ),
    ),
  );
}

/// 单选选项弹层（处理法、烘焙程度等固定选项），最多显示 5 项，超出可滑动。
Future<String?> showSingleOptionSheet(
  BuildContext context, {
  required String title,
  required List<String> options,
  String? current,
}) {
  dismissKeyboard();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => SheetShell(
      title: title,
      child: SheetOptionList(
        children: [
          for (final option in options)
            SheetOptionRow(
              label: option,
              selected: option == current,
              onTap: () => Navigator.of(ctx).pop(option),
            ),
        ],
      ),
    ),
  );
}

/// 状态切换弹层。
Future<BagStatus?> showStatusSheet(BuildContext context, {required BagStatus current}) {
  dismissKeyboard();
  return showModalBottomSheet<BagStatus>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => SheetShell(
      title: '切换状态',
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in const [BagStatus.unopened, BagStatus.drinking, BagStatus.finished])
              SheetOptionRow(
                label: s.label,
                selected: current == s,
                onTap: () => Navigator.of(ctx).pop(s),
              ),
          ],
        ),
      ),
    ),
  );
}

/// 主题模式弹层。
Future<ThemeMode?> showThemeSheet(BuildContext context, {required ThemeMode current}) {
  dismissKeyboard();
  return showModalBottomSheet<ThemeMode>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => SheetShell(
      title: '主题模式',
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetOptionRow(
              label: '跟随系统',
              selected: current == ThemeMode.system,
              onTap: () => Navigator.of(ctx).pop(ThemeMode.system),
            ),
            SheetOptionRow(
              label: '浅色',
              selected: current == ThemeMode.light,
              onTap: () => Navigator.of(ctx).pop(ThemeMode.light),
            ),
            SheetOptionRow(
              label: '深色',
              selected: current == ThemeMode.dark,
              onTap: () => Navigator.of(ctx).pop(ThemeMode.dark),
            ),
          ],
        ),
      ),
    ),
  );
}

class EquipmentPickResult {
  const EquipmentPickResult({this.equipment, this.cleared = false});
  final Equipment? equipment;
  final bool cleared;
}

/// 装备选择弹层（滤杯 / 磨豆机），支持「＋ 添加」跳转 P15 并自动选中。
Future<EquipmentPickResult?> showEquipmentPickSheet(
  BuildContext context, {
  required EquipmentType type,
  String? selectedId,
}) {
  dismissKeyboard();
  return showModalBottomSheet<EquipmentPickResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => _EquipmentPickSheet(type: type, selectedId: selectedId),
  );
}

class _EquipmentPickSheet extends ConsumerWidget {
  const _EquipmentPickSheet({required this.type, this.selectedId});

  final EquipmentType type;
  final String? selectedId;

  Future<void> _addEquipment(BuildContext context) async {
    final created = await context.push<Equipment>(
      '/settings/equipment/new?type=${type.code}&from=p07',
    );
    if (created != null && context.mounted) {
      Navigator.of(context).pop(EquipmentPickResult(equipment: created));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final async = ref.watch(equipmentListProvider);
    final isFilter = type == EquipmentType.filter;
    final title = isFilter ? '选择滤杯' : '选择磨豆机';
    return SheetShell(
      title: title,
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
        error: (_, __) => Padding(
          padding: const EdgeInsets.all(20),
          child: ErrorRetry(
            onRetry: () => ref.invalidate(equipmentListProvider),
          ),
        ),
        data: (items) {
          final list = items.where((e) => e.equipment.type == type).toList();
          final addButton = Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _addEquipment(context),
                child: Text('＋ ${isFilter ? '添加滤杯' : '添加磨豆机'}'),
              ),
            ),
          );
          if (list.isEmpty) {
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isFilter)
                    SheetOptionRow(
                      label: '不指定',
                      selected: selectedId == null,
                      onTap: () => Navigator.of(context)
                          .pop(const EquipmentPickResult(cleared: true)),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
                    child: Column(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(color: c.chip, shape: BoxShape.circle),
                          child: Icon(
                            isFilter ? Icons.coffee_outlined : Icons.settings_suggest_outlined,
                            color: c.brand,
                            size: 28,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isFilter ? '还没有滤杯' : '还没有磨豆机',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '添加后新增方案时可直接选择',
                          style: TextStyle(fontSize: 12.5, color: c.muted),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: 170,
                          child: FilledButton(
                            onPressed: () => _addEquipment(context),
                            child: Text(isFilter ? '添加滤杯' : '添加磨豆机'),
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                  addButton,
                ],
              ),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SheetOptionList(
                itemHeight: 64,
                children: [
                  if (!isFilter)
                    SheetOptionRow(
                      label: '不指定',
                      selected: selectedId == null,
                      onTap: () => Navigator.of(context)
                          .pop(const EquipmentPickResult(cleared: true)),
                    ),
                  for (final item in list)
                    SheetOptionRow(
                      label: item.equipment.name,
                      subtitle: isFilter
                          ? FilterType.labelOf(item.equipment.filterType?.code)
                          : (item.usageCount > 0
                              ? '被 ${item.usageCount} 套方案使用'
                              : '暂未被方案使用'),
                      selected: selectedId == item.equipment.id,
                      onTap: () => Navigator.of(context)
                          .pop(EquipmentPickResult(equipment: item.equipment)),
                    ),
                ],
              ),
              addButton,
            ],
          );
        },
      ),
    );
  }
}

/// 豆款选择弹层（P04 已有豆款模式），可搜索。
Future<BeanPickItem?> showBeanPickSheet(BuildContext context, {String? selectedId}) {
  dismissKeyboard();
  return showModalBottomSheet<BeanPickItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => _BeanPickSheet(selectedId: selectedId),
  );
}

class _BeanPickSheet extends ConsumerStatefulWidget {
  const _BeanPickSheet({this.selectedId});
  final String? selectedId;

  @override
  ConsumerState<_BeanPickSheet> createState() => _BeanPickSheetState();
}

class _BeanPickSheetState extends ConsumerState<_BeanPickSheet> {
  final _searchController = TextEditingController();
  String _keyword = '';
  List<BeanPickItem>? _items;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final list = await ref
          .read(beanRepositoryProvider)
          .listValidWithCounts(keyword: _keyword);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final maxHeight = MediaQuery.of(context).size.height * 0.82;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(color: c.line, borderRadius: BorderRadius.circular(999)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '选择豆款',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: c.ink),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (v) {
                  _keyword = v;
                  _load();
                },
                onTapOutside: (_) => dismissKeyboard(),
                style: Theme.of(context).textTheme.bodyLarge,
                decoration: InputDecoration(
                  hintText: '搜索品名、烘焙商、豆种、产地、处理法、风味',
                  prefixIcon: Icon(Icons.search_rounded, size: 20, color: c.muted),
                  prefixIconConstraints: const BoxConstraints(minWidth: 38),
                ),
              ),
            ),
            Flexible(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
                    )
                  : _failed
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: ErrorRetry(onRetry: _load),
                        )
                      : (_items == null || _items!.isEmpty)
                          ? Padding(
                              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                              child: Column(
                                children: [
                                  Icon(Icons.search_off_rounded, size: 34, color: c.muted),
                                  const SizedBox(height: 8),
                                  Text(
                                    '没有找到匹配的豆款',
                                    style: TextStyle(fontSize: 14, color: c.muted),
                                  ),
                                ],
                              ),
                            )
                          : ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 64 * 5),
                              child: ListView.builder(
                                shrinkWrap: true,
                                itemExtent: 64,
                                padding: EdgeInsets.zero,
                                itemCount: _items!.length,
                                itemBuilder: (_, i) {
                                  final item = _items![i];
                                  return SheetOptionRow(
                                    label: item.bean.name,
                                    subtitle:
                                        '${item.bean.roaster} · ${item.bean.variety} · ${item.bagCount} 袋',
                                    selected: widget.selectedId == item.bean.id,
                                    onTap: () => Navigator.of(context).pop(item),
                                  );
                                },
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
