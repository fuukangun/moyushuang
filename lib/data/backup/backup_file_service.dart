import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 备份文件的落盘与系统分享（与提篮桥保持一致）。
///
/// 备份写入应用文档目录 `backups/` 下长期保留，再调起 Android 系统分享面板，
/// 用户可直接分享到微信、QQ、文件传输助手等，也可在面板中选择保存到文件。
class BackupFileService {
  Future<File> writeBackupFile(String fileName, List<int> bytes) async {
    final dir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(dir.path, 'backups'));
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }
    final file = File(p.join(backupDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> shareBackup(File file, {required String subject}) async {
    await Share.shareXFiles(
      [XFile(file.path)],
      subject: subject,
    );
  }
}
