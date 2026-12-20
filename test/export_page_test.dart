import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/data/backup/backup_export_service.dart';
import 'package:moyushuang/data/backup/backup_file_service.dart';
import 'package:moyushuang/data/backup/merge_engine.dart';
import 'package:moyushuang/data/models/stats.dart';
import 'package:moyushuang/state/providers.dart';
import 'package:moyushuang/ui/pages/export_page.dart';

const _fileName = 'moyushuang-backup-20261219-223000.json';
final _bytes = Uint8List.fromList('{"format":"moyushuang-backup"}'.codeUnits);

class _FakeExportService implements BackupExportService {
  @override
  Future<ExportSummary> summary() async => const ExportSummary(
        equipmentCount: 1,
        beanCount: 1,
        bagCount: 1,
        planCount: 0,
        drinkLogCount: 3,
      );

  @override
  Future<LocalSnapshot> loadAll() => throw UnimplementedError();

  @override
  Future<ExportResult> buildBackup({
    required String appVersion,
    Map<String, dynamic>? device,
    DateTime? now,
  }) async {
    return ExportResult(fileName: _fileName, jsonText: '{}', bytes: _bytes);
  }
}

class _FakeBackupFileService extends BackupFileService {
  String? writtenName;
  List<int>? writtenBytes;
  String? sharedPath;
  String? sharedSubject;
  bool fail = false;

  @override
  Future<File> writeBackupFile(String fileName, List<int> bytes) async {
    if (fail) throw const FileSystemException('disk full');
    writtenName = fileName;
    writtenBytes = bytes;
    return File('/tmp/fake-backups/$fileName');
  }

  @override
  Future<void> shareBackup(File file, {required String subject}) async {
    if (fail) throw StateError('share failed');
    sharedPath = file.path;
    sharedSubject = subject;
  }
}

void main() {
  testWidgets('导出备份写入备份目录后调起系统分享（可分享到微信）', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeFile = _FakeBackupFileService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          exportServiceProvider.overrideWithValue(_FakeExportService()),
          exportSummaryProvider.overrideWith((ref) async => const ExportSummary(
                equipmentCount: 1,
                beanCount: 1,
                bagCount: 1,
                planCount: 0,
                drinkLogCount: 3,
              )),
          backupFileServiceProvider.overrideWithValue(fakeFile),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ExportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('导出备份文件'), findsOneWidget);
    expect(
      find.text('导出一份包含全部装备、豆款、购买袋、冲煮方案与饮用记录的备份文件，换手机时在新手机导入即可恢复。'),
      findsOneWidget,
    );
    expect(find.text('饮用记录'), findsOneWidget);
    expect(find.text('3 条'), findsOneWidget);
    expect(find.textContaining('moyushuang-backup v3'), findsOneWidget);

    // 导出流程会读取版本/设备信息（真实平台异步），需在 runAsync 中等待完成
    await tester.runAsync(() async {
      await tester.tap(find.text('导出备份文件'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(fakeFile.writtenName, _fileName);
    expect(fakeFile.writtenBytes, _bytes);
    expect(fakeFile.sharedPath, '/tmp/fake-backups/$_fileName');
    expect(fakeFile.sharedSubject, '磨遇爽备份文件');
    expect(find.text('已生成备份文件 $_fileName'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('导出失败时提示重试', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeFile = _FakeBackupFileService()..fail = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          exportServiceProvider.overrideWithValue(_FakeExportService()),
          exportSummaryProvider.overrideWith((ref) async => const ExportSummary(
                equipmentCount: 1,
                beanCount: 1,
                bagCount: 1,
                planCount: 0,
                drinkLogCount: 3,
              )),
          backupFileServiceProvider.overrideWithValue(fakeFile),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ExportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await tester.tap(find.text('导出备份文件'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('导出失败，请重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
