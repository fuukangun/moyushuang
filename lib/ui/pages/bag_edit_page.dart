import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/result.dart';
import '../../data/models/bean.dart';
import '../../state/providers.dart';
import '../forms/form_controllers.dart';
import '../forms/form_fields.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_scaffold.dart';

class BagEditPage extends ConsumerStatefulWidget {
  const BagEditPage({super.key, required this.bagId});
  final String bagId;

  @override
  ConsumerState<BagEditPage> createState() => _BagEditPageState();
}

class _BagEditPageState extends ConsumerState<BagEditPage> {
  final _bag = BagFormController(isNew: false);
  Bean? _bean;
  final _anchors = <String, GlobalKey>{
    FieldKeys.weight: GlobalKey(),
    FieldKeys.price: GlobalKey(),
    FieldKeys.roastDate: GlobalKey(),
    FieldKeys.purchaseDate: GlobalKey(),
    FieldKeys.openedDate: GlobalKey(),
    FieldKeys.notes: GlobalKey(),
  };
  static const _scrollOrder = [
    FieldKeys.weight,
    FieldKeys.price,
    FieldKeys.roastDate,
    FieldKeys.purchaseDate,
    FieldKeys.openedDate,
    FieldKeys.notes,
  ];
  bool _loading = true;
  bool _notFound = false;
  bool _saving = false;
  bool _dialogShowing = false;
  Map<String, String> _errors = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bag = await ref.read(bagRepositoryProvider).findValidById(widget.bagId);
    if (bag == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _notFound = true;
        });
      }
      return;
    }
    final bean = await ref.read(beanRepositoryProvider).findValidById(bag.beanId);
    if (!mounted) return;
    if (bean == null) {
      setState(() {
        _loading = false;
        _notFound = true;
      });
      return;
    }
    _bag.loadFrom(bag);
    _bean = bean;
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _bag.dispose();
    super.dispose();
  }

  Future<void> _handleBack() async {
    if (_dialogShowing) return;
    if (!_bag.isDirty) {
      context.pop();
      return;
    }
    _dialogShowing = true;
    final discard = await showDiscardDialog(context);
    _dialogShowing = false;
    if (discard && mounted) context.pop();
  }

  void _scrollToFirst(Map<String, String> errors) {
    final key = _scrollOrder.firstWhere(
      (k) => errors.containsKey(k),
      orElse: () => _scrollOrder.first,
    );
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
      await ref.read(bagRepositoryProvider).updateBag(widget.bagId, _bag.toDraft());
      ref.read(dataVersionProvider.notifier).state++;
      if (!mounted) return;
      context.pop('购买袋已更新');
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
    return AppPageScaffold(
      title: '编辑购买袋',
      onBack: _handleBack,
      bottomBar: BottomActionButton(
        label: '保存购买袋',
        loading: _saving,
        onPressed: _save,
      ),
      body: _loading
          ? const ListSkeleton(count: 2)
          : _notFound || _bean == null
              ? EmptyState(
                  icon: Icons.coffee_outlined,
                  title: '购买袋不存在',
                  subtitle: '该购买袋可能已被删除',
                  buttonLabel: '返回',
                  onButton: () => context.pop(),
                )
              : ListenableBuilder(
                  listenable: _bag,
                  builder: (context, _) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FieldLabel('所属豆款'),
                        ReadOnlyField(text: '${_bean!.name} · ${_bean!.roaster}'),
                        const SizedBox(height: 16),
                        BagFields(
                          controller: _bag,
                          errors: _errors,
                          anchors: _anchors,
                        ),
                      ],
                    ),
                  ),
                ),
    );
  }
}
