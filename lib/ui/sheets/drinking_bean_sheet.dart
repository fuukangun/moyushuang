import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/drink_log.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';

/// P18 选择在喝咖啡豆的返回结果：选中豆款，或「去豆仓看看」。
class DrinkingBeanSheetResult {
  const DrinkingBeanSheetResult.option(this.option) : goWarehouse = false;
  const DrinkingBeanSheetResult.goWarehouse()
      : option = null,
        goWarehouse = true;

  final DrinkingBeanOption? option;
  final bool goWarehouse;
}

/// 打开 P18「选择在喝咖啡豆」底部弹层。
Future<DrinkingBeanSheetResult?> showDrinkingBeanSheet(
  BuildContext context, {
  String? selectedId,
}) {
  dismissKeyboard();
  return showModalBottomSheet<DrinkingBeanSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => _DrinkingBeanSheet(selectedId: selectedId),
  );
}

class _DrinkingBeanSheet extends ConsumerWidget {
  const _DrinkingBeanSheet({this.selectedId});

  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final async = ref.watch(drinkingBeansProvider);
    return SheetShell(
      title: '选择在喝咖啡豆',
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
        error: (_, __) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: ErrorRetry(onRetry: () => ref.invalidate(drinkingBeansProvider)),
        ),
        data: (beans) {
          if (beans.isEmpty) {
            return _EmptyView(
              onGoWarehouse: () => Navigator.of(context).pop(
                const DrinkingBeanSheetResult.goWarehouse(),
              ),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 64 * 5),
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemExtent: 64,
                  itemCount: beans.length,
                  itemBuilder: (_, index) {
                    final option = beans[index];
                    return _BeanRow(
                      option: option,
                      selected: option.beanId == selectedId,
                      onTap: () => Navigator.of(context).pop(
                        DrinkingBeanSheetResult.option(option),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '只列出至少有一袋处于「在喝」的豆款。',
                    style: TextStyle(fontSize: 11, color: c.muted),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BeanRow extends StatelessWidget {
  const _BeanRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final DrinkingBeanOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            dismissKeyboard();
            onTap();
          },
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: selected ? c.chip : c.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? c.brand : c.line,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        option.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        option.roaster,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: c.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (selected)
                  Icon(Icons.check_rounded, size: 19, color: c.brand)
                else
                  Text(
                    '在喝 ${option.drinkingBagCount} 袋',
                    style: TextStyle(fontSize: 10, color: c.muted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onGoWarehouse});

  final VoidCallback onGoWarehouse;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: c.chip, shape: BoxShape.circle),
            child: Icon(Icons.coffee_outlined, size: 26, color: c.brand),
          ),
          const SizedBox(height: 14),
          Text(
            '还没有在喝的咖啡豆',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.ink),
          ),
          const SizedBox(height: 6),
          Text(
            '把豆仓里一袋豆子的状态切到「在喝」，就能在这里选择并记录。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: c.muted, height: 1.5),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 170,
            child: FilledButton(onPressed: onGoWarehouse, child: const Text('去豆仓看看')),
          ),
        ],
      ),
    );
  }
}
