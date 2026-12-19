import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/result.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/bean_repository.dart';
import '../../state/providers.dart';
import '../forms/form_controllers.dart';
import '../forms/form_fields.dart';
import '../sheets/simple_sheets.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_scaffold.dart';

class PurchaseFormPage extends ConsumerStatefulWidget {
  const PurchaseFormPage({super.key, this.initialBeanId});
  final String? initialBeanId;

  @override
  ConsumerState<PurchaseFormPage> createState() => _PurchaseFormPageState();
}

class _PurchaseFormPageState extends ConsumerState<PurchaseFormPage> {
  final _bean = BeanFormController();
  final _bag = BagFormController(isNew: true);

  static const _beanKeys = [
    FieldKeys.name,
    FieldKeys.roaster,
    FieldKeys.variety,
    FieldKeys.origin,
    FieldKeys.estate,
    FieldKeys.altitude,
    FieldKeys.station,
    FieldKeys.process,
    FieldKeys.roastLevel,
    FieldKeys.flavorNotes,
  ];
  static const _bagKeys = [
    FieldKeys.weight,
    FieldKeys.price,
    FieldKeys.roastDate,
    FieldKeys.purchaseDate,
    FieldKeys.openedDate,
    FieldKeys.notes,
  ];
  static const _scrollOrder = ['bean', ..._beanKeys, ..._bagKeys];

  final _anchors = <String, GlobalKey>{
    for (final k in ['bean', ..._beanKeys, ..._bagKeys]) k: GlobalKey(),
  };

