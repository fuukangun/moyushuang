import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'canonical_json.dart';

/// 对 `data` 计算 `sha256:<64hex>`。
String checksumOf(Map<String, dynamic> data) {
  final bytes = utf8.encode(canonicalJson(data));
  final digest = sha256.convert(bytes).toString();
  return 'sha256:$digest';
}
