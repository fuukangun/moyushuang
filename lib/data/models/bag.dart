import '../../core/constants.dart';
import '../../core/derived.dart';
import '../../core/formatters.dart';

class Bag {
  const Bag({
    required this.id,
    required this.beanId,
    required this.weightGrams,
    required this.priceCents,
    required this.roastDate,
    this.purchaseDate,
    this.purchaseChannel,
    required this.status,
    this.openedDate,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String beanId;
  final int weightGrams;
  final int priceCents;
  final String roastDate;
  final String? purchaseDate;
  final String? purchaseChannel;
  final BagStatus status;
  final String? openedDate;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  String get pricePerGramText => pricePerGramLabel(priceCents, weightGrams);

  Bag copyWith({
    int? weightGrams,
    int? priceCents,
    String? roastDate,
    String? purchaseDate,
    bool clearPurchaseDate = false,
    String? purchaseChannel,
    bool clearPurchaseChannel = false,
    BagStatus? status,
    String? openedDate,
    bool clearOpenedDate = false,
    String? notes,
    bool clearNotes = false,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Bag(
      id: id,
      beanId: beanId,
      weightGrams: weightGrams ?? this.weightGrams,
      priceCents: priceCents ?? this.priceCents,
      roastDate: roastDate ?? this.roastDate,
      purchaseDate: clearPurchaseDate ? null : (purchaseDate ?? this.purchaseDate),
      purchaseChannel: clearPurchaseChannel ? null : (purchaseChannel ?? this.purchaseChannel),
      status: status ?? this.status,
      openedDate: clearOpenedDate ? null : (openedDate ?? this.openedDate),
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'bean_id': beanId,
        'weight_grams': weightGrams,
        'price_cents': priceCents,
        'roast_date': roastDate,
        'purchase_date': purchaseDate,
        'purchase_channel': purchaseChannel,
        'status': status.code,
        'opened_date': openedDate,
        'notes': notes,
        'created_at': utcIso(createdAt),
        'updated_at': utcIso(updatedAt),
        'deleted_at': deletedAt == null ? null : utcIso(deletedAt!),
      };

  factory Bag.fromMap(Map<String, Object?> m) => Bag(
        id: m['id'] as String,
        beanId: m['bean_id'] as String,
        weightGrams: m['weight_grams'] as int,
        priceCents: m['price_cents'] as int,
        roastDate: m['roast_date'] as String,
        purchaseDate: m['purchase_date'] as String?,
        purchaseChannel: m['purchase_channel'] as String?,
        status: BagStatus.fromCode(m['status'] as String?),
        openedDate: m['opened_date'] as String?,
        notes: m['notes'] as String?,
        createdAt: parseUtcIso(m['created_at'] as String),
        updatedAt: parseUtcIso(m['updated_at'] as String),
        deletedAt: m['deleted_at'] == null ? null : parseUtcIso(m['deleted_at'] as String),
      );
}
