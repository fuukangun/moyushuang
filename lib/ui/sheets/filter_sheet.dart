import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/bag_repository.dart';
import '../../state/warehouse_controller.dart';
import '../widgets/common.dart';

class FilterSelection {
  const FilterSelection({
    required this.processes,
    required this.roastLevels,
    required this.repurchases,
    required this.origins,
    required this.roasters,
  });

  final Set<String> processes;
  final Set<String> roastLevels;
  final Set<String> repurchases;
  final Set<String> origins;
  final Set<String> roasters;
}

Future<FilterSelection?> showFilterSheet(
  BuildContext context, {
  required FilterOptions options,
  required WarehouseFilter current,
  required Future<int> Function(FilterSelection selection) countResults,
}) {
  dismissKeyboard();
  return showModalBottomSheet<FilterSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // 挂到根导航，保证遮罩盖住 Shell 的底部导航与右下角 + 按钮。
    useRootNavigator: true,
    builder: (ctx) => _FilterSheet(
      options: options,
      current: current,
      countResults: countResults,
    ),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.options,
    required this.current,
    required this.countResults,
  });

  final FilterOptions options;
  final WarehouseFilter current;
  final Future<int> Function(FilterSelection selection) countResults;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late Set<String> _processes;
  late Set<String> _roastLevels;
  late Set<String> _repurchases;
  late Set<String> _origins;
  late Set<String> _roasters;
  int? _count;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _processes = {...widget.current.processes};
    _roastLevels = {...widget.current.roastLevels};
    _repurchases = {...widget.current.repurchases};
    _origins = {...widget.current.origins};
    _roasters = {...widget.current.roasters};
    _refreshCount();
  }

  FilterSelection get _selection => FilterSelection(
        processes: _processes,
        roastLevels: _roastLevels,
        repurchases: _repurchases,
        origins: _origins,
        roasters: _roasters,
      );

  Future<void> _refreshCount() async {
    final seq = ++_requestSeq;
    final result = await widget.countResults(_selection);
    if (!mounted || seq != _requestSeq) return;
    setState(() => _count = result);
  }

  void _toggle(Set<String> target, String value) {
    setState(() {
      if (target.contains(value)) {
        target.remove(value);
      } else {
        target.add(value);
      }
      _count = null;
    });
    _refreshCount();
  }

  void _reset() {
    setState(() {
      _processes = {};
      _roastLevels = {};
      _repurchases = {};
      _origins = {};
      _roasters = {};
      _count = null;
    });
    _refreshCount();
  }

  Future<void> _pickValues({
    required String title,
    required List<String> values,
    required Set<String> target,
  }) async {
    if (values.isEmpty) return;
    dismissKeyboard();
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (ctx) => _OptionPickerSheet(
        title: title,
        values: values,
        selected: target,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      target
        ..clear()
        ..addAll(result);
      _count = null;
    });
    _refreshCount();
  }

  String _summary(Set<String> selected) {
    if (selected.isEmpty) return '全部';
    if (selected.length == 1) return selected.first;
    return '已选 ${selected.length} 项：${selected.join('、')}';
  }

  Widget _chips(List<String> labels, Set<String> selected) {
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final label in labels)
          _SmallChip(
            label: label,
            selected: selected.contains(label),
            onTap: () => _toggle(selected, label),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final media = MediaQuery.of(context);
    final maxHeight = (media.size.height - media.viewInsets.bottom) * 0.86;
    final originValues = widget.options.origins.map((e) => e.value).toList();
    final roasterValues = widget.options.roasters.map((e) => e.value).toList();
    final roastCodes = RoastLevel.values.map((e) => e.code).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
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
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '筛选',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: c.ink),
                      ),
                    ),
                    Text(
                      '组内多选取并集，组间取交集',
                      style: TextStyle(fontSize: 11.5, color: c.muted),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionLabel(text: '处理法', selectedCount: _processes.length),
                      const SizedBox(height: 8),
                      _chips(processOptions, _processes),
                      const SizedBox(height: 16),
                      _SectionLabel(text: '烘焙程度', selectedCount: _roastLevels.length),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          for (final code in roastCodes)
                            _SmallChip(
                              label: RoastLevel.labelOf(code),
                              selected: _roastLevels.contains(code),
                              onTap: () => _toggle(_roastLevels, code),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _SectionLabel(text: '是否回购', selectedCount: _repurchases.length),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          for (final value in RepurchaseFilterOption.values)
                            _SmallChip(
                              label: RepurchaseFilterOption.labelOf(value),
                              selected: _repurchases.contains(value),
                              onTap: () => _toggle(_repurchases, value),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _SectionLabel(text: '产地/产区', selectedCount: _origins.length),
                      const SizedBox(height: 8),
                      _DropdownField(
                        text: _summary(_origins),
                        hasValue: _origins.isNotEmpty,
                        onTap: () => _pickValues(
                          title: '选择产地/产区',
                          values: originValues,
                          target: _origins,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _SectionLabel(text: '烘焙商', selectedCount: _roasters.length),
                      const SizedBox(height: 8),
                      _DropdownField(
                        text: _summary(_roasters),
                        hasValue: _roasters.isNotEmpty,
                        onTap: () => _pickValues(
                          title: '选择烘焙商',
                          values: roasterValues,
                          target: _roasters,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                  color: c.card,
                  border: Border(top: BorderSide(color: c.line, width: 1)),
                ),
                child: Row(
                  children: [
                    TextButton(onPressed: _reset, child: const Text('重置')),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FilledButton(
                        onPressed: _count == null
                            ? null
                            : () => Navigator.of(context).pop(_selection),
                        child: Text(
                          _count == null ? '统计结果中…' : '查看 ${_count!} 条结果',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 筛选分组标题（参考 tilanqiao 明细筛选：小号弱化文字）。
class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text, this.selectedCount = 0});

  final String text;
  final int selectedCount;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      children: [
        Text(text, style: TextStyle(fontSize: 12, color: c.muted)),
        if (selectedCount > 0) ...[
          const SizedBox(width: 6),
          Text(
            '已选 $selectedCount',
            style: TextStyle(fontSize: 11, color: c.brand, fontWeight: FontWeight.w500),
          ),
        ],
      ],
    );
  }
}

/// 小标签筛选按钮（参考 tilanqiao 明细筛选的紧凑 Chip）。
class _SmallChip extends StatelessWidget {
  const _SmallChip({required this.label, required this.selected, required this.onTap});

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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? c.chip : c.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? c.brand.withValues(alpha: 0.5) : c.line,
              width: 0.5,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: selected ? c.brand : c.muted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }
}

/// 下拉选择框外观：展示当前选择，点击打开选择面板。
class _DropdownField extends StatelessWidget {
  const _DropdownField({required this.text, required this.hasValue, required this.onTap});

  final String text;
  final bool hasValue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: c.field,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: c.line, width: 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: hasValue ? c.ink : c.muted,
                  ),
                ),
              ),
              Icon(Icons.arrow_drop_down_rounded, size: 22, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// 产地/烘焙商多选面板（由下拉框唤起，选项多时支持搜索）。
class _OptionPickerSheet extends StatefulWidget {
  const _OptionPickerSheet({
    required this.title,
    required this.values,
    required this.selected,
  });

  final String title;
  final List<String> values;
  final Set<String> selected;

  @override
  State<_OptionPickerSheet> createState() => _OptionPickerSheetState();
}

class _OptionPickerSheetState extends State<_OptionPickerSheet> {
  late final Set<String> _selected = {...widget.selected};
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> get _filtered {
    if (_query.isEmpty) return widget.values;
    return widget.values.where((v) => v.toLowerCase().contains(_query)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final media = MediaQuery.of(context);
    final maxHeight = (media.size.height - media.viewInsets.bottom) * 0.82;
    final values = _filtered;
    final showSearch = widget.values.length > 8;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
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
                        widget.title,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: c.ink),
                      ),
                    ),
                    if (_selected.isNotEmpty)
                      Text(
                        '已选 ${_selected.length} 项',
                        style: TextStyle(fontSize: 11.5, color: c.brand, fontWeight: FontWeight.w500),
                      ),
                  ],
                ),
              ),
              if (showSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                    onTapOutside: (_) => dismissKeyboard(),
                    textInputAction: TextInputAction.search,
                    style: Theme.of(context).textTheme.bodyMedium,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: '搜索${widget.title.replaceFirst('选择', '')}',
                      prefixIcon: Icon(Icons.search_rounded, size: 19, color: c.muted),
                      prefixIconConstraints: const BoxConstraints(minWidth: 36),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清除搜索',
                              icon: Icon(Icons.close_rounded, size: 17, color: c.muted),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                      suffixIconConstraints: const BoxConstraints(minWidth: 38),
                    ),
                  ),
                ),
              Flexible(
                child: values.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          '没有匹配的选项',
                          style: TextStyle(fontSize: 12.5, color: c.muted),
                        ),
                      )
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 48 * 5),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemExtent: 48,
                          padding: EdgeInsets.zero,
                          itemCount: values.length,
                          itemBuilder: (_, i) {
                            final v = values[i];
                            final selected = _selected.contains(v);
                            return SheetOptionRow(
                              label: v,
                              selected: selected,
                              onTap: () {
                                setState(() {
                                  if (selected) {
                                    _selected.remove(v);
                                  } else {
                                    _selected.add(v);
                                  }
                                });
                              },
                            );
                          },
                        ),
                      ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                  color: c.card,
                  border: Border(top: BorderSide(color: c.line, width: 1)),
                ),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () => setState(() => _selected.clear()),
                      child: const Text('清空'),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).pop(_selected),
                        child: Text(
                          _selected.isEmpty ? '确定' : '确定（${_selected.length}）',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
