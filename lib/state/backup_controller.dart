import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/backup/backup_import_service.dart';
import 'providers.dart';

class ImportState {
  const ImportState({this.preview, this.applied = false, this.loading = false, this.error});

  final ImportPreview? preview;
  final bool applied;
  final bool loading;
  final String? error;
}

class ImportController extends StateNotifier<ImportState> {
  ImportController(this._service) : super(const ImportState());

  final BackupImportService _service;

  /// 调起文件选择器并计算合并预览；用户取消返回 null；校验失败抛出 [ImportValidationException]。
  Future<ImportPreview?> pickAndPreview() async {
    state = const ImportState(loading: true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        state = const ImportState();
        return null;
      }
      final file = result.files.first;
      Uint8List? bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null) {
        throw ImportValidationException('无法读取所选文件，请重试');
      }
      final preview = await _service.previewFromBytes(bytes, fileName: file.name);
      state = ImportState(preview: preview);
      return preview;
    } on ImportValidationException catch (e) {
      state = ImportState(error: e.message);
      rethrow;
    } catch (_) {
      const msg = '无法读取所选文件，请重试';
      state = const ImportState(error: msg);
      throw ImportValidationException(msg);
    }
  }

  /// 确认导入：单事务写入；失败抛出异常并保留预览状态。
  Future<void> confirmImport() async {
    final preview = state.preview;
    if (preview == null) return;
    state = ImportState(preview: preview, loading: true);
    try {
      await _service.applyMerge(preview.local, preview.result);
      state = ImportState(preview: preview, applied: true);
    } catch (_) {
      state = ImportState(preview: preview, error: '导入失败，本机数据未改变');
      rethrow;
    }
  }

  void reset() {
    state = const ImportState();
  }
}

final importControllerProvider =
    StateNotifierProvider<ImportController, ImportState>((ref) {
  return ImportController(ref.watch(importServiceProvider));
});
