import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';

/// P20 选择扣减购买袋：仅列出该豆款「在喝」的购买袋，点击即选中并关闭。
Future<String?> showBagPickerSheet(
  BuildContext context, {
  required String beanId,
  required String beanName,
  String? selectedBagId,
}) {
  dismissKeyboard();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => _BagPickerSheet(
      beanId: beanId,
      beanName: beanName,
      selectedBagId: selectedBagId,
    ),
  );
}

class _BagPickerSheet extends ConsumerWidget {
  const _BagPickerSheet({
    required this.beanId,
    required this.beanName,
    this.selectedBagId,
  });

  final String beanId;
  final String beanName;
  final String? selectedBagId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final async = ref.watch(reminderDataProvider);
    final loadedCount =
        async.valueOrNull?.summary.drinkingBags.where((b) => b.beanId == beanId).length;
    return SheetShell(
      title: '选择扣减购买袋',
      hint: '只列出该豆款「在喝」的购买袋',
      subtitle: loadedCount == null ? null : '$beanName · 在喝 $loadedCount 袋',
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
        error: (_, __) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: ErrorRetry(onRetry: () => ref.invalidate(reminderDataProvider)),
        ),
        data: (data) {
          final list = data.summary.drinkingBags.where((b) => b.beanId == beanId).toList();
          if (list.isEmpty) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.coffee_outlined, size: 32, color: c.muted),
                  const SizedBox(height: 8),
                  Text(
                    '该豆款当前没有在喝的购买袋',
                    style: TextStyle(fontSize: 13.5, color: c.muted),
                  ),
                ],
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SheetOptionList(
              itemHeight: 64,
              children: [
                for (final bag in list)
                  SheetOptionRow(
                    label: bagOptionMainLabel(bag.weightGrams, bag.openedDate),
                    subtitle: '剩余 ${bag.remaining}g',
                    selected: bag.id == selectedBagId,
                    onTap: () => Navigator.of(context).pop(bag.id),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
