import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../models/bag.dart';
import '../models/bean.dart';
import '../models/brew_plan.dart';
import '../models/drink_log.dart';
import '../models/equipment.dart';
import 'backup_dto.dart';

/// 逐条校验备份记录（PRD 6.9 第 2–5 步）；非法记录跳过并计数。
class RecordValidator {
  /// [schemaVersion] 为备份文件版本：v4 起 `beans[].isFavorite` 必填布尔，
  /// v2 / v3 缺省按 `false`；任何版本出现非布尔值该条豆款均非法。
  static BackupData parseData(
    Map<String, dynamic> data, {
    int schemaVersion = backupSchemaVersion,
  }) {
    final equipment = <Equipment>[];
    var invalidEquipment = 0;
    for (final raw in (data['equipment'] as List)) {
      try {
        if (raw is! Map) throw const FormatException('equipment item');
        equipment.add(parseEquipment(Map<String, dynamic>.from(raw)));
      } catch (_) {
        invalidEquipment++;
      }
    }

    final beans = <Bean>[];
    var invalidBeans = 0;
    for (final raw in (data['beans'] as List)) {
      try {
        if (raw is! Map) throw const FormatException('bean item');
        beans.add(parseBean(Map<String, dynamic>.from(raw), schemaVersion: schemaVersion));
      } catch (_) {
        invalidBeans++;
      }
    }

    final bags = <Bag>[];
    var invalidBags = 0;
    for (final raw in (data['bags'] as List)) {
      try {
        if (raw is! Map) throw const FormatException('bag item');
        bags.add(parseBag(Map<String, dynamic>.from(raw)));
      } catch (_) {
        invalidBags++;
      }
    }

    final plans = <BrewPlan>[];
    var invalidPlans = 0;
    for (final raw in (data['brewPlans'] as List)) {
      try {
        if (raw is! Map) throw const FormatException('plan item');
        plans.add(parsePlan(Map<String, dynamic>.from(raw)));
      } catch (_) {
        invalidPlans++;
      }
    }

    final logs = <DrinkLog>[];
    var invalidLogs = 0;
    final rawLogs = data['drinkLogs'];
    if (rawLogs is List) {
      for (final raw in rawLogs) {
        try {
          if (raw is! Map) throw const FormatException('drinkLog item');
          logs.add(parseDrinkLog(Map<String, dynamic>.from(raw), schemaVersion: schemaVersion));
        } catch (_) {
          invalidLogs++;
        }
      }
    }

    return BackupData(
      equipment: equipment,
      beans: beans,
      bags: bags,
      brewPlans: plans,
      drinkLogs: logs,
      invalidEquipment: invalidEquipment,
      invalidBeans: invalidBeans,
      invalidBags: invalidBags,
      invalidPlans: invalidPlans,
      invalidDrinkLogs: invalidLogs,
    );
  }

