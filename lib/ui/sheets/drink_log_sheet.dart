import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/remaining.dart';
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
import '../widgets/period_switcher.dart';
import 'bag_picker_sheet.dart';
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

  String? _bagId;
  List<RemainingBag> _bagOptions = const [];
  String? _originalBagId;
  bool _originalBagAvailable = true;
  String? _originalBagText;
  bool _bagsLoading = false;
  bool _bagsFailed = false;

  final _dateKey = GlobalKey();
  final _beanKey = GlobalKey();
  final _bagKey = GlobalKey();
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
      _originalBagId = editing.log.bagId;
      _bagId = editing.log.bagId;
      _grams = TextEditingController(text: '${editing.log.grams}');
      _snapshot = _signature();
      _checkOriginalBean();
      _loadBagsForEdit();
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

  String _signature() =>
      '$_date|${_beanId ?? ''}|${_bagId ?? ''}|${_grams.text.trim()}';

  bool get _isDirty => _signature() != _snapshot;

  bool get _showBagField => _beanId != null && _bagOptions.isNotEmpty;

  bool get _bagUnavailableShown =>
      _isEdit &&
      _originalBagId != null &&
      !_originalBagAvailable &&
      _bagId == _originalBagId &&
      _bagOptions.isNotEmpty;

  String? get _bagFieldText {
    if (_bagUnavailableShown) return _originalBagText ?? '原购买袋（已不可用）';
    final id = _bagId;
    if (id == null) return null;
    for (final b in _bagOptions) {
      if (b.id == id) {
        return bagFieldLabel(
          weightGrams: b.weightGrams,
          openedDate: b.openedDate,
          remaining: b.remaining,
        );
      }
    }
    return null;
  }

  bool get _bagReadOnly =>
      _bagOptions.length == 1 && _bagId != null && !_bagUnavailableShown;

  Future<void> _loadBagsForEdit() async {
    final editing = widget.editing;
    if (editing == null) return;
    final beanId = editing.log.beanId;
    final bagId = editing.log.bagId;
    // 记录 await 之前的签名：仅当等待期间用户未改动任何字段时才刷新脏标记快照。
    final before = _signature();
    _bagsLoading = true;
    _bagsFailed = false;
    try {
      final summary = await ref.read(remainingRepositoryProvider).remainingSummary();
      final options = summary.drinkingBags.where((b) => b.beanId == beanId).toList();
      final origBag = bagId == null
          ? null
          : await ref.read(bagRepositoryProvider).findByIdIncludingDeleted(bagId);
      if (!mounted || _beanId != beanId) return;
      final current = _signature();
      final available = origBag != null &&
          origBag.deletedAt == null &&
          origBag.status == BagStatus.drinking &&
          options.any((o) => o.id == bagId);
      var selected = bagId;
      if (bagId == null && options.length == 1) {
        selected = options.first.id;
      }
      setState(() {
        _bagOptions = options;
        _bagId = selected;
        _originalBagAvailable = available;
        _originalBagText = origBag != null
            ? bagUnavailableFieldLabel(
                weightGrams: origBag.weightGrams,
                openedDate: origBag.openedDate,
              )
            : '原购买袋（已不可用）';
        _bagsLoading = false;
        _bagsFailed = false;
        if (current == before) _snapshot = _signature();
      });
    } catch (_) {
      if (!mounted || _beanId != beanId) return;
      setState(() {
        _bagsLoading = false;
        _bagsFailed = true;
      });
    }
  }

  Future<void> _loadBagsForBean(String beanId, {String? preferBagId}) async {
    if (mounted) {
      setState(() {
        _bagsLoading = true;
        _bagsFailed = false;
      });
    }
    List<RemainingBag> options = const [];
    var failed = false;
    try {
      final summary = await ref.read(remainingRepositoryProvider).remainingSummary();
      options = summary.drinkingBags.where((b) => b.beanId == beanId).toList();
    } catch (_) {
      options = const [];
      failed = true;
    }
    if (!mounted || _beanId != beanId) return;
    String? selected;
    if (preferBagId != null && options.any((o) => o.id == preferBagId)) {
      selected = preferBagId;
    } else if (options.length == 1) {
      selected = options.first.id;
    }
    setState(() {
      _bagOptions = options;
      _bagId = selected;
      _bagsLoading = false;
      _bagsFailed = failed;
    });
  }

  Future<void> _retryLoadBags() async {
    final beanId = _beanId;
    if (beanId == null) return;
    final editing = widget.editing;
    if (_isEdit && editing != null && beanId == editing.log.beanId) {
      setState(() {
        _bagsLoading = true;
        _bagsFailed = false;
      });
      await _loadBagsForEdit();
    } else {
      final preferBagId =
          editing != null && beanId == editing.log.beanId ? editing.log.bagId : null;
      await _loadBagsForBean(beanId, preferBagId: preferBagId);
    }
  }

  Future<void> _pickBag() async {
    final beanId = _beanId;
    if (beanId == null) return;
    dismissKeyboard();
    final selected = _bagId != null && _bagOptions.any((o) => o.id == _bagId) ? _bagId : null;
    final picked = await showBagPickerSheet(
      context,
      beanId: beanId,
      beanName: _beanName ?? '',
      selectedBagId: selected,
    );
    if (!mounted || picked == null) return;
    setState(() {
      _bagId = picked;
      _errors.remove('bag');
    });
  }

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
      _errors.remove('bag');
      _bagOptions = const [];
      _bagId = null;
      final suggested = option.suggestedGrams;
      if (_grams.text.trim().isEmpty && suggested != null) {
        _grams.text = '$suggested';
        _doseHint = true;
      } else {
        _doseHint = false;
      }
    });
    final editing = widget.editing;
    final preferBagId =
        editing != null && option.beanId == editing.log.beanId ? editing.log.bagId : null;
    await _loadBagsForBean(option.beanId, preferBagId: preferBagId);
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

  void _scrollToFirstError({
    required bool dateErr,
    required bool beanErr,
    required bool bagErr,
  }) {
    if (dateErr) {
      _scrollTo(_dateKey);
    } else if (beanErr) {
      _scrollTo(_beanKey);
    } else if (bagErr) {
      _scrollTo(_bagKey);
    } else {
      _scrollTo(_gramsKey);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    dismissKeyboard();
    final dateErr = validateDrinkDate(_date);
    final beanErr = _beanId == null ? '请选择在喝咖啡豆' : null;
    String? bagErr;
    String? savedBagId;
    var noDrinkingBag = false;
    if (beanErr == null) {
      if (_bagsLoading) {
        AppSnack.show(context, '正在加载购买袋，请稍候');
        return;
      }
      if (_bagsFailed && _bagOptions.isEmpty) {
        AppSnack.show(context, '购买袋信息加载失败，请重试');
        _scrollTo(_beanKey);
        return;
      }
      if (_showBagField) {
        if (_bagId == null) {
          bagErr = '请选择扣减哪一袋';
        } else {
          savedBagId = _bagId;
        }
      } else if (_isEdit) {
        savedBagId = _originalBagId;
      } else {
        bagErr = '请选择扣减哪一袋';
        noDrinkingBag = true;
      }
    }
    final gramsErr = validateDrinkGrams(_grams.text);
    if (dateErr != null || beanErr != null || bagErr != null || gramsErr != null) {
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
        if (bagErr != null) {
          _errors['bag'] = bagErr;
        } else {
          _errors.remove('bag');
        }
        if (gramsErr != null) {
          _errors['grams'] = gramsErr;
        } else {
          _errors.remove('grams');
        }
      });
      _scrollToFirstError(
        dateErr: dateErr != null,
        beanErr: beanErr != null,
        bagErr: bagErr != null,
      );
      if (noDrinkingBag) {
        AppSnack.show(context, '该豆款当前没有在喝的购买袋');
      }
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
          bagId: savedBagId,
          drunkDate: _date,
          grams: grams,
        );
      } else {
        log = await repo.addLog(
          beanId: _beanId!,
          bagId: savedBagId,
          drunkDate: _date,
          grams: grams,
        );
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
      } else if (e.message == '该购买袋不可用，请重新选择') {
        setState(() => _errors['bag'] = e.message);
        _scrollTo(_bagKey);
        final beanId = _beanId;
        if (beanId != null) {
          await _loadBagsForBean(beanId);
        }
        if (!mounted) return;
        if (!_showBagField) {
          AppSnack.show(context, _bagsFailed ? '购买袋信息加载失败，请重试' : e.message);
        }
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
                              if (_beanId != null && _bagsLoading)
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Text(
                                    '正在加载购买袋…',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: c.muted,
                                      height: 1.45,
                                    ),
                                  ),
                                )
                              else if (_beanId != null && _bagsFailed)
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '购买袋信息加载失败',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: c.danger,
                                            height: 1.45,
                                          ),
                                        ),
                                      ),
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: _retryLoadBags,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          child: Text(
                                            '重试',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w500,
                                              color: c.brand,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 14),
                            ],
                          ),
                        ),
                        if (_showBagField)
                          Container(
                            key: _bagKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const FieldLabel('扣减购买袋', required: true),
                                _BagPickerField(
                                  value: _bagFieldText,
                                  placeholder: '请选择扣减哪一袋',
                                  errorText: _errors['bag'],
                                  showArrow: !_bagReadOnly,
                                  readOnly: _bagReadOnly,
                                  onTap: _pickBag,
                                ),
                                if (_bagUnavailableShown)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 5),
                                    child: Text(
                                      '原扣减袋已不可用，可重新选择',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: c.accent,
                                        height: 1.45,
                                      ),
                                    ),
                                  )
                                else if (_bagOptions.length == 1 && _bagId != null)
                                  const HelperText('该豆款仅 1 袋在喝，已自动选中'),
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
                              Row(
                                children: [
                                  for (final g in const [15, 18, 20]) ...[
                                    if (g != 15) const SizedBox(width: 8),
                                    Expanded(
                                      child: SizedBox(
                                        height: 36,
                                        child: PeriodPickCell(
                                          label: '${g}g',
                                          selected: _grams.text.trim() == '$g',
                                          enabled: true,
                                          onTap: () => _setGrams(g),
                                        ),
                                      ),
                                    ),
                                  ],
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


class _BagPickerField extends StatelessWidget {
  const _BagPickerField({
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.errorText,
    this.showArrow = true,
    this.readOnly = false,
  });

  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final String? errorText;
  final bool showArrow;
  final bool readOnly;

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
            onTap: readOnly
                ? null
                : () {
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
                  if (showArrow && !readOnly)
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
