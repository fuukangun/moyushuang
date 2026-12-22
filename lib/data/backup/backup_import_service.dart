import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../../core/constants.dart';
import '../db/app_database.dart';
import '../models/bag.dart';
import '../models/bean.dart';
import '../models/brew_plan.dart';
import '../models/drink_log.dart';
import '../models/equipment.dart';
import 'backup_dto.dart';
import 'backup_export_service.dart';
import 'checksum.dart';
import 'merge_engine.dart';
import 'record_validator.dart';

class ImportValidationException implements Exception {
  ImportValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ImportPreview {
  const ImportPreview({
    required this.fileName,
    required this.exportedAtUtc,
    required this.appVersion,
    required this.schemaVersion,
    required this.result,
    required this.local,
    required this.backupData,
  });

  final String fileName;
  final DateTime? exportedAtUtc;
  final String appVersion;
  final int schemaVersion;
  final MergeResult result;
  final LocalSnapshot local;
  final BackupData backupData;
}

class _Envelope {
  const _Envelope({required this.root, required this.data, required this.schemaVersion});
  final Map<String, dynamic> root;
  final Map<String, dynamic> data;
  final int schemaVersion;
}

class BackupImportService {
  BackupImportService(this._db);
  final AppDatabase _db;

  /// 解析并校验外层结构（PRD FR-10 第 2 步）。
  _Envelope _parseEnvelope(String text) {
    dynamic root;
    try {
      root = jsonDecode(text);
    } catch (_) {
      throw ImportValidationException('文件不是有效的 JSON，无法导入');
    }
    if (root is! Map) {
      throw ImportValidationException('文件不是有效的 JSON，无法导入');
    }
    final map = Map<String, dynamic>.from(root);
    if (map['format'] != backupFormat) {
      throw ImportValidationException('这不是磨遇爽的备份文件');
    }
    final version = map['schemaVersion'];
    if (version is! int) {
      throw ImportValidationException('备份版本过旧或不受支持');
    }
    if (version > backupSchemaVersion) {
      throw ImportValidationException('备份来自更高版本，请升级磨遇爽后重试');
    }
    if (version < backupMinSchemaVersion) {
      throw ImportValidationException('备份版本过旧或不受支持');
    }
    final data = map['data'];
    if (data is! Map) {
      throw ImportValidationException('备份数据结构不完整，无法导入');
    }
    final dataMap = Map<String, dynamic>.from(data);
    for (final key in const ['equipment', 'beans', 'bags', 'brewPlans']) {
      if (dataMap[key] is! List) {
        throw ImportValidationException('备份数据结构不完整，无法导入');
      }
    }
    final rawLogs = dataMap['drinkLogs'];
    if (version >= 3) {
      if (rawLogs is! List) {
        throw ImportValidationException('备份数据结构不完整，无法导入');
      }
    } else if (rawLogs != null && rawLogs is! List) {
      throw ImportValidationException('备份数据结构不完整，无法导入');
    }
    final checksum = map['checksum'];
    if (checksum is! String || checksum != checksumOf(dataMap)) {
      throw ImportValidationException('备份文件可能已损坏或被修改，校验未通过');
    }
    return _Envelope(root: map, data: dataMap, schemaVersion: version);
  }

  /// 解析、校验并计算合并预览（只读，不写库）。
  Future<ImportPreview> previewFromBytes(Uint8List bytes, {String? fileName}) async {
    if (bytes.length > maxImportFileBytes) {
      throw ImportValidationException('备份文件过大，无法导入');
    }
    String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } catch (_) {
      throw ImportValidationException('文件不是有效的 JSON，无法导入');
    }
    final envelope = _parseEnvelope(text);
    final backupData = RecordValidator.parseData(
      envelope.data,
      schemaVersion: envelope.schemaVersion,
    );
    final local = await BackupExportService(_db).loadAll();
    final result = MergeEngine().compute(local, backupData);
    final exportedAtRaw = envelope.root['exportedAt'];
    final exportedAt = exportedAtRaw is String ? DateTime.tryParse(exportedAtRaw)?.toUtc() : null;
    final appVersion = envelope.root['appVersion'];
    return ImportPreview(
      fileName: fileName ?? '备份文件',
      exportedAtUtc: exportedAt,
      appVersion: appVersion is String ? appVersion : '',
      schemaVersion: envelope.schemaVersion,
      result: result,
      local: local,
      backupData: backupData,
    );
  }

  /// 在单个事务内应用合并结果（技术方案 5.5.3）。
  Future<void> applyMerge(LocalSnapshot local, MergeResult result) async {
    await _db.transaction((txn) async {
      await _applyTable<Equipment>(
        txn,
        'equipment',
        local.equipment,
        result.equipment,
        (e) => e.id,
        (e) => e.toMap(),
      );
      await _applyTable<Bean>(
        txn,
        'beans',
        local.beans,
        result.beans,
        (e) => e.id,
        (e) => e.toMap(),
      );
      await _applyTable<Bag>(
        txn,
        'bags',
        local.bags,
        result.bags,
        (e) => e.id,
        (e) => e.toMap(),
      );
      await _applyTable<BrewPlan>(
        txn,
        'brew_plans',
        local.brewPlans,
        result.brewPlans,
        (e) => e.id,
        (e) => e.toMap(),
      );
      await _applyTable<DrinkLog>(
        txn,
        'drink_logs',
        local.drinkLogs,
        result.drinkLogs,
        (e) => e.id,
        (e) => e.toMap(),
      );
    });
  }

  Future<void> _applyTable<T>(
    Transaction txn,
    String table,
    Map<String, T> local,
    Map<String, T> finalState,
    String Function(T) idOf,
    Map<String, Object?> Function(T) mapOf,
  ) async {
    for (final entry in finalState.entries) {
      final rec = entry.value;
      final id = idOf(rec);
      final map = mapOf(rec);
      final existing = local[id];
      if (existing == null) {
        await txn.insert(table, map);
      } else if (!_sameMap(mapOf(existing), map)) {
        await txn.update(table, map, where: 'id = ?', whereArgs: [id]);
      }
    }
  }

  bool _sameMap(Map<String, Object?> a, Map<String, Object?> b) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || a[k] != b[k]) return false;
    }
    return true;
  }
}
