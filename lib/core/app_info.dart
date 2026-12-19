import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'constants.dart';

/// 读取构建版本号，失败时回退到常量。
Future<String> loadAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    if (info.version.isNotEmpty) return info.version;
  } catch (_) {
    // 插件不可用时回退
  }
  return appVersion;
}

/// 备份 device 字段（仅留档，失败返回 null 或 unknown）。
Future<Map<String, dynamic>?> loadDeviceInfo() async {
  try {
    final info = await DeviceInfoPlugin().androidInfo;
    return {
      'platform': 'android',
      'model': info.model.isNotEmpty ? info.model : 'unknown',
      'osVersion': info.version.release.isNotEmpty ? info.version.release : 'unknown',
    };
  } catch (_) {
    return null;
  }
}
