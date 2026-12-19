import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/derived.dart';
import '../../core/formatters.dart';
import '../../core/validators.dart';
import '../../data/models/bag.dart';
import '../../data/models/bean.dart';
import '../../data/models/bean_detail.dart';
import '../../data/models/brew_plan.dart';
import '../../data/models/drafts.dart';
import '../../data/models/equipment.dart';

/// 豆款表单控制器（P04 新建豆款 / P06 编辑豆款）。
class BeanFormController extends ChangeNotifier {
  final name = TextEditingController();
  final roaster = TextEditingController();
  final variety = TextEditingController();
  final origin = TextEditingController();
  final estate = TextEditingController();
  final altitude = TextEditingController();
  final station = TextEditingController();
  final flavorNotes = TextEditingController();

  String? selectedProcess;
  RoastLevel? roastLevel;
  Repurchase? repurchase;

  String _snapshot = '';

  BeanFormController() {
    _attach();
    markClean();
  }

  void _attach() {
    for (final c in [name, roaster, variety, origin, estate, altitude, station, flavorNotes]) {
      c.addListener(notifyListeners);
    }
  }

  String get processValue => selectedProcess ?? '';

  void selectProcess(String? value) {
    selectedProcess = value;
    notifyListeners();
  }

  void setRoastLevel(RoastLevel? value) {
    roastLevel = value;
    notifyListeners();
  }

  void setRepurchase(Repurchase? value) {
    repurchase = value;
    notifyListeners();
  }

  void loadFrom(Bean b) {
    name.text = b.name;
    roaster.text = b.roaster;
    variety.text = b.variety;
    origin.text = b.origin ?? '';
    estate.text = b.estate ?? '';
    altitude.text = b.altitude ?? '';
    station.text = b.station ?? '';
    flavorNotes.text = b.flavorNotes;
    selectedProcess = normalizeProcessOption(b.process);
    roastLevel = b.roastLevel;
    repurchase = b.repurchase;
    markClean();
    notifyListeners();
  }

  Map<String, String> validate() {
    final errors = <String, String>{};
    void put(String key, String? err) {
      if (err != null) errors[key] = err;
    }

    put('name', validateBeanName(name.text));
    put('roaster', validateRoaster(roaster.text));
    put('variety', validateVariety(variety.text));
    put('origin', validateOrigin(origin.text));
    put('estate', validateEstate(estate.text));
    put('altitude', validateAltitude(altitude.text));
    put('station', validateStation(station.text));
    if (selectedProcess == null) {
      errors['process'] = '请选择处理法';
    }
    if (roastLevel == null) {
      errors['roastLevel'] = '请选择烘焙程度';
    }
    put('flavorNotes', validateFlavorNotes(flavorNotes.text));
    return errors;
  }

  BeanDraft toDraft() {
    return BeanDraft(
      name: name.text,
      roaster: roaster.text,
      variety: variety.text,
      origin: origin.text,
      estate: estate.text,
      altitude: altitude.text,
      station: station.text,
      process: processValue,
      roastLevel: roastLevel!,
      flavorNotes: flavorNotes.text,
      repurchase: repurchase,
    );
  }

  String get _signature => [
        name.text,
        roaster.text,
        variety.text,
        origin.text,
        estate.text,
        altitude.text,
        station.text,
        flavorNotes.text,
        selectedProcess ?? '',
        roastLevel?.code ?? '',
        repurchase?.code ?? '',
      ].join('\u001F');

  bool get isDirty => _signature != _snapshot;

  void markClean() => _snapshot = _signature;

  @override
  void dispose() {
    for (final c in [name, roaster, variety, origin, estate, altitude, station, flavorNotes]) {
      c.removeListener(notifyListeners);
      c.dispose();
    }
    super.dispose();
  }
}

/// 购买袋表单控制器（P04 首袋 / 本袋 / P05 编辑购买袋）。
class BagFormController extends ChangeNotifier {
  final weight = TextEditingController();
  final price = TextEditingController();
  final notes = TextEditingController();

  String? roastDate;
  String? purchaseDate;
  String? purchaseChannel;
  BagStatus status = BagStatus.unopened;
  String? openedDate;

  String _snapshot = '';

  BagFormController({bool isNew = true}) {
    for (final c in [weight, price, notes]) {
      c.addListener(notifyListeners);
    }
    if (isNew) {
      purchaseDate = todayYmd();
    }
    markClean();
  }

  void loadFrom(Bag b) {
    weight.text = '${b.weightGrams}';
    price.text = formatMoneyPlain(b.priceCents);
    notes.text = b.notes ?? '';
    roastDate = b.roastDate;
    purchaseDate = b.purchaseDate;
    purchaseChannel = b.purchaseChannel;
    status = b.status;
    openedDate = b.openedDate;
    markClean();
    notifyListeners();
  }

