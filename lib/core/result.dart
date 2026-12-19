import '../data/models/bean.dart';

/// 领域异常与操作结果。
class DuplicateBeanException implements Exception {
  DuplicateBeanException(this.existing);
  final Bean existing;

  @override
  String toString() => 'DuplicateBeanException(${existing.name} · ${existing.roaster})';
}

class DuplicateEquipmentException implements Exception {
  DuplicateEquipmentException(this.typeLabel);
  final String typeLabel;

  @override
  String toString() => 'DuplicateEquipmentException($typeLabel)';
}

class EquipmentInUseException implements Exception {
  EquipmentInUseException(this.equipmentName, this.referenceCount);
  final String equipmentName;
  final int referenceCount;

  @override
  String toString() => 'EquipmentInUseException($equipmentName, $referenceCount)';
}

class ValidationException implements Exception {
  ValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SaveFailedException implements Exception {
  @override
  String toString() => 'SaveFailedException';
}
