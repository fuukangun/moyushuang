import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/validators.dart';
import '../../data/models/drink_log.dart';
import '../../state/providers.dart';
import '../forms/form_fields.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_scaffold.dart';
import 'drinking_bean_sheet.dart';

/// P17 弹层返回结果：保存成功（含记录与品名），或「去豆仓看看」。
class DrinkLogSheetOutcome {
  const DrinkLogSheetOutcome.saved({
    required this.log,
    required this.beanName,
    required this.isEdit,
  }) : goWarehouse = false;

  const DrinkLogSheetOutcome.goWarehouse()
      : log = null,
        beanName = null,
        isEdit = false,
        goWarehouse = true;

  final DrinkLog? log;
  final String? beanName;
  final bool isEdit;
  final bool goWarehouse;
}

/// 打开 P17「记一杯 / 编辑记录」底部弹层。
Future<DrinkLogSheetOutcome?> showDrinkLogSheet(
  BuildContext context, {
  required String initialDate,
  DrinkLogView? editing,
}) {
  dismissKeyboard();
  return showModalBottomSheet<DrinkLogSheetOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    isDismissible: true,
    enableDrag: false,
    builder: (ctx) => _DrinkLogSheet(initialDate: initialDate, editing: editing),
  );
}

class _DrinkLogSheet extends ConsumerStatefulWidget {
  const _DrinkLogSheet({required this.initialDate, this.editing});

  final String initialDate;
  final DrinkLogView? editing;

  @override
  ConsumerState<_DrinkLogSheet> createState() => _DrinkLogSheetState();
}

class _DrinkLogSheetState extends ConsumerState<_DrinkLogSheet> {
  late final TextEditingController _grams;
  late String _date;
  String? _beanId;
  String? _beanName;
  bool _beanRemoved = false;
  bool _beanInDrinking = true;
  bool _beanChecked = false;
  bool _doseHint = false;
  bool _saving = false;
  final Map<String, String> _errors = {};
  late String _snapshot;

  final _dateKey = GlobalKey();
  final _beanKey = GlobalKey();
  final _gramsKey = GlobalKey();