  String _mode = 'new';
  bool _lockedExisting = false;
  bool _loadingBeans = true;
  List<BeanPickItem> _beans = [];
  BeanPickItem? _selectedBean;
  bool _saving = false;
  bool _dialogShowing = false;
  Map<String, String> _errors = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialBeanId != null) {
      _mode = 'existing';
      _lockedExisting = true;
    }
    _loadBeans();
  }

  Future<void> _loadBeans() async {
    List<BeanPickItem> items;
    try {
      items = await ref.read(beanRepositoryProvider).listValidWithCounts();
    } catch (_) {
      items = [];
    }
    if (!mounted) return;
    BeanPickItem? selected = _selectedBean;
    if (widget.initialBeanId != null && selected == null) {
      for (final it in items) {
        if (it.bean.id == widget.initialBeanId) {
          selected = it;
          break;
        }
      }
    }
    setState(() {
      _beans = items;
      _loadingBeans = false;
      if (selected != null) {
        _selectedBean = selected;
        _mode = 'existing';
      } else if (widget.initialBeanId != null && _lockedExisting) {
        _lockedExisting = false;
      }
    });
  }

  @override
  void dispose() {
    _bean.dispose();
    _bag.dispose();
    super.dispose();
  }

  Future<void> _handleBack() async {
    if (_dialogShowing) return;
    final dirty = _bean.isDirty || _bag.isDirty;
    if (!dirty) {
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

  void _scrollToFirst(Map<String, String> errors) {
    final key = _scrollOrder.firstWhere(
      (k) => errors.containsKey(k),
      orElse: () => _scrollOrder.first,
    );
    _scrollTo(key);
  }

  void _setMode(String mode) {
    dismissKeyboard();
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _errors = {};
    });
  }

  Future<void> _pickBean() async {
    dismissKeyboard();
    final picked = await showBeanPickSheet(context, selectedId: _selectedBean?.bean.id);
    if (picked != null && mounted) {
      setState(() {
        _selectedBean = picked;
        _errors = {..._errors}..remove('bean');
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_mode == 'new') {
      final errors = <String, String>{..._bean.validate(), ..._bag.validate()};
      if (errors.isNotEmpty) {
        setState(() => _errors = errors);
        _scrollToFirst(errors);
        return;
      }
      setState(() {
        _saving = true;
        _errors = {};
      });
      try {
        await ref
            .read(beanRepositoryProvider)
            .createBeanWithFirstBag(_bean.toDraft(), _bag.toDraft());
        ref.read(dataVersionProvider.notifier).state++;
        if (!mounted) return;
        context.pop('豆子已添加');
      } on DuplicateBeanException catch (e) {
        if (!mounted) return;
        setState(() => _saving = false);
        final addToExisting = await showDuplicateBeanDialog(
          context,
          name: e.existing.name,
          roaster: e.existing.roaster,
        );
        if (addToExisting == true && mounted) {
          List<BeanPickItem> items;
          try {
            items = await ref.read(beanRepositoryProvider).listValidWithCounts();
          } catch (_) {
            items = _beans;
          }
          if (!mounted) return;
          BeanPickItem? item;
          for (final it in items) {
            if (it.bean.id == e.existing.id) {
              item = it;
              break;
            }
          }
          setState(() {
            _beans = items;
            _selectedBean = item ?? BeanPickItem(bean: e.existing, bagCount: 1, planCount: 0);
            _mode = 'existing';
            _errors = {};
          });
        }
      } on ValidationException catch (e) {
        if (!mounted) return;
        setState(() => _saving = false);
        AppSnack.show(context, e.message);
      } catch (_) {
        if (!mounted) return;
        setState(() => _saving = false);
        AppSnack.show(context, '保存失败，请重试');
      }
      return;
    }

    final selected = _selectedBean;
    if (selected == null) {
      setState(() => _errors = {..._errors, 'bean': '请选择豆款'});
      _scrollTo('bean');
      return;
    }
    final errors = _bag.validate();
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      _scrollToFirst(errors);
      return;
    }
    setState(() {
      _saving = true;
      _errors = {};
    });
    try {
      await ref.read(beanRepositoryProvider).addBagToBean(selected.bean.id, _bag.toDraft());
      ref.read(dataVersionProvider.notifier).state++;
      if (!mounted) return;
      context.pop('已添加一袋');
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
    final c = AppColors.of(context);
    final noBeans = _mode == 'existing' && !_lockedExisting && !_loadingBeans && _beans.isEmpty;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: AppPageScaffold(
        title: '新增购买',
        onBack: _handleBack,
        bottomBar: BottomActionButton(
          label: _mode == 'new' ? '保存并添加第一袋' : '添加这一袋',
          loading: _saving,
          onPressed: noBeans ? null : _save,
        ),
        body: ListenableBuilder(
          listenable: Listenable.merge([_bean, _bag]),
          builder: (context, _) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_lockedExisting) ...[
                  _ModeSwitch(mode: _mode, onChanged: _setMode),
                  const SizedBox(height: 16),
                ],
                if (_mode == 'new') ..._buildNewFields() else ..._buildExistingFields(c),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildNewFields() {
    return [
      const GroupTitle('豆款信息'),
      BeanFields(controller: _bean, errors: _errors, anchors: _anchors),
      const SizedBox(height: 18),
      const GroupTitle('首袋信息'),
      BagFields(controller: _bag, errors: _errors, anchors: _anchors),
    ];
  }

  List<Widget> _buildExistingFields(AppColors c) {
    final selected = _selectedBean;
    return [
      if (!_lockedExisting) ...[
        KeyedSubtree(
          key: _anchors['bean'],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('选择豆款', required: true),
              PickerField(
                value: selected?.bean.displayTitle,
                placeholder: '请选择豆款',
                errorText: _errors['bean'],
                leadingIcon: Icons.coffee_outlined,
                onTap: _pickBean,
              ),
              if (!_loadingBeans && _beans.isEmpty) const HelperText('还没有豆款，先新建一款'),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (selected != null) ...[
        _BeanSummaryCard(item: selected),
        const SizedBox(height: 16),
      ] else if (_loadingBeans)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
      const GroupTitle('本袋信息'),
      BagFields(controller: _bag, errors: _errors, anchors: _anchors),
    ];
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});
  final String mode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget item(String value, String label) {
      final selected = mode == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onChanged(value),
              child: Container(
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? c.card : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: selected ? Border.all(color: c.line, width: 1) : null,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                    color: selected ? c.ink : c.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.chip,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          item('new', '新建豆款'),
          item('existing', '给已有豆款加一袋'),
        ],
      ),
    );
  }
}

class _BeanSummaryCard extends StatelessWidget {
  const _BeanSummaryCard({required this.item});
  final BeanPickItem item;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bean = item.bean;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bean.name,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.ink),
          ),
          const SizedBox(height: 4),
          Text(
            '${bean.roaster} · ${bean.variety}',
            style: TextStyle(fontSize: 12.5, color: c.muted),
          ),
          const SizedBox(height: 3),
          Text(
            '${bean.process} · ${bean.roastLevel.label}',
            style: TextStyle(fontSize: 12.5, color: c.muted),
          ),
          const SizedBox(height: 6),
          Text(
            '当前 ${item.planCount} 套冲煮方案',
            style: TextStyle(fontSize: 11.5, color: c.muted),
          ),
        ],
      ),
    );
  }
}
