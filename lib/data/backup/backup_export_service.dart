import 'dart:convert';
import 'dart:typed_data';

import '../../core/formatters.dart';
import '../db/app_database.dart';
import '../models/bag.dart';
import '../models/bean.dart';
import '../models/brew_plan.dart';
import '../models/drink_log.dart';
import '../models/equipment.dart';
import '../models/stats.dart';
import 'backup_dto.dart';
import 'checksum.dart';
import 'merge_engine.dart';

class ExportResult {
  const ExportResult({
    required this.fileName,
    required this.jsonText,
    required this.bytes,
  });

  final String fileName;
  final String jsonText;
  final Uint8List bytes;
}

class BackupExportService {
  BackupExportService(this._db);
  final AppDatabase _db;

  Future<ExportSummary> summary() async {
    Future<int> count(String table) async {
      final rows = await _db.db.rawQuery(
        'SELECT COUNT(*) AS c FROM $table WHERE deleted_at IS NULL',
      );
      return (rows.first['c'] as int?) ?? 0;
    }

    return ExportSummary(
      equipmentCount: await count('equipment'),
      beanCount: await count('beans'),
      bagCount: await count('bags'),
      planCount: await count('brew_plans'),
      drinkLogCount: await count('drink_logs'),
    );
  }

  /// 读取全部记录（含软删除），组装为内存快照。
  Future<LocalSnapshot> loadAll() async {
    final eqRows = await _db.db.query('equipment', orderBy: 'created_at ASC, id ASC');
    final beanRows = await _db.db.query('beans', orderBy: 'created_at ASC, id ASC');
    final bagRows = await _db.db.query('bags', orderBy: 'created_at ASC, id ASC');
    final planRows = await _db.db.query('brew_plans', orderBy: 'created_at ASC, id ASC');
    final logRows = await _db.db.query('drink_logs', orderBy: 'created_at ASC, id ASC');
    final equipment = <String, Equipment>{};
    for (final r in eqRows) {
      final e = Equipment.fromMap(r);
      equipment[e.id] = e;
    }
    final beans = <String, Bean>{};
    for (final r in beanRows) {
      final b = Bean.fromMap(r);
      beans[b.id] = b;
    }
    final bags = <String, Bag>{};
    for (final r in bagRows) {
      final b = Bag.fromMap(r);
      bags[b.id] = b;
    }
    final plans = <String, BrewPlan>{};
    for (final r in planRows) {
      final p = BrewPlan.fromMap(r);
      plans[p.id] = p;
    }
    final logs = <String, DrinkLog>{};
    for (final r in logRows) {
      final l = DrinkLog.fromMap(r);
      logs[l.id] = l;
    }
    return LocalSnapshot(
      equipment: equipment,
      beans: beans,
      bags: bags,
      brewPlans: plans,
      drinkLogs: logs,
    );
  }

  /// 生成备份文本（纯计算，不接触文件系统）。
  Future<ExportResult> buildBackup({
    required String appVersion,
    Map<String, dynamic>? device,
    DateTime? now,
  }) async {
    final snapshot = await loadAll();
    final data = buildDataMap(
      equipment: snapshot.equipment.values.toList(),
      beans: snapshot.beans.values.toList(),
      bags: snapshot.bags.values.toList(),
      brewPlans: snapshot.brewPlans.values.toList(),
      drinkLogs: snapshot.drinkLogs.values.toList(),
    );
    final checksum = checksumOf(data);
    final exportedAt = (now ?? DateTime.now()).toUtc();
    final doc = buildBackupDocument(
      appVersion: appVersion,
      exportedAtUtc: exportedAt,
      device: device,
      data: data,
      checksum: checksum,
    );
    final text = const JsonEncoder.withIndent('  ').convert(doc);
    // 重新解析并复算校验和，确保输出文本合法。
    final reparsed = jsonDecode(text);
    if (reparsed is! Map<String, dynamic>) {
      throw StateError('Backup document is not a JSON object');
    }
    final reparsedData = reparsed['data'];
    if (reparsedData is! Map<String, dynamic>) {
      throw StateError('Backup data is not a JSON object');
    }
    if (checksumOf(reparsedData) != checksum) {
      throw StateError('Backup checksum verification failed');
    }
    final localNow = exportedAt.toLocal();
    final fileName = 'moyushuang-backup-${backupTimestamp(localNow)}.json';
    return ExportResult(
      fileName: fileName,
      jsonText: text,
      bytes: Uint8List.fromList(utf8.encode(text)),
    );
  }
}
