import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/result.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/bean.dart';
import '../../data/models/bean_detail.dart';
import '../../state/providers.dart';
import '../forms/form_controllers.dart';
import '../sheets/simple_sheets.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_scaffold.dart';

class PlanFormPage extends ConsumerStatefulWidget {
  const PlanFormPage({super.key, required this.beanId, this.planId});
  final String beanId;
  final String? planId;

  @override
  ConsumerState<PlanFormPage> createState() => _PlanFormPageState();
}

class _PlanFormPageState extends ConsumerState<PlanFormPage> {
  late final PlanFormController _controller;
  Bean? _bean;
  final _anchors = <String, GlobalKey>{
    FieldKeys.name: GlobalKey(),
    FieldKeys.filter: GlobalKey(),
    FieldKeys.grind: GlobalKey(),
    FieldKeys.dose: GlobalKey(),
    FieldKeys.water: GlobalKey(),
    FieldKeys.temp: GlobalKey(),
    FieldKeys.steps: GlobalKey(),
    FieldKeys.notes: GlobalKey(),
  };
  static const _scrollOrder = [
    FieldKeys.name,
    FieldKeys.filter,
    FieldKeys.grind,
    FieldKeys.dose,
    FieldKeys.water,
    FieldKeys.temp,
    FieldKeys.steps,
    FieldKeys.notes,
  ];
  bool _loading = true;
  bool _notFound = false;
  bool _saving = false;
  bool _dialogShowing = false;
  Map<String, String> _errors = {};

  bool get _isEdit => widget.planId != null;

  @override
  void initState() {
    super.initState();
    _controller = PlanFormController();
    _load();
  }

