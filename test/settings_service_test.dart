import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_usage/services/settings_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wifi_usage_settings');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('defaults when nothing is stored', () async {
    final service = SettingsService(
      filePath: '${tempDir.path}/missing.json',
    );
    final settings = await service.load();
    expect(settings.monthlyCapBytes, isNull);
    expect(settings.warnPercent, AppSettings.defaultWarnPercent);
    expect(settings.startInTray, isFalse);
    expect(settings.closeToTray, isTrue);
    expect(settings.themeMode, 'system');
  });

  test('round-trips saved settings', () async {
    final path = '${tempDir.path}/settings.json';
    final service = SettingsService(filePath: path);
    const original = AppSettings(
      monthlyCapBytes: 1073741824,
      warnPercent: 70,
      startInTray: true,
      closeToTray: false,
      themeMode: 'dark',
    );
    await service.save(original);

    final loaded = await service.load();
    expect(loaded.monthlyCapBytes, 1073741824);
    expect(loaded.warnPercent, 70);
    expect(loaded.startInTray, isTrue);
    expect(loaded.closeToTray, isFalse);
    expect(loaded.themeMode, 'dark');
  });

  test('normalizes unknown theme values', () {
    expect(AppSettings.normalizeThemeMode('light'), 'light');
    expect(AppSettings.normalizeThemeMode('neon'), 'system');
    expect(AppSettings.normalizeThemeMode(null), 'system');
  });

  test('copyWith can clear the cap', () {
    const settings = AppSettings(monthlyCapBytes: 100, warnPercent: 90);
    final cleared = settings.copyWith(monthlyCapBytes: null);
    expect(cleared.monthlyCapBytes, isNull);
    expect(cleared.warnPercent, 90);
  });
}
