/// 日期、时间、金额与时长格式化。
library;

String _two(int n) => n.toString().padLeft(2, '0');

/// 本地日期 → `yyyy-MM-dd`。
String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

String todayYmd() => ymd(DateTime.now());

/// `yyyy-MM-dd` → 本地零点日期；非法返回 null。
DateTime? parseYmd(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final dt = DateTime(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return dt;
}

/// 纯日期合法性且不晚于今天。
bool isValidYmd(String? s, {bool notFuture = true}) {
  final d = parseYmd(s);
  if (d == null) return false;
  if (!notFuture) return true;
  final today = DateTime.now();
  final todayDate = DateTime(today.year, today.month, today.day);
  return !d.isAfter(todayDate);
}

/// UTC 时间点 → 数据库存储字符串（UTC ISO 8601，毫秒精度）。
String utcIso(DateTime d) {
  final utc = DateTime.fromMillisecondsSinceEpoch(d.toUtc().millisecondsSinceEpoch, isUtc: true);
  return utc.toIso8601String();
}

DateTime parseUtcIso(String s) => DateTime.parse(s).toUtc();

/// UTC 时间点 → 备份文件中的本地时区偏移 ISO 8601（毫秒非零时保留）。
String localIsoWithOffset(DateTime d) {
  final local = d.toLocal();
  final ms = local.millisecond;
  final base = '${local.year.toString().padLeft(4, '0')}-${_two(local.month)}-${_two(local.day)}'
      'T${_two(local.hour)}:${_two(local.minute)}:${_two(local.second)}'
      '${ms == 0 ? '' : '.${ms.toString().padLeft(3, '0')}'}';
  final offset = local.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final absMin = offset.inMinutes.abs();
  return '$base$sign${_two(absMin ~/ 60)}:${_two(absMin % 60)}';
}

/// 金额（分）→ `¥128.00`。
String formatMoney(int cents) => '¥${(cents / 100).toStringAsFixed(2)}';

/// 金额（分）→ `128.00`（不带符号）。
String formatMoneyPlain(int cents) => (cents / 100).toStringAsFixed(2);

/// 金额（分）→ 输入框文本，带千分位：`1,280.00`。
String formatMoneyInput(int cents) {
  final plain = formatMoneyPlain(cents);
  final parts = plain.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
    buf.write(intPart[i]);
  }
  return '${buf.toString()}.${parts[1]}';
}

/// 总秒数 → `2:30`；0 显示 `0:00`。
String formatDuration(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${_two(s)}';
}

/// 月份 → `2026年12月`。
String formatMonthCn(DateTime month) => '${month.year}年${month.month}月';

/// 月份 → 下月（纯日期）。
DateTime nextMonth(DateTime month) => DateTime(month.year, month.month + 1, 1);

/// 月份 → 上月（纯日期）。
DateTime prevMonth(DateTime month) => DateTime(month.year, month.month - 1, 1);

/// 月份起止纯日期：`[YYYY-MM-01, 下月 YYYY-MM-01)`。
(String start, String end) monthRange(DateTime month) {
  final start = DateTime(month.year, month.month, 1);
  final end = DateTime(month.year, month.month + 1, 1);
  return (ymd(start), ymd(end));
}

/// 备份文件名时间戳：`YYYYMMDD-HHmmss`（本地时间）。
String backupTimestamp(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}${_two(local.month)}${_two(local.day)}-'
    '${_two(local.hour)}${_two(local.minute)}${_two(local.second)}';

/// 备份导出时间展示：本地 `yyyy-MM-dd HH:mm`。
String formatLocalDateTime(DateTime utc) {
  final local = utc.toLocal();
  return '${ymd(local)} ${_two(local.hour)}:${_two(local.minute)}';
}

/// 清洗输入为最多两位小数的金额文本（用于价格输入框）。
String sanitizeMoneyInput(String raw) {
  var s = raw.replaceAll(RegExp(r'[^0-9.]'), '');
  final firstDot = s.indexOf('.');
  if (firstDot >= 0) {
    final head = s.substring(0, firstDot);
    final tail = s.substring(firstDot + 1).replaceAll('.', '');
    s = '$head.${tail.length > 2 ? tail.substring(0, 2) : tail}';
  }
  return s;
}

/// 金额文本（元，可含逗号）→ 分；非法返回 null。
int? parseMoneyToCents(String raw) {
  final s = raw.replaceAll(',', '').trim();
  if (s.isEmpty) return null;
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final yuan = int.tryParse(parts[0]);
  if (yuan == null) return null;
  var frac = 0;
  if (parts.length > 1) {
    final f = parts[1];
    frac = int.parse(f.length == 1 ? '${f}0' : f);
  }
  return yuan * 100 + frac;
}

/// 整数文本解析，失败返回 null。
int? parseIntStrict(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  if (!RegExp(r'^\d+$').hasMatch(s)) return null;
  return int.tryParse(s);
}

/// `2026-12-01` → `12月1日开封`；空 / 非法 → `开封日期未知`。
String bagOpenedLabel(String? openedDate) {
  final d = parseYmd(openedDate);
  if (d == null) return '开封日期未知';
  return '${d.month}月${d.day}日开封';
}

/// `200g 袋 · 12月1日开封` / `200g 袋 · 开封日期未知`（P20 主文案）。
String bagOptionMainLabel(int weightGrams, String? openedDate) =>
    '${weightGrams}g 袋 · ${bagOpenedLabel(openedDate)}';

/// `200g 袋 · 12月1日开封 · 剩 10g`（P17 字段已选）。
String bagFieldLabel({required int weightGrams, String? openedDate, required int remaining}) =>
    '${bagOptionMainLabel(weightGrams, openedDate)} · 剩 ${remaining}g';

/// `200g 袋 · 12月1日开封（已不可用）`（P17 字段原袋不可用）。
String bagUnavailableFieldLabel({required int weightGrams, String? openedDate}) =>
    '${bagOptionMainLabel(weightGrams, openedDate)}（已不可用）';

/// 粉量文本（g，最多一位小数）→ 0.1g 整数；格式非法返回 null。
int? parseDoseTenths(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  if (!RegExp(r'^\d+(\.\d)?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final whole = int.tryParse(parts[0]);
  if (whole == null) return null;
  final frac = parts.length > 1 ? int.parse(parts[1]) : 0;
  return whole * 10 + frac;
}
