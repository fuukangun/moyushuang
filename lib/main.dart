import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/db/app_database.dart';
import 'data/repositories/settings_repository.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await AppDatabase.init();
  var themeMode = ThemeMode.system;
  try {
    themeMode = await SettingsRepository(db).getThemeMode();
  } catch (_) {
    // 读取失败时使用默认跟随系统
  }
  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialThemeModeProvider.overrideWithValue(themeMode),
      ],
      child: const MoyushuangApp(),
    ),
  );
}
