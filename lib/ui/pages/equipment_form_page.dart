import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/result.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/equipment.dart';
import '../../state/providers.dart';
import '../forms/form_controllers.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_scaffold.dart';

class EquipmentFormPage extends ConsumerStatefulWidget {
  const EquipmentFormPage({
    super.key,
    this.equipmentId,
    this.initialType,
    this.fromPlan = false,
  });

  final String? equipmentId;
  final EquipmentType? initialType;
  final bool fromPlan;

  @override
  ConsumerState<EquipmentFormPage> createState() => _EquipmentFormPageState();
}

class _EquipmentFormPageState extends ConsumerState<EquipmentFormPage> {
  late EquipmentFormController _controller;
  final _anchors = <String, GlobalKey>{
    FieldKeys.name: GlobalKey(),
    FieldKeys.filterType: GlobalKey(),
    FieldKeys.notes: GlobalKey(),
  };
  bool _loading = true;
  bool _notFound = false;
  bool _saving = false;
  bool _dialogShowing = false;
  Map<String, String> _errors = {};

  bool get _isEdit => widget.equipmentId != null;

  @override
  void initState() {
    super.initState();
    _controller = EquipmentFormController(
      type: widget.initialType ?? EquipmentType.filter,
      isEdit: _isEdit,
      typeLocked: widget.initialType != null || _isEdit,
    );
    if (_isEdit) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    final e = await ref.read(equipmentRepositoryProvider).findById(widget.equipmentId!);
    if (!mounted) return;
    if (e == null || e.isDeleted) {
      setState(() {
        _loading = false;
        _notFound = true;
      });
      return;
    }
    _controller.loadFrom(e);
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

  Future<void> _save() async {
    if (_saving) return;
    final errors = _controller.validate();
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      _scrollTo(errors.keys.first);
      return;
    }
    setState(() {
      _saving = true;
      _errors = {};
    });
    try {
      final repo = ref.read(equipmentRepositoryProvider);
      final Equipment saved;
      if (!_isEdit) {
        saved = await repo.create(
          type: _controller.type,
          name: _controller.name.text,
          filterType: _controller.filterType,
          notes: _controller.notes.text,
        );
      } else {
        saved = await repo.update(
          id: widget.equipmentId!,
          name: _controller.name.text,
          filterType: _controller.filterType,
          notes: _controller.notes.text,
        );
      }
      ref.read(dataVersionProvider.notifier).state++;
      if (!mounted) return;
      if (widget.fromPlan) {
        context.pop(saved);
      } else {
        context.pop(_isEdit ? '装备已更新' : '装备已添加');
      }
    } on DuplicateEquipmentException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = {..._errors, FieldKeys.name: '已有同名${e.typeLabel}'};
      });
      _scrollTo(FieldKeys.name);
    } on ValidationException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.show(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.show(context, '保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return AppPageScaffold(
      title: _isEdit ? '编辑装备' : '添加装备',
      onBack: _handleBack,
      bottomBar: BottomActionButton(
        label: '保存装备',
        loading: _saving,
        onPressed: _save,
      ),
      body: _loading
          ? const ListSkeleton(count: 2)
          : _notFound
              ? EmptyState(
                  icon: Icons.settings_suggest_outlined,
                  title: '装备不存在',
                  subtitle: '这件装备可能已被删除',
                  buttonLabel: '返回',
                  onButton: () => context.pop(),
                )
              : ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FieldLabel('装备类型'),
                        if (_isEdit || widget.initialType != null)
                          ReadOnlyField(text: controller.type.label)
                        else
                          _TypeSwitch(
                            selected: controller.type,
                            onChanged: controller.setType,
                          ),
                        const SizedBox(height: 14),
                        KeyedSubtree(
                          key: _anchors[FieldKeys.name],
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const FieldLabel('名称', required: true),
                              AppInput(
                                controller: controller.name,
                                hint: '例如 Hario V60 02、Comandante C40',
                                maxLength: Limits.equipmentName,
                              ),
                              FormErrorText(_errors['name']),
                              const SizedBox(height: 14),
                            ],
                          ),
                        ),
                        if (controller.type == EquipmentType.filter) ...[
                          KeyedSubtree(
                            key: _anchors[FieldKeys.filterType],
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const FieldLabel('滤杯类型', required: true),
                                ChoiceChipGroup<FilterType>(
                                  options: FilterType.values,
                                  selected: controller.filterType,
                                  onSelected: controller.setFilterType,
                                  labelOf: (f) => f.label,
                                  errorText: _errors['filterType'],
                                ),
                                if (controller.filterType == FilterType.flat)
                                  HelperText('平底滤杯：$flatFilterHint'),
                                const SizedBox(height: 14),
                              ],
                            ),
                          ),
                        ],
                        KeyedSubtree(
                          key: _anchors[FieldKeys.notes],
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const FieldLabel('备注'),
                              AppInput(
                                controller: controller.notes,
                                hint: '刻度范围、使用感受等（选填）',
                                maxLines: 3,
                                minLines: 2,
                                maxLength: Limits.equipmentNotes,
                              ),
                              FormErrorText(_errors['notes']),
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

class _TypeSwitch extends StatelessWidget {
  const _TypeSwitch({required this.selected, required this.onChanged});
  final EquipmentType selected;
  final ValueChanged<EquipmentType> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.chip,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (final type in EquipmentType.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: selected == type,
                label: type.label,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      dismissKeyboard();
                      onChanged(type);
                    },
                    child: Container(
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected == type ? c.card : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: selected == type ? Border.all(color: c.line, width: 1) : null,
                      ),
                      child: Text(
                        type.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: selected == type ? FontWeight.w500 : FontWeight.w400,
                          color: selected == type ? c.ink : c.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
