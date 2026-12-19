/// 唯一性键的规范化规则（PRD 5.7）。
library;

String normalize(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

String beanKey(String name, String roaster) =>
    '${normalize(name)}\u001F${normalize(roaster)}';

String equipmentKey(String type, String name) => '$type\u001F${normalize(name)}';

String planKey(String beanId, String name) => '$beanId\u001F${normalize(name)}';
