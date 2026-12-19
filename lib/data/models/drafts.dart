import '../../core/constants.dart';

class BeanDraft {
  const BeanDraft({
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
  });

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
}

class BagDraft {
  const BagDraft({
    required this.weightGrams,
    required this.priceCents,
    required this.roastDate,
    this.purchaseDate,
    this.purchaseChannel,
    required this.status,
    this.openedDate,
    this.notes,
  });

  final int weightGrams;
  final int priceCents;
  final String roastDate;
  final String? purchaseDate;
  final String? purchaseChannel;
  final BagStatus status;
  final String? openedDate;
  final String? notes;
}

class PlanDraft {
  const PlanDraft({
    required this.name,
    required this.filterEquipmentId,
    this.grinderEquipmentId,
    required this.grindSetting,
    this.doseTenths,
    this.waterMl,
    this.waterTempC,
    this.totalTimeSeconds,
    this.steps,
    this.notes,
  });

  final String name;
  final String filterEquipmentId;
  final String? grinderEquipmentId;
  final String grindSetting;
  final int? doseTenths;
  final int? waterMl;
  final int? waterTempC;
  final int? totalTimeSeconds;
  final String? steps;
  final String? notes;
}
