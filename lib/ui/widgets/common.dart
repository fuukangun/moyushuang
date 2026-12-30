import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';

/// 收起当前输入框焦点与软键盘。
///
/// 点击输入框以外的区域、选择器、弹层等之前统一调用，
/// 避免输入法在页面切换或选择选项后仍然保持展开。
void dismissKeyboard() {
  FocusManager.instance.primaryFocus?.unfocus();
}

/// 卡片容器：1dp 描边、圆角 12、无阴影。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.onTap,
    this.highlight = false,
    this.radius = 12,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final bool highlight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final borderRadius = BorderRadius.circular(radius);
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: borderRadius,
        border: Border.all(color: highlight ? c.brand : c.line, width: highlight ? 1.5 : 1),
      ),
      child: child,
    );
    if (onTap == null) {
      return margin == null ? content : Padding(padding: margin!, child: content);
    }
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: borderRadius,
          onTap: () {
            dismissKeyboard();
            onTap!();
          },
          child: content,
        ),
      ),
    );
  }
}

/// 页面顶部大标题 + 副标题（Tab 页使用）。
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(color: c.ink, fontWeight: FontWeight.w500),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.muted),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(color: c.ink, fontWeight: FontWeight.w500),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.muted, height: 1.5),
            ),
          ],
        ],
      ),
    );
  }
}

/// 表单字段标签（必填带 *）。
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.required = false});

  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: text,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: c.ink),
            ),
            if (required)
              TextSpan(
                text: ' *',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: c.danger),
              ),
          ],
        ),
      ),
    );
  }
}

class FormErrorText extends StatelessWidget {
  const FormErrorText(this.message, {super.key});
  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        message!,
        style: TextStyle(fontSize: 12, color: c.danger, height: 1.35),
      ),
    );
  }
}

class AppInput extends StatelessWidget {
  const AppInput({
    super.key,
    required this.controller,
    this.hint,
    this.errorText,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
    this.minLines,
    this.onChanged,
    this.textInputAction,
    this.onSubmitted,
    this.focusNode,
    this.suffixIcon,
    this.readOnly = false,
    this.onTap,
    this.prefixText,
    this.suffixText,
    this.maxLength,
    this.autofocus = false,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String? hint;
  final String? errorText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final int? minLines;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final Widget? suffixIcon;
  final bool readOnly;
  final VoidCallback? onTap;
  final String? prefixText;
  final String? suffixText;
  final int? maxLength;
  final bool autofocus;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      readOnly: readOnly,
      onTap: onTap,
      onTapOutside: (_) => dismissKeyboard(),
      autofocus: autofocus,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      minLines: minLines,
      onChanged: onChanged,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: InputDecoration(
        hintText: hint,
        errorText: null,
        suffixIcon: suffixIcon,
        prefixText: prefixText,
        suffixText: suffixText,
        prefixStyle: TextStyle(color: AppColors.of(context).muted, fontSize: 14),
        suffixStyle: TextStyle(color: AppColors.of(context).muted, fontSize: 14),
        counterText: '',
      ),
      maxLength: maxLength,
    );
  }
}

/// 可点击选择器（渠道、滤杯、磨豆机、豆款等）。
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.errorText,
    this.leadingIcon,
    this.trailingIcon,
    this.title,
  });

  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final String? errorText;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final String? title;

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
                  if (leadingIcon != null) ...[
                    Icon(leadingIcon, size: 18, color: c.muted),
                    const SizedBox(width: 8),
                  ],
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
                  Icon(trailingIcon ?? Icons.keyboard_arrow_down_rounded, size: 20, color: c.muted),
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

/// 日期字段：显示 yyyy-MM-dd 或占位；可清除。
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.onClear,
    this.errorText,
  });

  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final String? errorText;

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
                border: Border.all(color: errorText != null ? c.danger : c.line, width: 1),
              ),
              child: Row(
                children: [
                  Icon(Icons.calendar_today_outlined, size: 17, color: c.muted),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      hasValue ? value! : placeholder,
                      style: TextStyle(fontSize: 14, color: hasValue ? c.ink : c.muted),
                    ),
                  ),
                  if (hasValue && onClear != null)
                    Semantics(
                      label: '清除日期',
                      button: true,
                      child: InkWell(
                        onTap: () {
                          dismissKeyboard();
                          onClear!();
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(Icons.cancel, size: 17, color: c.muted),
                        ),
                      ),
                    ),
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

/// 单选 Chip 组。
class ChoiceChipGroup<T> extends StatelessWidget {
  const ChoiceChipGroup({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.labelOf,
    this.errorText,
  });

  final List<T> options;
  final T? selected;
  final ValueChanged<T> onSelected;
  final String Function(T) labelOf;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final opt in options)
              _SelectableChip(
                label: labelOf(opt),
                selected: selected == opt,
                onTap: () {
                  dismissKeyboard();
                  onSelected(opt);
                },
                brand: c.brand,
                onBrand: c.onBrand,
                card: c.card,
                line: c.line,
                muted: c.muted,
              ),
          ],
        ),
        FormErrorText(errorText),
      ],
    );
  }
}

/// 多选 Chip 组（筛选用）。
class MultiChoiceChipGroup extends StatelessWidget {
  const MultiChoiceChipGroup({
    super.key,
    required this.options,
    required this.selected,
    required this.onToggle,
  });

  final List<String> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final opt in options)
          _SelectableChip(
            label: opt,
            selected: selected.contains(opt),
            onTap: () {
              dismissKeyboard();
              onToggle(opt);
            },
            brand: c.brand,
            onBrand: c.onBrand,
            card: c.card,
            line: c.line,
            muted: c.muted,
          ),
      ],
    );
  }
}

