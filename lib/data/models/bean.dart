import '../../core/constants.dart';
import '../../core/formatters.dart';

class Bean {
  const Bean({
    required this.id,
    required this.name,
    required this.roaster,
    required this.variety,
    this.origin,
    this.estate,
    this.altitude,
    this.station,
    required this.process,
    required this.roastLevel,
    required this.flavorNotes,
    this.repurchase,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final String roaster;
  final String variety;
  final String? origin;
  final String? estate;
  final String? altitude;
  final String? station;
  final String process;
  final RoastLevel roastLevel;
  final String flavorNotes;
  final Repurchase? repurchase;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  String get displayTitle => '$name · $roaster';

  Bean copyWith({
    String? name,
    String? roaster,
    String? variety,
    String? origin,
    bool clearOrigin = false,
    String? estate,
    bool clearEstate = false,
    String? altitude,
    bool clearAltitude = false,
    String? station,
    bool clearStation = false,
    String? process,
    RoastLevel? roastLevel,
    String? flavorNotes,
    Repurchase? repurchase,
    bool clearRepurchase = false,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Bean(
      id: id,
      name: name ?? this.name,
      roaster: roaster ?? this.roaster,
      variety: variety ?? this.variety,
      origin: clearOrigin ? null : (origin ?? this.origin),
      estate: clearEstate ? null : (estate ?? this.estate),
      altitude: clearAltitude ? null : (altitude ?? this.altitude),
      station: clearStation ? null : (station ?? this.station),
      process: process ?? this.process,
      roastLevel: roastLevel ?? this.roastLevel,
      flavorNotes: flavorNotes ?? this.flavorNotes,
      repurchase: clearRepurchase ? null : (repurchase ?? this.repurchase),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'roaster': roaster,
        'variety': variety,
        'origin': origin,
        'estate': estate,
        'altitude': altitude,
        'station': station,
        'process': process,
        'roast_level': roastLevel.code,
        'flavor_notes': flavorNotes,
        'repurchase': repurchase?.code,
        'created_at': utcIso(createdAt),
        'updated_at': utcIso(updatedAt),
        'deleted_at': deletedAt == null ? null : utcIso(deletedAt!),
      };

  factory Bean.fromMap(Map<String, Object?> m) => Bean(
        id: m['id'] as String,
        name: m['name'] as String,
        roaster: m['roaster'] as String,
        variety: m['variety'] as String,
        origin: m['origin'] as String?,
        estate: m['estate'] as String?,
        altitude: m['altitude'] as String?,
        station: m['station'] as String?,
        process: m['process'] as String,
        roastLevel: RoastLevel.tryFromCode(m['roast_level'] as String?) ?? RoastLevel.medium,
        flavorNotes: m['flavor_notes'] as String,
        repurchase: Repurchase.tryFromCode(m['repurchase'] as String?),
        createdAt: parseUtcIso(m['created_at'] as String),
        updatedAt: parseUtcIso(m['updated_at'] as String),
        deletedAt: m['deleted_at'] == null ? null : parseUtcIso(m['deleted_at'] as String),
      );
}
