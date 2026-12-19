import '../../core/constants.dart';
import '../../core/formatters.dart';

class Equipment {
  const Equipment({
    required this.id,
    required this.type,
    required this.name,
    this.filterType,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final EquipmentType type;
  final String name;
  final FilterType? filterType;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isFilter => type == EquipmentType.filter;
  bool get isGrinder => type == EquipmentType.grinder;
  bool get isDeleted => deletedAt != null;

  Equipment copyWith({
    String? name,
    FilterType? filterType,
    bool clearFilterType = false,
    String? notes,
    bool clearNotes = false,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Equipment(
      id: id,
      type: type,
      name: name ?? this.name,
      filterType: clearFilterType ? null : (filterType ?? this.filterType),
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.code,
        'name': name,
        'filter_type': filterType?.code,
        'notes': notes,
        'created_at': utcIso(createdAt),
        'updated_at': utcIso(updatedAt),
        'deleted_at': deletedAt == null ? null : utcIso(deletedAt!),
      };

  factory Equipment.fromMap(Map<String, Object?> m) => Equipment(
        id: m['id'] as String,
        type: EquipmentType.fromCode(m['type'] as String?),
        name: m['name'] as String,
        filterType: FilterType.tryFromCode(m['filter_type'] as String?),
        notes: m['notes'] as String?,
        createdAt: parseUtcIso(m['created_at'] as String),
        updatedAt: parseUtcIso(m['updated_at'] as String),
        deletedAt: m['deleted_at'] == null ? null : parseUtcIso(m['deleted_at'] as String),
      );
}
