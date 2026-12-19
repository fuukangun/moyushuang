import 'package:flutter/services.dart';

/// 价格输入格式化：只允许数字和一个小数点，整数最多 6 位、小数最多 2 位。
///
/// 非法字符会被直接忽略（例如字母、第二个小数点、第三位小数），
/// 粘贴「¥ 1,280.00」这类文本时也会清洗为合法金额。
class PriceInputFormatter extends TextInputFormatter {
  const PriceInputFormatter({
    this.maxIntegerDigits = 6,
    this.maxDecimalDigits = 2,
  });

  final int maxIntegerDigits;
  final int maxDecimalDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    final cursor = newValue.selection.baseOffset;
    final buffer = StringBuffer();
    var seenDot = false;
    var intDigits = 0;
    var fracDigits = 0;
    var removedBeforeCursor = 0;

    for (var i = 0; i < raw.length; i++) {
      final ch = raw.codeUnitAt(i);
      final beforeCursor = cursor < 0 || i < cursor;
      if (ch == 0x2E) {
        // '.'：只允许一个小数点，且前面必须有数字。
        if (seenDot || intDigits == 0) {
          if (beforeCursor) removedBeforeCursor++;
          continue;
        }
        seenDot = true;
        buffer.writeCharCode(ch);
      } else if (ch >= 0x30 && ch <= 0x39) {
        if (!seenDot) {
          if (intDigits >= maxIntegerDigits) {
            if (beforeCursor) removedBeforeCursor++;
            continue;
          }
          intDigits++;
        } else {
          if (fracDigits >= maxDecimalDigits) {
            if (beforeCursor) removedBeforeCursor++;
            continue;
          }
          fracDigits++;
        }
        buffer.writeCharCode(ch);
      } else {
        if (beforeCursor) removedBeforeCursor++;
      }
    }

    final text = buffer.toString();
    if (text == raw) return newValue;

    final offset = cursor < 0
        ? text.length
        : (cursor - removedBeforeCursor).clamp(0, text.length);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
