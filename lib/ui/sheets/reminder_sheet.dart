import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/reminder.dart';
import '../../core/theme/app_colors.dart';
import '../../state/providers.dart';
import '../widgets/app_snack.dart';
import '../widgets/common.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/period_switcher.dart';

/// P19 三种提醒设置形态的元数据。
enum ReminderKind {
  bean(
    '豆款余量提醒',
    '开启豆款余量提醒',
    '低于多少克时提醒',
    'g',
    [30, 45, 60, 75],
    1,
    9999,
    4,
    '请输入 1–9999 的整数',
    '仅当豆款有在喝袋且没有未开封袋时提醒；剩余为 0 视为已喝完，不提醒。',
  ),
  total(
    '总量余量提醒',
    '开启总量余量提醒',
    '低于多少克时提醒',
    'g',
    [90, 105, 120, 135],
    1,
    9999,
    4,
    '请输入 1–9999 的整数',
    '总剩余为各豆款剩余之和（未开封袋按整袋计入）；总剩余为 0 时不提醒。',
  ),
  opened(
    '开封超期提醒',
    '开启开封超期提醒',
    '开封超过多少天时提醒',
    '天',
    [30, 45, 60, 90],
    1,
    365,
    3,
    '请输入 1–365 的整数',
    '按本地自然日计算，满设定天数当天开始提示；仅对「在喝」且填写了开封日期的购买袋生效。',
  );

  const ReminderKind(
    this.title,
    this.switchLabel,
    this.thresholdLabel,
    this.unit,
    this.quickValues,
    this.min,
    this.max,
    this.maxLength,
    this.errorText,
    this.helperText,
  );

  final String title;
  final String switchLabel;
  final String thresholdLabel;
  final String unit;
  final List<int> quickValues;
  final int min;
  final int max;
  final int maxLength;
  final String errorText;
  final String helperText;

  bool enabledOf(ReminderSettings s) => switch (this) {
        ReminderKind.bean => s.beanEnabled,
        ReminderKind.total => s.totalEnabled,
        ReminderKind.opened => s.openedEnabled,
      };

  int valueOf(ReminderSettings s) => switch (this) {
        ReminderKind.bean => s.beanThreshold,
        ReminderKind.total => s.totalThreshold,
        ReminderKind.opened => s.openedDays,
      };

  ReminderSettings apply(ReminderSettings s, {required bool enabled, required int value}) =>
      switch (this) {
        ReminderKind.bean => s.copyWith(beanEnabled: enabled, beanThreshold: value),
        ReminderKind.total => s.copyWith(totalEnabled: enabled, totalThreshold: value),
        ReminderKind.opened => s.copyWith(openedEnabled: enabled, openedDays: value),
      };
}

/// 打开 P19「提醒设置弹层」；保存成功返回 true。
Future<bool?> showReminderSheet(
  BuildContext context,
  ReminderKind kind,
  ReminderSettings current,
) {
  dismissKeyboard();
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => _ReminderSheet(kind: kind, current: current),
  );
}

class _ReminderSheet extends ConsumerStatefulWidget {
  const _ReminderSheet({required this.kind, required this.current});

  final ReminderKind kind;
  final ReminderSettings current;

  @override
  ConsumerState<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends ConsumerState<_ReminderSheet> {
  late bool _enabled;
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _enabled = widget.kind.enabledOf(widget.current);
    _controller = TextEditingController(text: '${widget.kind.valueOf(widget.current)}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setQuick(int value) {
    final text = '$value';
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() => _error = null);
  }

  Future<void> _save() async {
    if (_saving) return;
    dismissKeyboard();
    final kind = widget.kind;
    final parsed = parseIntStrict(_controller.text);
    if (parsed == null || parsed < kind.min || parsed > kind.max) {
      setState(() => _error = kind.errorText);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(settingsRepositoryProvider);
    final revision = ref.read(reminderRevisionProvider.notifier);
    try {
      // 保存前重新读取最新设置，仅合并当前这一项，避免覆盖期间保存的其他项。
      final latest = await repo.getReminderSettings();
      await repo.saveReminderSettings(
        kind.apply(latest, enabled: _enabled, value: parsed),
      );
      // 先递增写入信号（即使弹层已被下滑关闭，设置页行尾也能刷新）。
      revision.state++;
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.show(context, '操作失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final kind = widget.kind;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.9;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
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
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        kind.title,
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
                        padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
                        decoration: BoxDecoration(
                          color: c.card,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.line, width: 1),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                kind.switchLabel,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: c.ink,
                                ),
                              ),
                            ),
                            Switch.adaptive(
                              value: _enabled,
                              activeTrackColor: c.brand,
                              onChanged: (v) => setState(() => _enabled = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      FieldLabel(kind.thresholdLabel),
                      AppInput(
                        controller: _controller,
                        suffixText: kind.unit,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(kind.maxLength),
                        ],
                        onChanged: (_) => setState(() => _error = null),
                      ),
                      FormErrorText(_error),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final value in kind.quickValues) ...[
                            if (value != kind.quickValues.first) const SizedBox(width: 8),
                            Expanded(
                              child: SizedBox(
                                height: 36,
                                child: PeriodPickCell(
                                  label: '$value${kind.unit}',
                                  selected: _controller.text.trim() == '$value',
                                  enabled: true,
                                  onTap: () => _setQuick(value),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        kind.helperText,
                        style: TextStyle(fontSize: 11.5, color: c.muted, height: 1.55),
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
                      label: '保存',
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
    );
  }
}
