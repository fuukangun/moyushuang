import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';

class SettingsRepository {
  SettingsRepository(this._db);
  final AppDatabase _db;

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

  /// 清空全部业务数据（物理删除），保留 app_meta。
  Future<void> clearAll() async {
    await _db.transaction((txn) async {
      await txn.delete('drink_logs');
      await txn.delete('brew_plans');
      await txn.delete('bags');
      await txn.delete('beans');
      await txn.delete('equipment');
    });
  }
}