  void setPriceText(String raw) {
    final clean = sanitizeMoneyInput(raw);
    // 输入框 formatter 已保证文本合法时不再重设，避免光标被强制移到末尾。
    if (clean == price.text) return;
    price.value = TextEditingValue(
      text: clean,
      selection: TextSelection.collapsed(offset: clean.length),
    );
  }

  void setRoastDate(String? v) {
    roastDate = v;
    notifyListeners();
  }

  void setPurchaseDate(String? v) {
    purchaseDate = v;
    notifyListeners();
  }

  void setChannel(String? v) {
    purchaseChannel = v;
    notifyListeners();
  }

  void setOpenedDate(String? v) {
    openedDate = v;
    notifyListeners();
  }

  void setStatus(BagStatus v) {
    if (v == BagStatus.drinking && (openedDate == null || openedDate!.isEmpty)) {
      openedDate = todayYmd();
    }
    status = v;
    notifyListeners();
  }

  String get pricePerGramText {
    final cents = parseMoneyToCents(price.text);
    final grams = parseIntStrict(weight.text);
    return pricePerGramLabel(cents, grams);
  }

  Map<String, String> validate() {
    final errors = <String, String>{};
    void put(String key, String? err) {
      if (err != null) errors[key] = err;
    }

    put('weight', validateWeight(weight.text));
    put('price', validatePrice(price.text));
    put('roastDate', validateRoastDate(roastDate));
    put('purchaseDate', validateOptionalDate(purchaseDate, '购买日期'));
    put('openedDate', validateOptionalDate(openedDate, '开袋日期'));
    put('notes', validateBagNotes(notes.text));
    return errors;
  }

  BagDraft toDraft() {
    return BagDraft(
      weightGrams: parseIntStrict(weight.text)!,
      priceCents: parseMoneyToCents(price.text)!,
      roastDate: roastDate!,
      purchaseDate: (purchaseDate == null || purchaseDate!.isEmpty) ? null : purchaseDate,
      purchaseChannel: purchaseChannel,
      status: status,
      openedDate: (openedDate == null || openedDate!.isEmpty) ? null : openedDate,
      notes: notes.text,
    );
  }

  String get _signature => [
        weight.text,
        price.text,
        notes.text,
        roastDate ?? '',
        purchaseDate ?? '',
        purchaseChannel ?? '',
        status.code,
        openedDate ?? '',
      ].join('\u001F');

  bool get isDirty => _signature != _snapshot;

  void markClean() => _snapshot = _signature;

  @override
  void dispose() {
    for (final c in [weight, price, notes]) {
      c.removeListener(notifyListeners);
      c.dispose();
    }
    super.dispose();
  }
}

/// 冲煮方案表单控制器（P07）。
class PlanFormController extends ChangeNotifier {
  final name = TextEditingController();
  final grind = TextEditingController();
  final dose = TextEditingController();
  final water = TextEditingController();
  final temp = TextEditingController();
  final steps = TextEditingController();
  final notes = TextEditingController();

  String? filterEquipmentId;
  String? filterName;
  FilterType? filterType;
  String? grinderEquipmentId;
  String? grinderName;

  String _snapshot = '';

  PlanFormController() {
    for (final c in [name, grind, dose, water, temp, steps, notes]) {
      c.addListener(notifyListeners);
    }
    markClean();
  }

  void loadFrom(PlanView view) {
    final p = view.plan;
    name.text = p.name;
    grind.text = p.grindSetting;
    dose.text = p.doseTenths == null ? '' : doseTenthsLabel(p.doseTenths);
    water.text = p.waterMl == null ? '' : '${p.waterMl}';
    temp.text = p.waterTempC == null ? '' : '${p.waterTempC}';
    steps.text = p.steps ?? '';
    notes.text = p.notes ?? '';
    filterEquipmentId = p.filterEquipmentId;
    filterName = view.filterName;
    filterType = view.filterType;
    grinderEquipmentId = p.grinderEquipmentId;
    grinderName = view.grinderName;
    markClean();
    notifyListeners();
  }

  void setFilter({required String id, required String name, required FilterType? type}) {
    filterEquipmentId = id;
    filterName = name;
    filterType = type;
    notifyListeners();
  }

  void setGrinder({String? id, String? name}) {
    grinderEquipmentId = id;
    grinderName = name;
    notifyListeners();
  }

  String get ratioText {
    final (tenths, doseErr) = parseDoseField(dose.text);
    final (waterMl, waterErr) = parseWaterField(water.text);
    if (doseErr != null || waterErr != null) return '—';
    return ratioLabel(tenths, waterMl) ?? '—';
  }

