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
    expect(settings.billingCycleDay, 1);
    expect(settings.capAlertsEnabled, isTrue);
    expect(settings.lastWarnCycleKey, isNull);
    expect(settings.lastCapCycleKey, isNull);
    expect(settings.startInTray, isFalse);
    expect(settings.closeToTray, isTrue);
    expect(settings.themeMode, 'dark');
    expect(settings.interfaceName, isNull);
  });

  test('round-trips saved settings', () async {
    final path = '${tempDir.path}/settings.json';
    final service = SettingsService(filePath: path);
    const original = AppSettings(
      monthlyCapBytes: 1073741824,
      warnPercent: 70,
      billingCycleDay: 3,
      capAlertsEnabled: false,
      lastWarnCycleKey: '2026-12-03',
      lastCapCycleKey: '2026-12-03',
      startInTray: true,
      closeToTray: false,
      themeMode: 'light',
      interfaceName: 'wlan0',
    );
    await service.save(original);

    final loaded = await service.load();
    expect(loaded.monthlyCapBytes, 1073741824);
    expect(loaded.warnPercent, 70);
    expect(loaded.billingCycleDay, 3);
    expect(loaded.capAlertsEnabled, isFalse);
    expect(loaded.lastWarnCycleKey, '2026-12-03');
    expect(loaded.lastCapCycleKey, '2026-12-03');
    expect(loaded.startInTray, isTrue);
    expect(loaded.closeToTray, isFalse);
    expect(loaded.themeMode, 'light');
    expect(loaded.interfaceName, 'wlan0');
  });

  test('normalizes unknown theme values to dark', () {
    expect(AppSettings.normalizeThemeMode('light'), 'light');
    expect(AppSettings.normalizeThemeMode('neon'), 'dark');
    expect(AppSettings.normalizeThemeMode(null), 'dark');
  });

  test('clamps warning threshold and billing day to valid ranges', () {
    final settings = AppSettings.fromJson(const {
      'warnPercent': 10,
      'billingCycleDay': 29,
    });
    expect(settings.warnPercent, 50);
    expect(settings.billingCycleDay, 28);

    final low = AppSettings.fromJson(const {
      'warnPercent': 180,
      'billingCycleDay': 0,
    });
    expect(low.warnPercent, 100);
    expect(low.billingCycleDay, 1);
  });

  test('copyWith can clear the cap and interface override', () {
    const settings = AppSettings(
      monthlyCapBytes: 100,
      warnPercent: 90,
      interfaceName: 'wlp1s0',
    );
    final cleared = settings.copyWith(
      monthlyCapBytes: null,
      interfaceName: null,
    );
    expect(cleared.monthlyCapBytes, isNull);
    expect(cleared.interfaceName, isNull);
    expect(cleared.warnPercent, 90);
  });
}
