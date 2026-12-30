import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/formatters.dart';
import '../../core/reminder.dart';
import '../db/app_database.dart';

class SettingsRepository {
  SettingsRepository(this._db);
  final AppDatabase _db;

  static const String _snoozeKey = 'remind_snooze_until';

  static const List<String> _reminderKeys = [
    'remind_bean_enabled',
    'remind_bean_threshold',
    'remind_total_enabled',
    'remind_total_threshold',
    'remind_opened_enabled',
    'remind_opened_days',
  ];

  Future<ThemeMode> getThemeMode() async {
    final rows = await _db.db.query(
      'app_meta',
      where: 'key = ?',
      whereArgs: ['theme_mode'],
      limit: 1,
    );
    final value = rows.isEmpty ? 'system' : rows.first['value'] as String?;
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _db.db.insert(
      'app_meta',
      {'key': 'theme_mode', 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 读取三项提醒设置；键缺失或值非法 / 越界时回退默认值（不强制写回）。
  Future<ReminderSettings> getReminderSettings() async {
    final placeholders = List.filled(_reminderKeys.length, '?').join(',');
    final rows = await _db.db.query(
      'app_meta',
      where: 'key IN ($placeholders)',
      whereArgs: _reminderKeys,
    );
    final values = <String, String>{
      for (final r in rows) (r['key'] as String): (r['value'] as String?) ?? '',
    };
    int intOf(String key, int fallback, int min, int max) {
      final v = parseIntStrict(values[key] ?? '');
      if (v == null || v < min || v > max) return fallback;
      return v;
    }

    bool boolOf(String key) => values[key] == '1';

    return ReminderSettings(
      beanEnabled: boolOf('remind_bean_enabled'),
      beanThreshold: intOf(
        'remind_bean_threshold',
        ReminderSettings.defaultBeanThreshold,
        ReminderSettings.thresholdMin,
        ReminderSettings.thresholdMax,
      ),
      totalEnabled: boolOf('remind_total_enabled'),
      totalThreshold: intOf(
        'remind_total_threshold',
        ReminderSettings.defaultTotalThreshold,
        ReminderSettings.thresholdMin,
        ReminderSettings.thresholdMax,
      ),
      openedEnabled: boolOf('remind_opened_enabled'),
      openedDays: intOf(
        'remind_opened_days',
        ReminderSettings.defaultOpenedDays,
        ReminderSettings.openedDaysMin,
        ReminderSettings.openedDaysMax,
      ),
    );
  }

  /// 保存提醒设置（六个键一次性写入），并清除提示条暂缓记录（PRD FR-25）。
  Future<void> saveReminderSettings(ReminderSettings s) async {
    final entries = <String, String>{
      'remind_bean_enabled': s.beanEnabled ? '1' : '0',
      'remind_bean_threshold': '${s.beanThreshold}',
      'remind_total_enabled': s.totalEnabled ? '1' : '0',
      'remind_total_threshold': '${s.totalThreshold}',
      'remind_opened_enabled': s.openedEnabled ? '1' : '0',
      'remind_opened_days': '${s.openedDays}',
    };
    await _db.transaction((txn) async {
      for (final e in entries.entries) {
        await txn.insert(
          'app_meta',
          {'key': e.key, 'value': e.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await txn.delete('app_meta', where: 'key = ?', whereArgs: [_snoozeKey]);
    });
  }

  /// 提示条暂缓截止时间（UTC）；未暂缓或值非法返回 null。
  Future<DateTime?> getSnoozeUntil() async {
    final rows = await _db.db.query(
      'app_meta',
      where: 'key = ?',
      whereArgs: [_snoozeKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['value'] as String?;
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  Future<void> setSnoozeUntil(DateTime utc) async {
    await _db.db.insert(
      'app_meta',
      {'key': _snoozeKey, 'value': utcIso(utc.toUtc())},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearSnoozeUntil() async {
    await _db.db.delete('app_meta', where: 'key = ?', whereArgs: [_snoozeKey]);
  }

  /// 清空全部业务数据（物理删除），保留 app_meta（主题与提醒设置），删除提示条暂缓键。
  Future<void> clearAll() async {
    await _db.transaction((txn) async {
      await txn.delete('drink_logs');
      await txn.delete('brew_plans');
      await txn.delete('bags');
      await txn.delete('beans');
      await txn.delete('equipment');
      await txn.delete('app_meta', where: 'key = ?', whereArgs: [_snoozeKey]);
    });
  }
}
