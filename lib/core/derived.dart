/// 派生计算：克价、粉水比、最大余数法（PRD 5.7 / 技术方案 4.8）。
library;

/// 克价（分/g），四舍五入；输入非法返回 null。
int? pricePerGramCents(int? priceCents, int? weightGrams) {
  if (priceCents == null || weightGrams == null) return null;
  if (weightGrams <= 0 || priceCents <= 0) return null;
  return (priceCents / weightGrams).round();
}

/// 克价展示：`¥0.64/g`；无效返回 `—`。
String pricePerGramLabel(int? priceCents, int? weightGrams) {
  final cents = pricePerGramCents(priceCents, weightGrams);
  if (cents == null) return '—';
  return '¥${(cents / 100).toStringAsFixed(2)}/g';
}

/// 平均克价展示：当月花费 ÷ 当月克数。
String averagePricePerGramLabel(int totalCents, int totalGrams) {
  if (totalGrams <= 0 || totalCents <= 0) return '—';
  final cents = (totalCents / totalGrams).round();
  return '¥${(cents / 100).toStringAsFixed(2)}/g';
}

/// 粉水比：`1:N`，保留一位小数，整数省略小数；任一为空或非法返回 null。
String? ratioLabel(int? doseTenths, int? waterMl) {
  if (doseTenths == null || waterMl == null || doseTenths <= 0 || waterMl <= 0) {
    return null;
  }
  final n = (waterMl * 10 / (doseTenths / 10)).round() / 10;
  final text = n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(1);
  return '1:$text';
}

/// 最大余数法：百分比合计恒为 100。
List<int> largestRemainder(List<int> counts) {
  final total = counts.fold<int>(0, (a, b) => a + b);
  if (total == 0) return List.filled(counts.length, 0);
  final raw = counts.map((c) => c * 100 / total).toList();
  final floors = raw.map((x) => x.floor()).toList();
  var remain = 100 - floors.fold<int>(0, (a, b) => a + b);
  final order = List.generate(counts.length, (i) => i)
    ..sort((a, b) {
      final cmp = (raw[b] - raw[b].floor()).compareTo(raw[a] - raw[a].floor());
      return cmp != 0 ? cmp : a.compareTo(b);
    });
  for (var i = 0; i < remain; i++) {
    floors[order[i]]++;
  }
  return floors;
}

/// 粉量（0.1g 整数）→ 展示文本：`15` 或 `15.5`。
String doseTenthsLabel(int? tenths) {
  if (tenths == null) return '—';
  if (tenths % 10 == 0) return '${tenths ~/ 10}';
  return '${tenths ~/ 10}.${tenths % 10}';
}

/// 粉量克数 → 0.1g 整数（四舍五入）。
int gramsToTenths(num grams) => (grams * 10).round();
