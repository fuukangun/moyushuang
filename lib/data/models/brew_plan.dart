import '../../core/derived.dart';
import '../../core/formatters.dart';

class BrewPlan {
  const BrewPlan({
    required this.id,
    required this.beanId,
    required this.name,
    this.method = 'pourOver',
    required this.filterEquipmentId,
    this.grinderEquipmentId,
    required this.grindSetting,
    this.doseTenths,
    this.waterMl,
    this.waterTempC,
    this.totalTimeSeconds,
    this.steps,
    this.notes,
    required this.isCurrent,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String beanId;
  final String name;
  final String method;
  final String filterEquipmentId;
  final String? grinderEquipmentId;
  final String grindSetting;
  final int? doseTenths;
  final int? waterMl;
  final int? waterTempC;
  final int? totalTimeSeconds;
  final String? steps;
  final String? notes;
  final bool isCurrent;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  String? get ratioText => ratioLabel(doseTenths, waterMl);

  BrewPlan copyWith({
    String? name,
    String? filterEquipmentId,
    String? grinderEquipmentId,
    bool clearGrinderEquipmentId = false,
    String? grindSetting,
    int? doseTenths,
    bool clearDoseTenths = false,
    int? waterMl,
    bool clearWaterMl = false,
    int? waterTempC,
    bool clearWaterTempC = false,
    int? totalTimeSeconds,
    bool clearTotalTimeSeconds = false,
    String? steps,
    bool clearSteps = false,
    String? notes,
    bool clearNotes = false,
    bool? isCurrent,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return BrewPlan(
      id: id,
      beanId: beanId,
      name: name ?? this.name,
      method: method,
      filterEquipmentId: filterEquipmentId ?? this.filterEquipmentId,
      grinderEquipmentId:
          clearGrinderEquipmentId ? null : (grinderEquipmentId ?? this.grinderEquipmentId),
      grindSetting: grindSetting ?? this.grindSetting,
      doseTenths: clearDoseTenths ? null : (doseTenths ?? this.doseTenths),
      waterMl: clearWaterMl ? null : (waterMl ?? this.waterMl),
      waterTempC: clearWaterTempC ? null : (waterTempC ?? this.waterTempC),
      totalTimeSeconds:
          clearTotalTimeSeconds ? null : (totalTimeSeconds ?? this.totalTimeSeconds),
      steps: clearSteps ? null : (steps ?? this.steps),
      notes: clearNotes ? null : (notes ?? this.notes),
      isCurrent: isCurrent ?? this.isCurrent,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'bean_id': beanId,
        'name': name,
        'method': method,
        'filter_equipment_id': filterEquipmentId,
        'grinder_equipment_id': grinderEquipmentId,
        'grind_setting': grindSetting,
        'dose_tenths': doseTenths,
        'water_ml': waterMl,
        'water_temp_c': waterTempC,
        'total_time_seconds': totalTimeSeconds,
        'steps': steps,
        'notes': notes,
        'is_current': isCurrent ? 1 : 0,
        'created_at': utcIso(createdAt),
        'updated_at': utcIso(updatedAt),
        'deleted_at': deletedAt == null ? null : utcIso(deletedAt!),
      };

  factory BrewPlan.fromMap(Map<String, Object?> m) => BrewPlan(
        id: m['id'] as String,
        beanId: m['bean_id'] as String,
        name: m['name'] as String,
        method: (m['method'] as String?) ?? 'pourOver',
        filterEquipmentId: m['filter_equipment_id'] as String,
        grinderEquipmentId: m['grinder_equipment_id'] as String?,
        grindSetting: m['grind_setting'] as String,
        doseTenths: m['dose_tenths'] as int?,
        waterMl: m['water_ml'] as int?,
        waterTempC: m['water_temp_c'] as int?,
        totalTimeSeconds: m['total_time_seconds'] as int?,
        steps: m['steps'] as String?,
        notes: m['notes'] as String?,
        isCurrent: (m['is_current'] as int? ?? 0) == 1,
        createdAt: parseUtcIso(m['created_at'] as String),
        updatedAt: parseUtcIso(m['updated_at'] as String),
        deletedAt: m['deleted_at'] == null ? null : parseUtcIso(m['deleted_at'] as String),
      );
}
