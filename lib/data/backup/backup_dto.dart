import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../models/bag.dart';
import '../models/bean.dart';
import '../models/brew_plan.dart';
import '../models/drink_log.dart';
import '../models/equipment.dart';

/// 备份数据结构（解析后）与模型 → 备份 JSON 映射。
class BackupData {
  const BackupData({
    required this.equipment,
    required this.beans,
    required this.bags,
    required this.brewPlans,
    this.drinkLogs = const [],
    this.invalidEquipment = 0,
    this.invalidBeans = 0,
    this.invalidBags = 0,
    this.invalidPlans = 0,
    this.invalidDrinkLogs = 0,
  });

  final List<Equipment> equipment;
  final List<Bean> beans;
  final List<Bag> bags;
  final List<BrewPlan> brewPlans;
  final List<DrinkLog> drinkLogs;
  final int invalidEquipment;
  final int invalidBeans;
  final int invalidBags;
  final int invalidPlans;
  final int invalidDrinkLogs;

  int get invalidTotal =>
      invalidEquipment + invalidBeans + invalidBags + invalidPlans + invalidDrinkLogs;
}

Map<String, dynamic> equipmentToBackupJson(Equipment e) => {
      'id': e.id,
      'type': e.type.code,
      'name': e.name,
      'filterType': e.filterType?.code,
      'notes': e.notes,
      'createdAt': localIsoWithOffset(e.createdAt),
      'updatedAt': localIsoWithOffset(e.updatedAt),
      'deletedAt': e.deletedAt == null ? null : localIsoWithOffset(e.deletedAt!),
    };

Map<String, dynamic> beanToBackupJson(Bean b) => {
      'id': b.id,
      'name': b.name,
      'roaster': b.roaster,
      'variety': b.variety,
      'origin': b.origin,
      'estate': b.estate,
      'altitude': b.altitude,
      'station': b.station,
      'process': b.process,
      'roastLevel': b.roastLevel.code,
      'flavorNotes': b.flavorNotes,
      'repurchase': b.repurchase?.code,
      'isFavorite': b.isFavorite,
      'createdAt': localIsoWithOffset(b.createdAt),
      'updatedAt': localIsoWithOffset(b.updatedAt),
      'deletedAt': b.deletedAt == null ? null : localIsoWithOffset(b.deletedAt!),
    };

Map<String, dynamic> bagToBackupJson(Bag b) => {
      'id': b.id,
      'beanId': b.beanId,
      'weightGrams': b.weightGrams,
      'priceCents': b.priceCents,
      'roastDate': b.roastDate,
      'purchaseDate': b.purchaseDate,
      'purchaseChannel': b.purchaseChannel,
      'status': b.status.code,
      'openedDate': b.openedDate,
      'notes': b.notes,
      'createdAt': localIsoWithOffset(b.createdAt),
      'updatedAt': localIsoWithOffset(b.updatedAt),
      'deletedAt': b.deletedAt == null ? null : localIsoWithOffset(b.deletedAt!),
    };

Map<String, dynamic> planToBackupJson(BrewPlan p) => {
      'id': p.id,
      'beanId': p.beanId,
      'name': p.name,
      'method': p.method,
      'filterEquipmentId': p.filterEquipmentId,
      'grinderEquipmentId': p.grinderEquipmentId,
      'grindSetting': p.grindSetting,
      'doseGrams': p.doseTenths == null
          ? null
          : (p.doseTenths! % 10 == 0 ? p.doseTenths! ~/ 10 : p.doseTenths! / 10),
      'waterMl': p.waterMl,
      'waterTempC': p.waterTempC,
      'totalTimeSeconds': p.totalTimeSeconds,
      'steps': p.steps,
      'notes': p.notes,
      'isCurrent': p.isCurrent,
      'createdAt': localIsoWithOffset(p.createdAt),
      'updatedAt': localIsoWithOffset(p.updatedAt),
      'deletedAt': p.deletedAt == null ? null : localIsoWithOffset(p.deletedAt!),
    };

Map<String, dynamic> drinkLogToBackupJson(DrinkLog d) => {
      'id': d.id,
      'beanId': d.beanId,
      'bagId': d.bagId,
      'drunkDate': d.drunkDate,
      'grams': d.grams,
      'createdAt': localIsoWithOffset(d.createdAt),
      'updatedAt': localIsoWithOffset(d.updatedAt),
      'deletedAt': d.deletedAt == null ? null : localIsoWithOffset(d.deletedAt!),
    };

Map<String, dynamic> buildDataMap({
  required List<Equipment> equipment,
  required List<Bean> beans,
  required List<Bag> bags,
  required List<BrewPlan> brewPlans,
  required List<DrinkLog> drinkLogs,
}) =>
    {
      'equipment': equipment.map(equipmentToBackupJson).toList(),
      'beans': beans.map(beanToBackupJson).toList(),
      'bags': bags.map(bagToBackupJson).toList(),
      'brewPlans': brewPlans.map(planToBackupJson).toList(),
      'drinkLogs': drinkLogs.map(drinkLogToBackupJson).toList(),
    };

Map<String, dynamic> buildBackupDocument({
  required String appVersion,
  required DateTime exportedAtUtc,
  Map<String, dynamic>? device,
  required Map<String, dynamic> data,
  required String checksum,
}) =>
    {
      'format': backupFormat,
      'schemaVersion': backupSchemaVersion,
      'appVersion': appVersion,
      'exportedAt': localIsoWithOffset(exportedAtUtc),
      'device': device,
      'data': data,
      'checksum': checksum,
    };