  static String _reqId(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is! String || v.isEmpty) throw FormatException(k);
    return v;
  }

  static String _reqText(Map<String, dynamic> m, String k, int max) {
    final v = m[k];
    if (v is! String) throw FormatException(k);
    final t = v.trim();
    if (t.isEmpty || v.length > max) throw FormatException(k);
    return v;
  }

  static String? _optText(Map<String, dynamic> m, String k, int max) {
    final v = m[k];
    if (v == null) return null;
    if (v is! String || v.length > max) throw FormatException(k);
    return v;
  }

  static int _reqInt(Map<String, dynamic> m, String k, int min, int max) {
    final v = m[k];
    if (v is! int || v < min || v > max) throw FormatException(k);
    return v;
  }

  static int? _optInt(Map<String, dynamic> m, String k, int min, int max) {
    final v = m[k];
    if (v == null) return null;
    if (v is! int || v < min || v > max) throw FormatException(k);
    return v;
  }

  static bool _reqBool(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is! bool) throw FormatException(k);
    return v;
  }

  static final RegExp _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final RegExp _isoRe =
      RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$');

  static String? _optDate(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v == null) return null;
    if (v is! String || !_dateRe.hasMatch(v) || parseYmd(v) == null) throw FormatException(k);
    return v;
  }

  static String _reqDate(Map<String, dynamic> m, String k) {
    final v = _optDate(m, k);
    if (v == null) throw FormatException(k);
    return v;
  }

  static DateTime _reqTime(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is! String || !_isoRe.hasMatch(v)) throw FormatException(k);
    final dt = DateTime.tryParse(v);
    if (dt == null) throw FormatException(k);
    return dt.toUtc();
  }

  static DateTime? _optTime(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v == null) return null;
    return _reqTime(m, k);
  }

  static int? _optDoseTenths(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v == null) return null;
    if (v is! num || v is bool) throw FormatException(k);
    final tenths = (v * 10).round();
    if ((tenths / 10 - v).abs() > 1e-9) throw FormatException(k);
    if (tenths < Limits.doseTenthsMin || tenths > Limits.doseTenthsMax) {
      throw FormatException(k);
    }
    return tenths;
  }

  static Equipment parseEquipment(Map<String, dynamic> m) {
    final type = EquipmentType.tryFromCode(m['type'] as String?);
    if (type == null) throw const FormatException('type');
    final id = _reqId(m, 'id');
    final name = _reqText(m, 'name', Limits.equipmentName);
    FilterType? filterType;
    final rawFilterType = m['filterType'];
    if (type == EquipmentType.filter) {
      filterType = FilterType.tryFromCode(rawFilterType as String?);
      if (filterType == null) throw const FormatException('filterType');
    } else {
      if (rawFilterType != null) throw const FormatException('filterType');
    }
    final notes = _optText(m, 'notes', Limits.equipmentNotes);
    final createdAt = _reqTime(m, 'createdAt');
    final updatedAt = _reqTime(m, 'updatedAt');
    final deletedAt = _optTime(m, 'deletedAt');
    return Equipment(
      id: id,
      type: type,
      name: name,
      filterType: filterType,
      notes: notes,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );
  }

  static Bean parseBean(
    Map<String, dynamic> m, {
    int schemaVersion = backupSchemaVersion,
  }) {
    final id = _reqId(m, 'id');
    final name = _reqText(m, 'name', Limits.beanName);
    final roaster = _reqText(m, 'roaster', Limits.roaster);
    final variety = _reqText(m, 'variety', Limits.variety);
    final origin = _optText(m, 'origin', Limits.origin);
    final estate = _optText(m, 'estate', Limits.estate);
    final altitude = _optText(m, 'altitude', Limits.altitude);
    final station = _optText(m, 'station', Limits.station);
    final process = _reqText(m, 'process', Limits.process);
    final roastLevel = RoastLevel.tryFromCode(m['roastLevel'] as String?);
    if (roastLevel == null) throw const FormatException('roastLevel');
    final flavorNotes = _reqText(m, 'flavorNotes', Limits.flavorNotes);
    final rawRepurchase = m['repurchase'];
    Repurchase? repurchase;
    if (rawRepurchase != null) {
      repurchase = Repurchase.tryFromCode(rawRepurchase as String?);
      if (repurchase == null) throw const FormatException('repurchase');
    }
    // isFavorite：区分「缺失」与「显式 null」；v4 必填，v2 / v3 缺失按 false。
    final bool isFavorite;
    if (!m.containsKey('isFavorite')) {
      if (schemaVersion >= 4) throw const FormatException('isFavorite');
      isFavorite = false;
    } else {
      final rawFavorite = m['isFavorite'];
      if (rawFavorite is! bool) throw const FormatException('isFavorite');
      isFavorite = rawFavorite;
    }
    final createdAt = _reqTime(m, 'createdAt');
    final updatedAt = _reqTime(m, 'updatedAt');
    final deletedAt = _optTime(m, 'deletedAt');
    return Bean(
      id: id,
      name: name,
      roaster: roaster,
      variety: variety,
      origin: origin,
      estate: estate,
      altitude: altitude,
      station: station,
      process: process,
      roastLevel: roastLevel,
      flavorNotes: flavorNotes,
      repurchase: repurchase,
      isFavorite: isFavorite,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );
  }

  static Bag parseBag(Map<String, dynamic> m) {
    final id = _reqId(m, 'id');
    final beanId = _reqId(m, 'beanId');
    final weightGrams = _reqInt(m, 'weightGrams', Limits.weightMin, Limits.weightMax);
    final priceCents = _reqInt(m, 'priceCents', Limits.priceCentsMin, Limits.priceCentsMax);
    final roastDate = _reqDate(m, 'roastDate');
    final purchaseDate = _optDate(m, 'purchaseDate');
    final rawChannel = m['purchaseChannel'];
    String? purchaseChannel;
    if (rawChannel != null) {
      if (rawChannel is! String || !purchaseChannels.contains(rawChannel)) {
        throw const FormatException('purchaseChannel');
      }
      purchaseChannel = rawChannel;
    }
    final status = BagStatus.tryFromCode(m['status'] as String?);
    if (status == null) throw const FormatException('status');
    final openedDate = _optDate(m, 'openedDate');
    final notes = _optText(m, 'notes', Limits.bagNotes);
    final createdAt = _reqTime(m, 'createdAt');
    final updatedAt = _reqTime(m, 'updatedAt');
    final deletedAt = _optTime(m, 'deletedAt');
    return Bag(
      id: id,
      beanId: beanId,
      weightGrams: weightGrams,
      priceCents: priceCents,
      roastDate: roastDate,
      purchaseDate: purchaseDate,
      purchaseChannel: purchaseChannel,
      status: status,
      openedDate: openedDate,
      notes: notes,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );
  }

  /// [schemaVersion]：v5 起 `bagId` 必填（字符串或 null）；v2–v4 忽略该字段按 null。
  static DrinkLog parseDrinkLog(
    Map<String, dynamic> m, {
    int schemaVersion = backupSchemaVersion,
  }) {
    final id = _reqId(m, 'id');
    final beanId = _reqId(m, 'beanId');
    String? bagId;
    if (schemaVersion >= 5) {
      if (!m.containsKey('bagId')) throw const FormatException('bagId');
      final rawBagId = m['bagId'];
      if (rawBagId != null && rawBagId is! String) throw const FormatException('bagId');
      bagId = rawBagId as String?;
    }
    final drunkDate = _reqDate(m, 'drunkDate');
    final grams = _reqInt(m, 'grams', Limits.drinkGramsMin, Limits.drinkGramsMax);
    final createdAt = _reqTime(m, 'createdAt');
    final updatedAt = _reqTime(m, 'updatedAt');
    final deletedAt = _optTime(m, 'deletedAt');
    return DrinkLog(
      id: id,
      beanId: beanId,
      bagId: bagId,
      drunkDate: drunkDate,
      grams: grams,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );
  }

  static BrewPlan parsePlan(Map<String, dynamic> m) {
    final id = _reqId(m, 'id');
    final beanId = _reqId(m, 'beanId');
    final name = _reqText(m, 'name', Limits.planName);
    final method = m['method'];
    if (method != 'pourOver') throw const FormatException('method');
    final filterEquipmentId = _reqId(m, 'filterEquipmentId');
    String? grinderEquipmentId;
    final rawGrinder = m['grinderEquipmentId'];
    if (rawGrinder != null) {
      if (rawGrinder is! String || rawGrinder.isEmpty) {
        throw const FormatException('grinderEquipmentId');
      }
      grinderEquipmentId = rawGrinder;
    }
    final grindSetting = _reqText(m, 'grindSetting', Limits.grindSetting);
    final doseTenths = _optDoseTenths(m, 'doseGrams');
    final waterMl = _optInt(m, 'waterMl', Limits.waterMin, Limits.waterMax);
    final waterTempC = _optInt(m, 'waterTempC', Limits.tempMin, Limits.tempMax);
    final totalTimeSeconds = _optInt(m, 'totalTimeSeconds', Limits.timeMin, Limits.timeMax);
    final steps = _optText(m, 'steps', Limits.planText);
    final notes = _optText(m, 'notes', Limits.planText);
    final isCurrent = _reqBool(m, 'isCurrent');
    final createdAt = _reqTime(m, 'createdAt');
    final updatedAt = _reqTime(m, 'updatedAt');
    final deletedAt = _optTime(m, 'deletedAt');
    return BrewPlan(
      id: id,
      beanId: beanId,
      name: name,
      method: 'pourOver',
      filterEquipmentId: filterEquipmentId,
      grinderEquipmentId: grinderEquipmentId,
      grindSetting: grindSetting,
      doseTenths: doseTenths,
      waterMl: waterMl,
      waterTempC: waterTempC,
      totalTimeSeconds: totalTimeSeconds,
      steps: steps,
      notes: notes,
      isCurrent: isCurrent,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );
  }
}