class _SelectableChip extends StatelessWidget {
  const _SelectableChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.brand,
    required this.onBrand,
    required this.card,
    required this.line,
    required this.muted,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color brand;
  final Color onBrand;
  final Color card;
  final Color line;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? brand : card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected ? brand : line, width: 1),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected ? onBrand : muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 状态标签：在喝 / 未开封 / 已喝完。
class StatusTag extends StatelessWidget {
  const StatusTag({super.key, required this.label, required this.statusCode});

  final String label;
  final String statusCode;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final Color bg;
    final Color fg;
    var outlined = false;
    switch (statusCode) {
      case 'drinking':
        bg = c.brand;
        fg = c.onBrand;
        break;
      case 'unopened':
        bg = c.chip;
        fg = c.brand;
        break;
      default:
        bg = Colors.transparent;
        fg = c.muted;
        outlined = true;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: outlined ? Border.all(color: c.line, width: 1) : null,
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: fg, height: 1.25),
      ),
    );
  }
}

/// 小标签（同款袋数、参数 Chip 等）。
class TagPill extends StatelessWidget {
  const TagPill({
    super.key,
    required this.label,
    this.brand = false,
    this.small = false,
    this.onTap,
    this.trailing,
  });

  final String label;
  final bool brand;
  final bool small;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final content = Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 7 : 9, vertical: small ? 3 : 4),
      decoration: BoxDecoration(
        color: brand ? c.brand : c.chip,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: small ? 10.5 : 11.5,
              fontWeight: FontWeight.w500,
              color: brand ? c.onBrand : c.muted,
              height: 1.25,
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 4), trailing!],
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          dismissKeyboard();
          onTap!();
        },
        child: content,
      ),
    );
  }
}

/// 空状态。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.buttonLabel,
    this.onButton,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? buttonLabel;
  final VoidCallback? onButton;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(color: c.chip, shape: BoxShape.circle),
              child: Icon(icon, size: 34, color: c.brand),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: c.muted, height: 1.5),
            ),
            if (buttonLabel != null && onButton != null) ...[
              const SizedBox(height: 18),
              SizedBox(
                width: 180,
                child: FilledButton(onPressed: onButton, child: Text(buttonLabel!)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 加载失败 + 重试。
class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, this.message = '加载失败', required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 38, color: c.muted),
            const SizedBox(height: 10),
            Text(message, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.ink)),
            const SizedBox(height: 14),
            SizedBox(
              width: 140,
              child: OutlinedButton(onPressed: onRetry, child: const Text('重试')),
            ),
          ],
        ),
      ),
    );
  }
}

/// 骨架占位块。
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.radius = 6});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: c.chip.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// 列表骨架屏。
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.count = 4});
  final int count;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: count,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, __) => AppCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Row(
              children: [
                SkeletonBox(width: 120, height: 18),
                SizedBox(width: 8),
                SkeletonBox(width: 42, height: 16, radius: 999),
              ],
            ),
            SizedBox(height: 12),
            SkeletonBox(width: 180, height: 12),
            SizedBox(height: 8),
            SkeletonBox(width: 140, height: 12),
            SizedBox(height: 8),
            SkeletonBox(width: 200, height: 12),
          ],
        ),
      ),
    );
  }
}

/// 底部弹层统一外壳。
class SheetShell extends StatelessWidget {
  const SheetShell({
    super.key,
    required this.child,
    this.title,
    this.hint,
    this.subtitle,
    this.scrollable = false,
    this.maxHeightFactor = 0.86,
  });

  final Widget child;
  final String? title;

  /// 标题行右侧提示（12sp 次文字色）。
  final String? hint;

  /// 标题行下方副标题（12sp 次文字色，单行省略）。
  final String? subtitle;
  final bool scrollable;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final maxHeight = MediaQuery.of(context).size.height * maxHeightFactor;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.line,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) => Row(
                        children: [
                          Expanded(
                            child: Text(
                              title!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color: c.ink,
                              ),
                            ),
                          ),
                          if (hint != null) ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
                              child: Text(
                                hint!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: TextStyle(fontSize: 12, color: c.muted),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: c.muted),
                      ),
                    ],
                  ],
                ),
              ),
            Flexible(
              child: scrollable
                  ? SingleChildScrollView(
                      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
                      child: child,
                    )
                  : child,
            ),
            SizedBox(height: MediaQuery.of(context).viewPadding.bottom > 0 ? 8 : 14),
          ],
        ),
      ),
    );
  }
}

/// 弹层中的单选行。
class SheetOptionRow extends StatelessWidget {
  const SheetOptionRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.danger = false,
    this.trailing,
  });

  final String label;
  final String? subtitle;
  final Widget? leading;
  final bool selected;
  final bool danger;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                dismissKeyboard();
                onTap!();
              },
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                        color: danger ? c.danger : (selected ? c.brand : c.ink),
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: c.muted),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
              if (selected) Icon(Icons.check_rounded, size: 19, color: c.brand),
            ],
          ),
        ),
      ),
    );
  }
}

/// 下拉选项列表：最多显示 5 行，超出后通过上下滑动选择。
///
/// 每行固定为 [itemHeight]，列表高度最多为 `itemHeight * maxVisibleItems`，
/// 选项不足 5 个时自动收缩到实际内容高度。
class SheetOptionList extends StatelessWidget {
  const SheetOptionList({
    super.key,
    required this.children,
    this.itemHeight = 48,
    this.maxVisibleItems = 5,
  });

  final List<Widget> children;
  final double itemHeight;
  final int maxVisibleItems;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: itemHeight * maxVisibleItems),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: [
          for (final child in children) SizedBox(height: itemHeight, child: child),
        ],
      ),
    );
  }
}
