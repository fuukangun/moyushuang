import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/result.dart';
import '../../state/providers.dart';
import '../forms/form_controllers.dart';
import '../forms/form_fields.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_scaffold.dart';

class BeanEditPage extends ConsumerStatefulWidget {
  const BeanEditPage({super.key, required this.beanId});
  final String beanId;

  @override
  ConsumerState<BeanEditPage> createState() => _BeanEditPageState();
}

class _BeanEditPageState extends ConsumerState<BeanEditPage> {
  final _controller = BeanFormController();
  final _anchors = <String, GlobalKey>{
    FieldKeys.name: GlobalKey(),
    FieldKeys.roaster: GlobalKey(),
    FieldKeys.variety: GlobalKey(),
    FieldKeys.origin: GlobalKey(),
    FieldKeys.estate: GlobalKey(),
    FieldKeys.altitude: GlobalKey(),
    FieldKeys.station: GlobalKey(),
    FieldKeys.process: GlobalKey(),
    FieldKeys.roastLevel: GlobalKey(),
    FieldKeys.flavorNotes: GlobalKey(),
  };
  static const _scrollOrder = [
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
    final bean = await ref.read(beanRepositoryProvider).findValidById(widget.beanId);
    if (!mounted) return;
    if (bean == null) {
      setState(() {
        _loading = false;
        _notFound = true;
      });
      return;
    }
    _controller.loadFrom(bean);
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
      await ref
          .read(beanRepositoryProvider)
          .updateBean(widget.beanId, _controller.toDraft());
      ref.read(dataVersionProvider.notifier).state++;
      if (!mounted) return;
      context.pop('豆款已更新');
    } on ValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = {..._errors, FieldKeys.name: e.message};
      });
      _scrollTo(FieldKeys.name);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.show(context, '保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '编辑豆款',
      onBack: _handleBack,
      bottomBar: BottomActionButton(
        label: '保存豆款',
        loading: _saving,
        onPressed: _save,
      ),
      body: _loading
          ? const ListSkeleton(count: 2)
          : _notFound
              ? EmptyState(
                  icon: Icons.coffee_outlined,
                  title: '豆款不存在',
                  subtitle: '该豆款可能已被删除',
                  buttonLabel: '返回',
                  onButton: () => context.pop(),
                )
              : ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const InfoBanner(text: '修改将同步影响该豆款下的所有购买袋'),
                        const SizedBox(height: 14),
                        BeanFields(
                          controller: _controller,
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