  double _dragDelta = 0;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing != null) {
      _date = editing.log.drunkDate;
      _beanId = editing.log.beanId;
      _beanName = editing.beanName;
      _beanRemoved = editing.beanRemoved;
      _beanInDrinking = false;
      _grams = TextEditingController(text: '${editing.log.grams}');
      _checkOriginalBean();
    } else {
      _date = widget.initialDate;
      _grams = TextEditingController();
    }
    _snapshot = _signature();
  }

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  String _signature() => '$_date|${_beanId ?? ''}|${_grams.text.trim()}';

  bool get _isDirty => _signature() != _snapshot;

  Future<void> _checkOriginalBean() async {
    final id = _beanId;
    if (id == null) return;
    var drinking = false;
    try {
      drinking = await ref.read(drinkLogRepositoryProvider).isDrinkingBean(id);
    } catch (_) {
      drinking = false;
    }
    if (!mounted) return;
    setState(() {
      _beanInDrinking = drinking;
      _beanChecked = true;
    });
  }

  Future<void> _handleDismiss() async {
    if (_saving) return;
    if (!_isDirty) {
      Navigator.of(context).pop();
      return;
    }
    dismissKeyboard();
    final discard = await showConfirmDialog(
      context,
      title: '放弃本次记录？',
      message: '已填写的内容不会保存。',
      confirmLabel: '放弃',
      cancelLabel: '继续编辑',
      danger: true,
      icon: Icons.info_outline_rounded,
    );
    if (!mounted) return;
    if (discard) Navigator.of(context).pop();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _dragDelta += d.delta.dy;
  }

  void _onDragEnd(DragEndDetails d) {
    final velocity = d.primaryVelocity ?? 0;
    final shouldDismiss = _dragDelta > 36 || velocity > 500;
    _dragDelta = 0;
    if (shouldDismiss) _handleDismiss();
  }

  Future<void> _pickDate() async {
    dismissKeyboard();
    final picked = await pickDateYmd(context, current: _date, helpText: '选择日期');
    if (picked == null || !mounted) return;
    setState(() {
      _date = picked;
      _errors.remove('date');
    });
  }

  Future<void> _pickBean() async {
    dismissKeyboard();
    final result = await showDrinkingBeanSheet(context, selectedId: _beanId);
    if (!mounted || result == null) return;
    if (result.goWarehouse) {
      Navigator.of(context).pop(const DrinkLogSheetOutcome.goWarehouse());
      return;
    }
    final option = result.option;
    if (option == null) return;
    setState(() {
      _beanId = option.beanId;
      _beanName = option.name;
      _beanRemoved = false;
      _beanInDrinking = true;
      _beanChecked = true;
      _errors.remove('bean');
      final suggested = option.suggestedGrams;
      if (_grams.text.trim().isEmpty && suggested != null) {
        _grams.text = '$suggested';
        _doseHint = true;
      } else {
        _doseHint = false;
      }
    });
  }

  void _setGrams(int grams) {
    final text = '$grams';
    _grams.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {
      _doseHint = false;
      _errors.remove('grams');
    });
  }

  void _scrollTo(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 200),
        alignment: 0.1,
      );
    });
  }

  void _scrollToFirstError({required bool dateErr, required bool beanErr}) {
    if (dateErr) {
      _scrollTo(_dateKey);
    } else if (beanErr) {
      _scrollTo(_beanKey);
    } else {
      _scrollTo(_gramsKey);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    dismissKeyboard();
    final dateErr = validateDrinkDate(_date);
    final beanErr = _beanId == null ? '请选择在喝咖啡豆' : null;
    final gramsErr = validateDrinkGrams(_grams.text);
    if (dateErr != null || beanErr != null || gramsErr != null) {
      setState(() {
        if (dateErr != null) {
          _errors['date'] = dateErr;
        } else {
          _errors.remove('date');
        }
        if (beanErr != null) {
          _errors['bean'] = beanErr;
        } else {
          _errors.remove('bean');
        }
        if (gramsErr != null) {
          _errors['grams'] = gramsErr;
        } else {
          _errors.remove('grams');
        }
      });
      _scrollToFirstError(dateErr: dateErr != null, beanErr: beanErr != null);
      return;
    }
    final grams = parseIntStrict(_grams.text)!;
    setState(() => _saving = true);
    final repo = ref.read(drinkLogRepositoryProvider);
    final isEdit = _isEdit;
    try {
      final DrinkLog log;
      if (isEdit) {
        log = await repo.updateLog(
          widget.editing!.log.id,
          beanId: _beanId!,
          drunkDate: _date,
          grams: grams,
        );
      } else {
        log = await repo.addLog(beanId: _beanId!, drunkDate: _date, grams: grams);
      }
      if (!mounted) return;
      Navigator.of(context).pop(
        DrinkLogSheetOutcome.saved(
          log: log,
          beanName: _beanName ?? '',
          isEdit: isEdit,
        ),
      );
    } on ValidationException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (e.message == '该豆款已不在喝，请重新选择') {
        setState(() => _errors['bean'] = e.message);
        _scrollTo(_beanKey);
      } else if (e.message == '记录不存在') {
        AppSnack.show(context, '操作失败，请重试');
      } else {
        AppSnack.show(context, isEdit ? '操作失败，请重试' : '保存失败，请重试');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.show(context, isEdit ? '操作失败，请重试' : '保存失败，请重试');
    }
  }

  String get _beanHelperText {
    final editing = widget.editing;
    if (editing != null && _beanId == editing.log.beanId) {
      if (_beanRemoved) return '原豆款已移除，仅可修改克数或日期，或删除该记录。';
      if (_beanChecked && !_beanInDrinking) {
        return '原豆款已不在喝，仍可保存克数与日期；如需更换请选择在喝的咖啡豆。';
      }
    }
    return '仅列出有购买袋处于「在喝」的豆款';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final editing = widget.editing;
    final showRemovedTag = _beanRemoved &&
        (editing == null || _beanId == editing.log.beanId);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.9;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleDismiss();
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) => _dragDelta = 0,
                  onVerticalDragUpdate: _onDragUpdate,
                  onVerticalDragEnd: _onDragEnd,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(top: 10, bottom: 8),
                    alignment: Alignment.center,
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.line,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _isEdit ? '编辑记录' : '记一杯',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: c.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          key: _dateKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const FieldLabel('日期', required: true),
                              DateField(
                                value: _date.isEmpty ? null : _date,
                                placeholder: '请选择日期',
                                errorText: _errors['date'],
                                onTap: _pickDate,
                              ),
                              const SizedBox(height: 14),
                            ],
                          ),
                        ),
                        Container(
                          key: _beanKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const FieldLabel('豆款', required: true),
                              _BeanPickerField(
                                value: _beanName,
                                placeholder: '请选择在喝咖啡豆',
                                errorText: _errors['bean'],
                                showRemovedTag: showRemovedTag,
                                onTap: _pickBean,
                              ),
                              HelperText(_beanHelperText),
                              const SizedBox(height: 14),
                            ],
                          ),
                        ),
                        Container(
                          key: _gramsKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const FieldLabel('克数', required: true),
                              AppInput(
                                controller: _grams,
                                hint: '如 15',
                                suffixText: 'g',
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(3),
                                ],
                                onChanged: (_) => setState(() {
                                  _doseHint = false;
                                  _errors.remove('grams');
                                }),
                              ),
                              FormErrorText(_errors['grams']),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final g in const [15, 18, 20])
                                    _QuickGramsChip(
                                      label: '${g}g',
                                      selected: _grams.text.trim() == '$g',
                                      onTap: () => _setGrams(g),
                                    ),
                                ],
                              ),
                              if (_doseHint)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '已按当前常用方案粉量带出，可修改',
                                    style: TextStyle(fontSize: 10.5, color: c.brand),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    child: SizedBox(
                      width: double.infinity,
                      child: BottomActionButton(
                        label: _isEdit ? '保存修改' : '保存记录',
                        loading: _saving,
                        onPressed: _save,
                      ),
                    ),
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

class _BeanPickerField extends StatelessWidget {
  const _BeanPickerField({
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.errorText,
    this.showRemovedTag = false,
  });

  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final String? errorText;
  final bool showRemovedTag;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final hasValue = value != null && value!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              dismissKeyboard();
              onTap();
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.field,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: errorText != null ? c.danger : c.line,
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            hasValue ? value! : placeholder,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: hasValue ? c.ink : c.muted,
                            ),
                          ),
                        ),
                        if (showRemovedTag) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.chip,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '已移除',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: c.muted,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: c.muted),
                ],
              ),
            ),
          ),
        ),
        FormErrorText(errorText),
      ],
    );
  }
}

class _QuickGramsChip extends StatelessWidget {
  const _QuickGramsChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? c.brand : c.chip,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected ? c.brand : c.line, width: 1),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                color: selected ? c.onBrand : c.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
