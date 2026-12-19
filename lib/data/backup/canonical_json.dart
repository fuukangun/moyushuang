import 'dart:convert';

/// Canonical JSON 编码（PRD 6.8 / 技术方案 5.3）。
///
/// - 对象键按 Unicode 码点升序；
/// - 数组保持顺序；
/// - 无多余空白；
/// - 数字最短十进制，整数不带 `.0`，不输出指数形式。
class DoseGrams {
  const DoseGrams(this.tenths);
  final int tenths;
}

String canonicalJson(Object? value) {
  final out = StringBuffer();
  _writeCanonical(value, out);
  return out.toString();
}

void _writeCanonical(Object? v, StringBuffer out) {
  if (v == null) {
    out.write('null');
    return;
  }
  if (v is bool) {
    out.write(v ? 'true' : 'false');
    return;
  }
  if (v is int) {
    out.write(v.toString());
    return;
  }
  if (v is DoseGrams) {
    final t = v.tenths;
    if (t % 10 == 0) {
      out.write('${t ~/ 10}');
    } else {
      out.write('${t ~/ 10}.${t % 10}');
    }
    return;
  }
  if (v is double) {
    if (!v.isFinite) {
      throw ArgumentError('Non-finite number is not allowed in canonical JSON');
    }
    if (v == v.roundToDouble() && v.abs() < 1e15) {
      out.write(v.toInt().toString());
    } else {
      var s = v.toString();
      if (s.contains('e') || s.contains('E')) {
        // 本格式数值范围较小，不会走到这里；兜底展开为普通十进制。
        s = v.toStringAsFixed(10).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
      }
      out.write(s);
    }
    return;
  }
  if (v is String) {
    out.write(jsonEncode(v));
    return;
  }
  if (v is List) {
    out.write('[');
    for (var i = 0; i < v.length; i++) {
      if (i > 0) out.write(',');
      _writeCanonical(v[i], out);
    }
    out.write(']');
    return;
  }
  if (v is Map) {
    final keys = v.keys.map((k) => k.toString()).toList()..sort();
    out.write('{');
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) out.write(',');
      out.write(jsonEncode(keys[i]));
      out.write(':');
      _writeCanonical(v[keys[i]], out);
    }
    out.write('}');
    return;
  }
  throw ArgumentError('Unsupported canonical type: ${v.runtimeType}');
}