  Map<String, String> validate() {
    final errors = <String, String>{};
    void put(String key, String? err) {
      if (err != null) errors[key] = err;
    }

    put('name', validatePlanName(name.text));
    if (filterEquipmentId == null || filterEquipmentId!.isEmpty) {
      errors['filter'] = '请选择滤杯';
    }
    put('grind', validateGrindSetting(grind.text));
    final (_, doseErr) = parseDoseField(dose.text);
    put('dose', doseErr);
    final (_, waterErr) = parseWaterField(water.text);
    put('water', waterErr);
    final (_, tempErr) = parseTempField(temp.text);
    put('temp', tempErr);
    put('steps', validatePlanSteps(steps.text));
    put('notes', validatePlanNotes(notes.text));
    return errors;
  }

  PlanDraft toDraft() {
    final (doseTenths, _) = parseDoseField(dose.text);
    final (waterMl, _) = parseWaterField(water.text);
    final (tempC, _) = parseTempField(temp.text);
    return PlanDraft(
      name: name.text,
      filterEquipmentId: filterEquipmentId!,
      grinderEquipmentId: grinderEquipmentId,
      grindSetting: grind.text,
      doseTenths: doseTenths,
      waterMl: waterMl,
      waterTempC: tempC,
      steps: steps.text,
      notes: notes.text,
    );
  }

  String get _signature => [
        name.text,
        grind.text,
        dose.text,
        water.text,
        temp.text,
        steps.text,
        notes.text,
        filterEquipmentId ?? '',
        grinderEquipmentId ?? '',
      ].join('\u001F');

  bool get isDirty => _signature != _snapshot;

  void markClean() => _snapshot = _signature;

  @override
  void dispose() {
    for (final c in [name, grind, dose, water, temp, steps, notes]) {
      c.removeListener(notifyListeners);
      c.dispose();
    }
    super.dispose();
  }
}

/// 装备表单控制器（P15）。
class EquipmentFormController extends ChangeNotifier {
  final name = TextEditingController();
  final notes = TextEditingController();

  EquipmentType type;
  FilterType? filterType;
  final bool isEdit;
  final bool typeLocked;

  String _snapshot = '';

  EquipmentFormController({
    this.type = EquipmentType.filter,
    this.isEdit = false,
    this.typeLocked = false,
  }) {
    name.addListener(notifyListeners);
    notes.addListener(notifyListeners);
    markClean();
  }

  void loadFrom(Equipment e) {
    name.text = e.name;
    notes.text = e.notes ?? '';
    type = e.type;
    filterType = e.filterType;
    markClean();
    notifyListeners();
  }

  void setType(EquipmentType value) {
    if (typeLocked || isEdit) return;
    type = value;
    if (value == EquipmentType.grinder) {
      filterType = null;
    }
    notifyListeners();
  }

  void setFilterType(FilterType? value) {
    filterType = value;
    notifyListeners();
  }

  Map<String, String> validate() {
    final errors = <String, String>{};
    void put(String key, String? err) {
      if (err != null) errors[key] = err;
    }

    put('name', validateEquipmentName(name.text));
    if (type == EquipmentType.filter && filterType == null) {
      errors['filterType'] = '请选择滤杯类型';
    }
    put('notes', validateEquipmentNotes(notes.text));
    return errors;
  }

  String get _signature => [
        name.text,
        notes.text,
        type.code,
        filterType?.code ?? '',
      ].join('\u001F');

  bool get isDirty => _signature != _snapshot;

  void markClean() => _snapshot = _signature;

  @override
  void dispose() {
    name.removeListener(notifyListeners);
    notes.removeListener(notifyListeners);
    name.dispose();
    notes.dispose();
    super.dispose();
  }
}

/// 校验错误 Key 常量（用于滚动定位首个错误字段）。
class FieldKeys {
  static const name = 'name';
  static const roaster = 'roaster';
  static const variety = 'variety';
  static const origin = 'origin';
  static const estate = 'estate';
  static const altitude = 'altitude';
  static const station = 'station';
  static const process = 'process';
  static const roastLevel = 'roastLevel';
  static const flavorNotes = 'flavorNotes';
  static const weight = 'weight';
  static const price = 'price';
  static const roastDate = 'roastDate';
  static const purchaseDate = 'purchaseDate';
  static const openedDate = 'openedDate';
  static const notes = 'notes';
  static const filter = 'filter';
  static const grind = 'grind';
  static const dose = 'dose';
  static const water = 'water';
  static const temp = 'temp';
  static const steps = 'steps';
  static const filterType = 'filterType';
}

/// 方案编辑时用于读取当前方案的辅助（避免未使用导入）。
BrewPlan? planOf(PlanView? view) => view?.plan;
