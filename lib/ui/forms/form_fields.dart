import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../sheets/simple_sheets.dart';
import '../widgets/common.dart';
import 'form_controllers.dart';
import 'input_formatters.dart';

Future<String?> pickDateYmd(BuildContext context, {String? current, String? helpText}) async {
  dismissKeyboard();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  var initial = parseYmd(current) ?? today;
  if (initial.isAfter(today)) initial = today;
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000, 1, 1),
    lastDate: today,
    locale: const Locale('zh', 'CN'),
    helpText: helpText,
  );
  return picked == null ? null : ymd(picked);
}

class _Anchor extends StatelessWidget {
  const _Anchor({required this.anchorKey, required this.child});
  final GlobalKey? anchorKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (anchorKey == null) return child;
    return KeyedSubtree(key: anchorKey, child: child);
  }
}

/// 豆款字段组（P04 新建豆款 / P06 编辑豆款）。
class BeanFields extends StatelessWidget {
  const BeanFields({
    super.key,
    required this.controller,
    required this.errors,
    this.anchors,
  });

  final BeanFormController controller;
  final Map<String, String> errors;
  final Map<String, GlobalKey>? anchors;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    GlobalKey? k(String key) => anchors?[key];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Anchor(
          anchorKey: k(FieldKeys.name),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('品名', required: true),
              AppInput(
                controller: controller.name,
                hint: '例如 花魁 8.0',
                maxLength: Limits.beanName,
              ),
              FormErrorText(errors['name']),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.roaster),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('烘焙商', required: true),
              AppInput(
                controller: controller.roaster,
                hint: '例如 某某烘焙',
                maxLength: Limits.roaster,
              ),
              FormErrorText(errors['roaster']),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.variety),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('豆种', required: true),
              AppInput(
                controller: controller.variety,
                hint: '例如 原生种、74110',
                maxLength: Limits.variety,
              ),
              FormErrorText(errors['variety']),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.origin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('产地/产区'),
              AppInput(
                controller: controller.origin,
                hint: '例如 埃塞俄比亚 · 古吉 · 罕贝拉',
                maxLength: Limits.origin,
              ),
              FormErrorText(errors['origin']),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.estate),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('庄园'),
              AppInput(
                controller: controller.estate,
                hint: '例如 罕贝拉合作社（选填）',
                maxLength: Limits.estate,
              ),
              FormErrorText(errors['estate']),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.altitude),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('海拔'),
              AppInput(
                controller: controller.altitude,
                hint: '例如 1900–2100m（选填）',
                maxLength: Limits.altitude,
              ),
              FormErrorText(errors['altitude']),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.station),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('处理站'),
              AppInput(
                controller: controller.station,
                hint: '例如 罕贝拉处理站（选填）',
                maxLength: Limits.station,
              ),
              FormErrorText(errors['station']),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.process),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('处理法', required: true),
              PickerField(
                value: controller.selectedProcess,
                placeholder: '请选择处理法',
                errorText: errors['process'],
                onTap: () async {
                  final picked = await showSingleOptionSheet(
                    context,
                    title: '选择处理法',
                    options: processOptions,
                    current: controller.selectedProcess,
                  );
                  if (picked != null) controller.selectProcess(picked);
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.roastLevel),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('烘焙程度', required: true),
              PickerField(
                value: controller.roastLevel?.label,
                placeholder: '请选择烘焙程度',
                errorText: errors['roastLevel'],
                onTap: () async {
                  final picked = await showSingleOptionSheet(
                    context,
                    title: '选择烘焙程度',
                    options: [for (final level in RoastLevel.values) level.label],
                    current: controller.roastLevel?.label,
                  );
                  if (picked != null) {
                    final level = RoastLevel.values.firstWhere((l) => l.label == picked);
                    controller.setRoastLevel(level);
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.flavorNotes),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('风味描述', required: true),
              AppInput(
                controller: controller.flavorNotes,
                hint: '例如 柑橘、白桃、茉莉',
                maxLength: Limits.flavorNotes,
                maxLines: 2,
                minLines: 1,
              ),
              FormErrorText(errors['flavorNotes']),
              const SizedBox(height: 12),
            ],
          ),
        ),
        const FieldLabel('是否回购'),
        Row(
          children: [
            Expanded(
              child: _ChoiceChip(
                label: '未标记',
                selected: controller.repurchase == null,
                onTap: () => controller.setRepurchase(null),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ChoiceChip(
                label: Repurchase.yes.label,
                selected: controller.repurchase == Repurchase.yes,
                onTap: () => controller.setRepurchase(Repurchase.yes),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ChoiceChip(
                label: Repurchase.no.label,
                selected: controller.repurchase == Repurchase.no,
                onTap: () => controller.setRepurchase(Repurchase.no),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '是否回购属于豆款，同款各袋共用。',
          style: TextStyle(fontSize: 11.5, color: c.muted),
        ),
      ],
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({required this.label, required this.selected, required this.onTap});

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
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? c.brand : c.card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected ? c.brand : c.line, width: 1),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected ? c.onBrand : c.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 购买袋字段组（P04 首袋/本袋、P05 编辑购买袋）。
class BagFields extends StatelessWidget {
  const BagFields({
    super.key,
    required this.controller,
    required this.errors,
    this.anchors,
    this.showTitle = false,
  });

  final BagFormController controller;
  final Map<String, String> errors;
  final Map<String, GlobalKey>? anchors;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    GlobalKey? k(String key) => anchors?[key];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Anchor(
          anchorKey: k(FieldKeys.weight),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel('规格（g）', required: true),
                    AppInput(
                      controller: controller.weight,
                      hint: '例如 200',
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(5),
                      ],
                      suffixText: 'g',
                      onChanged: (_) {},
                    ),
                    FormErrorText(errors['weight']),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel('价格（元）', required: true),
                    AppInput(
                      controller: controller.price,
                      hint: '例如 128.00',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: const [PriceInputFormatter()],
                      prefixText: '¥ ',
                      onChanged: controller.setPriceText,
                    ),
                    FormErrorText(errors['price']),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.chip,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Text('克价', style: TextStyle(fontSize: 12.5, color: c.muted)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  controller.pricePerGramText,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: c.brand,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(
                '自动计算，不落库',
                style: TextStyle(fontSize: 11, color: c.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Anchor(
          anchorKey: k(FieldKeys.roastDate),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('烘焙日期', required: true),
              DateField(
                value: controller.roastDate,
                placeholder: '请选择烘焙日期',
                onTap: () async {
                  final picked = await pickDateYmd(
                    context,
                    current: controller.roastDate,
                    helpText: '选择烘焙日期',
                  );
                  if (picked != null) controller.setRoastDate(picked);
                },
                errorText: errors['roastDate'],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.purchaseDate),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('购买日期'),
              DateField(
                value: controller.purchaseDate,
                placeholder: '请选择购买日期（选填）',
                onTap: () async {
                  final picked = await pickDateYmd(
                    context,
                    current: controller.purchaseDate,
                    helpText: '选择购买日期',
                  );
                  if (picked != null) controller.setPurchaseDate(picked);
                },
                onClear: () => controller.setPurchaseDate(null),
                errorText: errors['purchaseDate'],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        const FieldLabel('购买渠道'),
        PickerField(
          value: controller.purchaseChannel,
          placeholder: '请选择购买渠道（选填）',
          onTap: () async {
            final res = await showChannelSheet(context, current: controller.purchaseChannel);
            if (res != null) {
              controller.setChannel(res.value);
            }
          },
        ),
        const SizedBox(height: 12),
        const FieldLabel('状态', required: true),
        Row(
          children: [
            for (final s in const [BagStatus.unopened, BagStatus.drinking, BagStatus.finished]) ...[
              if (s != BagStatus.unopened) const SizedBox(width: 8),
              Expanded(
                child: _ChoiceChip(
                  label: s.label,
                  selected: controller.status == s,
                  onTap: () => controller.setStatus(s),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _Anchor(
          anchorKey: k(FieldKeys.openedDate),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('开袋日期'),
              DateField(
                value: controller.openedDate,
                placeholder: '请选择开袋日期（选填）',
                onTap: () async {
                  final picked = await pickDateYmd(
                    context,
                    current: controller.openedDate,
                    helpText: '选择开袋日期',
                  );
                  if (picked != null) controller.setOpenedDate(picked);
                },
                onClear: () => controller.setOpenedDate(null),
                errorText: errors['openedDate'],
              ),
              const SizedBox(height: 4),
              Text(
                '状态切到「在喝」且开袋日期为空时，会自动填入当天。',
                style: TextStyle(fontSize: 11.5, color: c.muted),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        _Anchor(
          anchorKey: k(FieldKeys.notes),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('备注'),
              AppInput(
                controller: controller.notes,
                hint: '这一袋的保存情况、批次差异等（选填）',
                maxLines: 3,
                minLines: 2,
                maxLength: Limits.bagNotes,
              ),
              FormErrorText(errors['notes']),
            ],
          ),
        ),
      ],
    );
  }
}
