import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/data/backup/backup_dto.dart';
import 'package:moyushuang/data/backup/merge_engine.dart';
import 'package:moyushuang/data/backup/record_validator.dart';
import 'package:moyushuang/data/models/bag.dart';
import 'package:moyushuang/data/models/bean.dart';
import 'package:moyushuang/data/models/drink_log.dart';

final _t0 = DateTime.utc(2026, 12, 1, 8);
DateTime _t(int minutes) => _t0.add(Duration(minutes: minutes));

Bean _bean(String id, {int updated = 0, int? deleted}) => Bean(
      id: id,
      name: '豆 $id',
      roaster: '某某烘焙',
      variety: '原生种',
      process: '日晒',
      roastLevel: RoastLevel.light,
      flavorNotes: '柑橘',
      repurchase: Repurchase.yes,
      createdAt: _t0,
      updatedAt: _t(updated),
      deletedAt: deleted == null ? null : _t(deleted),
    );

Bag _bag(String id, String beanId, {int updated = 0, int? deleted}) => Bag(
      id: id,
      beanId: beanId,
      weightGrams: 200,
      priceCents: 12800,
      roastDate: '2026-12-01',
      purchaseDate: '2026-12-05',
      purchaseChannel: '淘宝',
      status: BagStatus.drinking,
      openedDate: '2026-12-06',
      createdAt: _t0,
      updatedAt: _t(updated),
      deletedAt: deleted == null ? null : _t(deleted),
    );

DrinkLog _log(
  String id,
  String beanId, {
  String? bagId,
  int grams = 15,
  int updated = 0,
}) =>
    DrinkLog(
      id: id,
      beanId: beanId,
      bagId: bagId,
      drunkDate: '2026-12-20',
      grams: grams,
      createdAt: _t0,
      updatedAt: _t(updated),
    );

Map<String, dynamic> _logJson({
  String id = 'l1',
  String beanId = 'b1',
  Object? bagId = 'bagA',
  bool includeBagId = true,
}) =>
    {
      'id': id,
      'beanId': beanId,
      if (includeBagId) 'bagId': bagId,
      'drunkDate': '2026-12-20',
      'grams': 15,
      'createdAt': '2026-12-20T08:00:00+08:00',
      'updatedAt': '2026-12-20T08:00:00+08:00',
      'deletedAt': null,
    };

LocalSnapshot _emptyLocal() => const LocalSnapshot(
      equipment: {},
      beans: {},
      bags: {},
      brewPlans: {},
      drinkLogs: {},
    );