  Future<void> _load() async {
    final bean = await ref.read(beanRepositoryProvider).findValidById(widget.beanId);
    PlanView? view;
    if (widget.planId != null) {
      view = await ref.read(planRepositoryProvider).getPlanView(widget.planId!);
    }
    if (!mounted) return;
    final invalid = bean == null ||
        (widget.planId != null &&
            (view == null || view.plan.deletedAt != null || view.plan.beanId != widget.beanId));
    if (invalid) {
      setState(() {
        _loading = false;
        _notFound = true;
      });
      return;
    }
    _bean = bean;
    if (view != null) _controller.loadFrom(view);
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleBack() async {
    if (_dialogShowing) return;
    if (!_controller.isDirty) {
      context.pop();
      return;
    }
    _dialogShowing = true;
    final discard = await showDiscardDialog(context);
    _dialogShowing = false;
    if (discard && mounted) context.pop();
  }

  void _scrollTo(String key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _anchors[key]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.2,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickFilter() async {
    final res = await showEquipmentPickSheet(
      context,
      type: EquipmentType.filter,
      selectedId: _controller.filterEquipmentId,
    );
    if (res == null || !mounted) return;
    final e = res.equipment;
    if (res.cleared || e == null) return;
    _controller.setFilter(id: e.id, name: e.name, type: e.filterType);
    if (_errors.containsKey(FieldKeys.filter)) {
      setState(() => _errors = {..._errors}..remove(FieldKeys.filter));
    }
  }

  Future<void> _pickGrinder() async {
    final res = await showEquipmentPickSheet(
      context,
      type: EquipmentType.grinder,
      selectedId: _controller.grinderEquipmentId,
    );
    if (res == null || !mounted) return;
    if (res.cleared) {
      _controller.setGrinder(id: null, name: null);
      return;
    }
    final e = res.equipment;
    if (e != null) {
      _controller.setGrinder(id: e.id, name: e.name);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final errors = _controller.validate();
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      final first = _scrollOrder.firstWhere(
        (k) => errors.containsKey(k),
        orElse: () => _scrollOrder.first,
      );
      _scrollTo(first);
      return;
    }
    setState(() {
      _saving = true;
      _errors = {};
    });
    try {
      await ref.read(planRepositoryProvider).savePlan(
            planId: widget.planId,
            beanId: widget.beanId,
            draft: _controller.toDraft(),
          );
      ref.read(dataVersionProvider.notifier).state++;
      if (!mounted) return;
      context.pop('方案已保存');
    } on ValidationException catch (e) {
      if (!mounted) return;
      if (e.message.contains('同名')) {
        setState(() {
          _saving = false;
          _errors = {..._errors, FieldKeys.name: e.message};
        });
        _scrollTo(FieldKeys.name);
      } else if (e.message.contains('滤杯')) {
        setState(() {
          _saving = false;
          _errors = {..._errors, FieldKeys.filter: e.message};
        });
        _scrollTo(FieldKeys.filter);
      } else {
        setState(() => _saving = false);
        AppSnack.show(context, e.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.show(context, '保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: _isEdit ? '编辑冲煮方案' : '新增冲煮方案',
      onBack: _handleBack,
      bottomBar: BottomActionButton(
        label: '保存方案',
        loading: _saving,
        onPressed: _save,
      ),
      body: _loading
          ? const ListSkeleton(count: 3)
          : _notFound || _bean == null
              ? EmptyState(
                  icon: Icons.local_cafe_outlined,
                  title: _isEdit ? '方案不存在' : '豆款不存在',
                  subtitle: _isEdit ? '这套方案可能已被删除' : '该豆款可能已被删除',
                  buttonLabel: '返回',
                  onButton: () => context.pop(),
                )
              : ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => _buildForm(context),
                ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final c = AppColors.of(context);
    final bean = _bean!;
    final tabular = const [FontFeature.tabularFigures()];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              '${bean.name} · ${bean.roaster}',
              style: TextStyle(fontSize: 13, color: c.muted),
            ),
          ),
          const GroupTitle('方案基本信息'),
          KeyedSubtree(
            key: _anchors[FieldKeys.name],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel('方案名', required: true),
                AppInput(
                  controller: _controller.name,
                  hint: '例如 日常手冲',
                  maxLength: Limits.planName,
                ),
                FormErrorText(_errors['name']),
                const SizedBox(height: 14),
              ],
            ),
          ),
          KeyedSubtree(
            key: _anchors[FieldKeys.filter],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel('滤杯', required: true),
                PickerField(
                  value: _controller.filterName,
                  placeholder: '请选择滤杯',
                  errorText: _errors['filter'],
                  leadingIcon: Icons.local_cafe_outlined,
                  onTap: _pickFilter,
                ),
                if (_controller.filterName != null && _controller.filterName!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '滤杯类型：${_controller.filterType?.label ?? '其他'}',
                      style: TextStyle(fontSize: 12, color: c.muted),
                    ),
                  ),
                const SizedBox(height: 14),
              ],
            ),
          ),
          const FieldLabel('磨豆机'),
          PickerField(
            value: _controller.grinderName,
            placeholder: '未选择',
            leadingIcon: Icons.settings_suggest_outlined,
            onTap: _pickGrinder,
          ),
          const SizedBox(height: 14),
          KeyedSubtree(
            key: _anchors[FieldKeys.grind],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel('研磨度', required: true),
                AppInput(
                  controller: _controller.grind,
                  hint: '例如 22 格 / 中细',
                  maxLength: Limits.grindSetting,
                ),
                HelperText(
                  _controller.grinderName != null && _controller.grinderName!.isNotEmpty
                      ? '按所选磨豆机的刻度填写，例如 C40 22 格、泰摩 1.8'
                      : '按你的磨豆机刻度填写，例如 C40 22 格、泰摩 1.8',
                ),
                FormErrorText(_errors['grind']),
                const SizedBox(height: 6),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const GroupTitle('冲煮参数'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: KeyedSubtree(
                  key: _anchors[FieldKeys.dose],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FieldLabel('粉量（g）'),
                      AppInput(
                        controller: _controller.dose,
                        hint: '例如 15',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                        suffixText: 'g',
                        onChanged: (_) {},
                      ),
                      FormErrorText(_errors['dose']),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: KeyedSubtree(
                  key: _anchors[FieldKeys.water],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FieldLabel('水量（ml）'),
                      AppInput(
                        controller: _controller.water,
                        hint: '例如 240',
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        suffixText: 'ml',
                        onChanged: (_) {},
                      ),
                      FormErrorText(_errors['water']),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const FieldLabel('粉水比'),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: c.chip,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _controller.ratioText,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: c.brand,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
                Text(
                  '根据粉量与水量自动计算',
                  style: TextStyle(fontSize: 11, color: c.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          KeyedSubtree(
            key: _anchors[FieldKeys.temp],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel('水温（℃）'),
                AppInput(
                  controller: _controller.temp,
                  hint: '例如 92',
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  suffixText: '℃',
                  onChanged: (_) {},
                ),
                FormErrorText(_errors['temp']),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const GroupTitle('记录'),
          KeyedSubtree(
            key: _anchors[FieldKeys.steps],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel('步骤要点'),
                AppInput(
                  controller: _controller.steps,
                  hint: '例如 闷蒸 30g / 30s，两段注水至 240g。',
                  maxLines: 4,
                  minLines: 3,
                  maxLength: Limits.planText,
                ),
                FormErrorText(_errors['steps']),
                const SizedBox(height: 14),
              ],
            ),
          ),
          KeyedSubtree(
            key: _anchors[FieldKeys.notes],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FieldLabel('风味与调整备注'),
                AppInput(
                  controller: _controller.notes,
                  hint: '这一套的入口感受、下次想调整的地方（选填）',
                  maxLines: 4,
                  minLines: 3,
                  maxLength: Limits.planText,
                ),
                FormErrorText(_errors['notes']),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
