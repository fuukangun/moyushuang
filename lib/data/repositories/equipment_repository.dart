import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/normalize.dart';
import '../../core/result.dart';
import '../db/app_database.dart';
import '../models/equipment.dart';
import 'package:uuid/uuid.dart';

class EquipmentUsage {
  const EquipmentUsage({required this.equipment, required this.usageCount});
  final Equipment equipment;
  final int usageCount;
}

class EquipmentRepository {
  EquipmentRepository(this._db);
  final AppDatabase _db;

  static const _uuid = Uuid();

  Future<List<Equipment>> listValid({EquipmentType? type}) async {
    final rows = await _db.db.query(
      'equipment',
      where: type == null ? 'deleted_at IS NULL' : 'deleted_at IS NULL AND type = ?',
      whereArgs: type == null ? null : [type.code],
      orderBy: 'name COLLATE NOCASE ASC, created_at ASC',
    );
    return rows.map(Equipment.fromMap).toList();
  }

  Future<Equipment?> findById(String id) async {
    final rows = await _db.db.query('equipment', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Equipment.fromMap(rows.first);
  }

  Future<int> usageCount(String id) async {
    final rows = await _db.db.rawQuery(
      'SELECT COUNT(*) AS c FROM brew_plans WHERE deleted_at IS NULL '
      'AND (filter_equipment_id = ? OR grinder_equipment_id = ?)',
      [id, id],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<List<EquipmentUsage>> listValidWithUsage() async {
    final list = await listValid();
    final result = <EquipmentUsage>[];
    for (final e in list) {
      result.add(EquipmentUsage(equipment: e, usageCount: await usageCount(e.id)));
    }
    return result;
  }

  Future<Map<String, int>> validCountsByType() async {
    final rows = await _db.db.rawQuery(
      'SELECT type, COUNT(*) AS c FROM equipment WHERE deleted_at IS NULL GROUP BY type',
    );
    final map = <String, int>{'filter': 0, 'grinder': 0};
    for (final r in rows) {
      map[r['type'] as String] = (r['c'] as int?) ?? 0;
    }
    return map;
  }

  Future<Equipment> create({
    required EquipmentType type,
    required String name,
    FilterType? filterType,
    String? notes,
  }) async {
    return _db.transaction((txn) async {
      final valid = await txn.query(
        'equipment',
        where: 'deleted_at IS NULL AND type = ?',
        whereArgs: [type.code],
      );
      final key = equipmentKey(type.code, name);
      for (final row in valid) {
        final e = Equipment.fromMap(row);
        if (equipmentKey(e.type.code, e.name) == key) {
          throw DuplicateEquipmentException(type.label);
        }
      }
      final now = DateTime.now().toUtc();
      final equipment = Equipment(
        id: _uuid.v4(),
        type: type,
        name: name.trim(),
        filterType: type == EquipmentType.filter ? filterType : null,
        notes: _blankToNull(notes),
        createdAt: now,
        updatedAt: now,
      );
      await txn.insert('equipment', equipment.toMap());
      return equipment;
    });
  }

  Future<Equipment> update({
    required String id,
    required String name,
    FilterType? filterType,
    String? notes,
  }) async {
    return _db.transaction((txn) async {
      final rows = await txn.query('equipment', where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) throw ValidationException('装备不存在');
      final current = Equipment.fromMap(rows.first);
      final valid = await txn.query(
        'equipment',
        where: 'deleted_at IS NULL AND type = ?',
        whereArgs: [current.type.code],
      );
      final key = equipmentKey(current.type.code, name);
      for (final row in valid) {
        final e = Equipment.fromMap(row);
        if (e.id != id && equipmentKey(e.type.code, e.name) == key) {
          throw DuplicateEquipmentException(current.type.label);
        }
      }
      final updated = Equipment(
        id: current.id,
        type: current.type,
        name: name.trim(),
        filterType: current.type == EquipmentType.filter ? filterType : null,
        notes: _blankToNull(notes),
        createdAt: current.createdAt,
        updatedAt: DateTime.now().toUtc(),
        deletedAt: current.deletedAt,
      );
      await txn.update('equipment', updated.toMap(), where: 'id = ?', whereArgs: [id]);
      return updated;
    });
  }

  /// 被有效方案引用时抛出 [EquipmentInUseException]。
  Future<void> delete(String id) async {
    await _db.transaction((txn) async {
      final rows = await txn.query('equipment', where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return;
      final current = Equipment.fromMap(rows.first);
      if (current.deletedAt != null) return;
      final countRows = await txn.rawQuery(
        'SELECT COUNT(*) AS c FROM brew_plans WHERE deleted_at IS NULL '
        'AND (filter_equipment_id = ? OR grinder_equipment_id = ?)',
        [id, id],
      );
      final count = (countRows.first['c'] as int?) ?? 0;
      if (count > 0) {
        throw EquipmentInUseException(current.name, count);
      }
      final now = DateTime.now().toUtc();
      await txn.update(
        'equipment',
        {'deleted_at': utcIso(now), 'updated_at': utcIso(now)},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  String? _blankToNull(String? v) {
    if (v == null) return null;
    final s = v.trim();
    return s.isEmpty ? null : s;
  }
}