void main() {
  group('备份 v5 记录校验', () {
    test('v5 bagId 必填：string|null 合法，缺失或非字符串抛 FormatException', () {
      expect(RecordValidator.parseDrinkLog(_logJson(bagId: 'bagA'), schemaVersion: 5).bagId, 'bagA');
      expect(RecordValidator.parseDrinkLog(_logJson(bagId: null), schemaVersion: 5).bagId, isNull);
      expect(
        () => RecordValidator.parseDrinkLog(_logJson(includeBagId: false), schemaVersion: 5),
        throwsFormatException,
      );
      expect(
        () => RecordValidator.parseDrinkLog(_logJson(bagId: 123), schemaVersion: 5),
        throwsFormatException,
      );
      expect(
        () => RecordValidator.parseDrinkLog(_logJson(bagId: true), schemaVersion: 5),
        throwsFormatException,
      );
    });

    test('v2–v4 忽略 bagId：缺失或任意类型均按 null', () {
      for (final version in [2, 3, 4]) {
        expect(
          RecordValidator.parseDrinkLog(_logJson(includeBagId: false), schemaVersion: version).bagId,
          isNull,
        );
        expect(
          RecordValidator.parseDrinkLog(_logJson(bagId: 'bagA'), schemaVersion: version).bagId,
          isNull,
        );
        expect(
          RecordValidator.parseDrinkLog(_logJson(bagId: 123), schemaVersion: version).bagId,
          isNull,
        );
      }
    });

    test('parseData v5：非法 bagId 的记录计入 invalidDrinkLogs 并跳过', () {
      final data = <String, dynamic>{
        'equipment': <dynamic>[],
        'beans': <dynamic>[],
        'bags': <dynamic>[],
        'brewPlans': <dynamic>[],
        'drinkLogs': <dynamic>[
          _logJson(id: 'ok1', bagId: 'bagA'),
          _logJson(id: 'ok2', bagId: null),
          _logJson(id: 'bad-missing', includeBagId: false),
          _logJson(id: 'bad-num', bagId: 7),
        ],
      };
      final parsed = RecordValidator.parseData(data, schemaVersion: 5);
      expect(parsed.invalidDrinkLogs, 2);
      expect(parsed.drinkLogs.map((l) => l.id).toList(), ['ok1', 'ok2']);
      expect(parsed.drinkLogs.first.bagId, 'bagA');
      expect(parsed.drinkLogs.last.bagId, isNull);
      expect(parsed.invalidTotal, 2);
    });

    test('导出 JSON 始终写出 bagId 键（字符串或 null）', () {
      final withBag = drinkLogToBackupJson(_log('l1', 'b1', bagId: 'bagA'));
      expect(withBag.containsKey('bagId'), isTrue);
      expect(withBag['bagId'], 'bagA');

      final withoutBag = drinkLogToBackupJson(_log('l2', 'b1'));
      expect(withoutBag.containsKey('bagId'), isTrue);
      expect(withoutBag['bagId'], isNull);
      expect(backupSchemaVersion, 5);
    });
  });

  group('导入合并 bagId 归一化', () {
    test('指向不存在 / 跨豆款袋 → 置 null；有效袋与墓碑袋保留', () {
      final backup = BackupData(
        equipment: const [],
        beans: [_bean('b1'), _bean('b2')],
        bags: [
          _bag('bagA', 'b1'),
          _bag('bagB', 'b2'),
          _bag('bagTomb', 'b1', deleted: 5),
        ],
        brewPlans: const [],
        drinkLogs: [
          _log('l-valid', 'b1', bagId: 'bagA'),
          _log('l-missing', 'b1', bagId: 'missing'),
          _log('l-cross', 'b1', bagId: 'bagB'),
          _log('l-null', 'b1'),
          _log('l-tomb', 'b1', bagId: 'bagTomb'),
        ],
      );
      final result = MergeEngine().compute(_emptyLocal(), backup, importTime: _t(100));
      expect(result.drinkLogCounters.added, 5);
      expect(result.drinkLogs['l-valid']!.bagId, 'bagA');
      expect(result.drinkLogs['l-missing']!.bagId, isNull);
      expect(result.drinkLogs['l-cross']!.bagId, isNull);
      expect(result.drinkLogs['l-null']!.bagId, isNull);
      expect(result.drinkLogs['l-tomb']!.bagId, 'bagTomb');
    });

    test('仅 bagId 不同且备份较新：计为更新并写入新 bagId', () {
      final local = LocalSnapshot(
        equipment: const {},
        beans: {'b1': _bean('b1')},
        bags: {'bagA': _bag('bagA', 'b1')},
        brewPlans: const {},
        drinkLogs: {'l1': _log('l1', 'b1', bagId: 'bagA', updated: 10)},
      );
      final backup = BackupData(
        equipment: const [],
        beans: [_bean('b1')],
        bags: [_bag('bagA', 'b1')],
        brewPlans: const [],
        drinkLogs: [_log('l1', 'b1', bagId: null, updated: 20)],
      );
      final result = MergeEngine().compute(local, backup, importTime: _t(100));
      expect(result.drinkLogCounters.updated, 1);
      expect(result.drinkLogs['l1']!.bagId, isNull);
      expect(result.drinkLogs['l1']!.updatedAt, _t(20));

      // 反向：本机为 null，备份较新且带有效袋 → 更新为有效 bagId
      final local2 = LocalSnapshot(
        equipment: const {},
        beans: {'b1': _bean('b1')},
        bags: {'bagA': _bag('bagA', 'b1')},
        brewPlans: const {},
        drinkLogs: {'l1': _log('l1', 'b1', updated: 10)},
      );
      final backup2 = BackupData(
        equipment: const [],
        beans: [_bean('b1')],
        bags: [_bag('bagA', 'b1')],
        brewPlans: const [],
        drinkLogs: [_log('l1', 'b1', bagId: 'bagA', updated: 20)],
      );
      final result2 = MergeEngine().compute(local2, backup2, importTime: _t(100));
      expect(result2.drinkLogCounters.updated, 1);
      expect(result2.drinkLogs['l1']!.bagId, 'bagA');
    });

    test('袋缺失的旧记录归一化为 null 后与本地同内容同时间视为无变化', () {
      final local = LocalSnapshot(
        equipment: const {},
        beans: {'b1': _bean('b1')},
        bags: {'bagA': _bag('bagA', 'b1')},
        brewPlans: const {},
        drinkLogs: {'l1': _log('l1', 'b1', updated: 10)},
      );
      final backup = BackupData(
        equipment: const [],
        beans: [_bean('b1')],
        bags: [_bag('bagA', 'b1')],
        brewPlans: const [],
        drinkLogs: [_log('l1', 'b1', bagId: 'missing', updated: 10)],
      );
      final result = MergeEngine().compute(local, backup, importTime: _t(100));
      expect(result.drinkLogCounters.skipped, 0);
      expect(result.drinkLogCounters.updated, 0);
      expect(result.drinkLogCounters.added, 0);
      expect(result.noChanges, isTrue);
      expect(result.drinkLogs['l1']!.bagId, isNull);
    });
  });
}
